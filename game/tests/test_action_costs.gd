extends SceneTree
## 行动代价自测：移动 AP 计费（F-1）、换弹（F-2）、AP 归零的回合结束归属（F-3）。
## 运行：godot --headless --path game -s res://tests/test_action_costs.gd
##
## 覆盖：
##   1. 移动三档计价：<=SPEED 收 1 AP 不结束回合 / SPEED+1..2×SPEED 收全部并结束 / >2×SPEED 不可执行
##   2. 未指定代价的移动不扣 AP（既有调用方行为不变，向后兼容）
##   3. AP 不足时移动整体作废：不扣费、不落格、不开放 MOVE_BEGIN（先验后扣，§3.4）
##   4. 换弹：1 AP、不结束回合、弹匣补满；满匣 / 无限弹药 / AP 不足都拒绝且不白花 AP
##   5. 「AP 归零自动结束回合」由 UnitTurnAction 承担（F-3 删掉 TurnManager 里的死代码后搬到这里）

const UnitState = preload("res://scripts/core/unit_state.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const ReloadAction = preload("res://scripts/core/reload_action.gd")
const UnitTurnAction = preload("res://scripts/core/unit_turn_action.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const Event = preload("res://scripts/core/battle_event.gd")

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry


func _initialize() -> void:
	print("=== Genshin_Chess 行动代价自测 ===")
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())

	_test_move_cost_tiers()
	_test_move_without_cost()
	_test_move_insufficient_ap()
	_test_move_impossible_distance()
	_test_reload()
	_test_unit_turn_ap_gate()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int = 1, p_speed: int = 5) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, UnitState.Side.PLAYER, {
		"level1": {"HP": 50, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.95, "STRIKE": 0.5, "SPEED": p_speed},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _line_path(length: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	for step: int in length:
		path.append(Vector2i(step + 1, 0))
	return path


func _move(unit: UnitState, path: Array[Vector2i], cost: ApEconomy.Cost, moved: Array) -> MoveAction:
	var on_enter: Callable = func(_id: int, cell: Vector2i) -> void:
		moved.append(cell)
	return MoveAction.new(
		unit.unit_id, path, on_enter, Callable(), 100.0, cost, Callable(unit, "spend_ap")
	)


func _run(action: MoveAction) -> void:
	while not action.is_finished():
		action.step()


# ---------------------------------------------------------------- 1. 三档计价

func _test_move_cost_tiers() -> void:
	# <= SPEED：1 AP，不结束回合
	var unit: UnitState = _unit(1, 5)
	var moved: Array = []
	var short_cost: ApEconomy.Cost = ApEconomy.move_cost(5, 5)
	_check("移动 5 格（=SPEED）代价 1 AP", short_cost.ap == 1 and not short_cost.consumes_all)
	_check("短移动不结束回合", not short_cost.ends_turn)
	var short_move: MoveAction = _move(unit, _line_path(5), short_cost, moved)
	_run(short_move)
	_check("短移动后 AP 2->1", unit.get_ap() == 1)
	_check("短移动真的走了 5 格", moved.size() == 5)
	_check("短移动没有 abort", short_move.status == MoveAction.Status.COMPLETED)

	# SPEED+1 .. 2×SPEED：收全部 AP 并结束回合
	var unit2: UnitState = _unit(2, 5)
	var moved2: Array = []
	var long_cost: ApEconomy.Cost = ApEconomy.move_cost(7, 5)
	_check("移动 7 格（SPEED+2）收全部 AP", long_cost.consumes_all)
	_check("长移动结束回合", long_cost.ends_turn)
	var long_move: MoveAction = _move(unit2, _line_path(7), long_cost, moved2)
	_run(long_move)
	_check("长移动后 AP 归零", unit2.get_ap() == 0)
	_check("长移动走了 7 格", moved2.size() == 7)


# ---------------------------------------------------------------- 2. 不收费的移动

func _test_move_without_cost() -> void:
	var unit: UnitState = _unit(3)
	var moved: Array = []
	var action: MoveAction = MoveAction.new(3, _line_path(3),
		func(_id: int, cell: Vector2i) -> void: moved.append(cell), Callable(), 100.0)
	_check("未指定代价时 ap_cost 为 null", action.ap_cost == null)
	_run(action)
	_check("不收费的移动不动 AP（向后兼容）", unit.get_ap() == 2)
	_check("不收费的移动仍然照常走完", moved.size() == 3)


# ---------------------------------------------------------------- 3. AP 不足

func _test_move_insufficient_ap() -> void:
	var unit: UnitState = _unit(4)
	unit.set_ap(0)
	var moved: Array = []
	var action: MoveAction = _move(unit, _line_path(2), ApEconomy.move_cost(2, 5), moved)
	action.step()
	_check("AP 为 0 时移动被 abort", action.status == MoveAction.Status.ABORTED)
	_check("被拒绝的原因记为 no_ap", action.rejected_reason == "no_ap")
	_check("被拒绝时一格都没走", moved.is_empty() and action.tiles_done() == 0)
	_check("被拒绝时 AP 没有被扣成负数", unit.get_ap() == 0)

	# 对照：同样的移动在 AP=1 时应当成功
	var unit2: UnitState = _unit(5)
	unit2.set_ap(1)
	var moved2: Array = []
	var ok: MoveAction = _move(unit2, _line_path(2), ApEconomy.move_cost(2, 5), moved2)
	_run(ok)
	_check("AP=1 时同样的移动成功（对照）", ok.status == MoveAction.Status.COMPLETED and moved2.size() == 2)
	_check("AP=1 时移动后 AP 归零", unit2.get_ap() == 0)


# ---------------------------------------------------------------- 4. 超过 2×SPEED

func _test_move_impossible_distance() -> void:
	var far_cost: ApEconomy.Cost = ApEconomy.move_cost(11, 5)
	_check("11 格超过 2×SPEED -> 标记为不可执行", far_cost.impossible)
	_check("不可执行的代价无法购买", not ApEconomy.can_purchase(2, far_cost))

	var unit: UnitState = _unit(6)
	var moved: Array = []
	var action: MoveAction = _move(unit, _line_path(11), far_cost, moved)
	action.step()
	_check("不可执行距离的移动被 abort", action.status == MoveAction.Status.ABORTED)
	_check("不可执行距离不扣 AP", unit.get_ap() == 2)


# ---------------------------------------------------------------- 5. 换弹

func _test_reload() -> void:
	# 正常换弹：1 AP，不结束回合
	var unit: UnitState = _unit(7)
	var bow: WeaponState = _registry.create_state("bow_01")
	var cap: int = bow.definition.ammo_cap
	var spent: int = bow.spend(mini(4, cap - 1))
	_check("换弹前弹匣不满（%d/%d）" % [bow.ammo, cap], bow.ammo == cap - spent and bow.needs_reload())

	var events: Array = []
	var reload: ReloadAction = ReloadAction.new(unit, bow, events)
	_check("换弹代价是 1 AP", reload.cost.ap == 1 and not reload.cost.consumes_all)
	_check("换弹不结束回合（R-27）", not reload.cost.ends_turn)
	reload.step()
	_check("换弹后弹匣补满", bow.ammo == cap and reload.reloaded)
	_check("换弹后 AP 2->1", unit.get_ap() == 1)
	_check("换弹是完成而不是被拒绝", reload.status == MoveAction.Status.COMPLETED and reload.rejected_reason.is_empty())
	_check("换弹发了 reload 事件", _has_event(events, "reload"))

	# 满弹匣：拒绝且不花 AP
	var unit2: UnitState = _unit(8)
	var full: WeaponState = _registry.create_state("bow_01")
	var reject_full: ReloadAction = ReloadAction.new(unit2, full, [])
	reject_full.step()
	_check("满弹匣换弹被拒绝", reject_full.rejected_reason == "no_reload_needed" and not reject_full.reloaded)
	_check("满弹匣被拒绝时不花 AP", unit2.get_ap() == 2)

	# 无限弹药的近战：拒绝
	var unit3: UnitState = _unit(9)
	var sword: WeaponState = _registry.create_state("sword_01")
	var reject_melee: ReloadAction = ReloadAction.new(unit3, sword, [])
	reject_melee.step()
	_check("近战武器换弹被拒绝", reject_melee.rejected_reason == "no_reload_needed")

	# AP 为 0：先验后扣，弹匣与 AP 都不动
	var unit4: UnitState = _unit(10)
	unit4.set_ap(0)
	var empty_bow: WeaponState = _registry.create_state("bow_01")
	empty_bow.spend(3)
	var before_ammo: int = empty_bow.ammo
	var reject_ap: ReloadAction = ReloadAction.new(unit4, empty_bow, [])
	reject_ap.step()
	_check("AP 为 0 时换弹被拒绝", reject_ap.rejected_reason == "no_ap")
	_check("AP 为 0 被拒绝时弹匣没有变化（先验后扣）",
		empty_bow.ammo == before_ammo and unit4.get_ap() == 0)

	# 对照：AP=1 时同一动作应当成功
	var unit5: UnitState = _unit(11)
	unit5.set_ap(1)
	var bow5: WeaponState = _registry.create_state("bow_01")
	bow5.spend(3)
	var ok_reload: ReloadAction = ReloadAction.new(unit5, bow5, [])
	ok_reload.step()
	_check("AP=1 时换弹成功（对照）", ok_reload.reloaded and bow5.ammo == bow5.definition.ammo_cap)
	_check("换弹后 AP 归零但仍可继续（不结束回合由编排层判定）", unit5.get_ap() == 0)


func _has_event(events: Array, text_fragment: String) -> bool:
	for event: BattleEvent in events:
		if event.text.contains(text_fragment):
			return true
	return false


# ---------------------------------------------------------------- 6. AP 归零 -> 回合主体结束

func _test_unit_turn_ap_gate() -> void:
	var unit: UnitState = _unit(12)
	var turn: UnitTurnAction = UnitTurnAction.new(unit)
	_check("还有 AP 时回合主体阻塞等待输入", turn.needs_external_input())
	unit.set_ap(0)
	_check("AP 归零后不再等待外部输入", not turn.needs_external_input())
	turn.step()
	_check("AP 归零 -> 回合主体自行完成", turn.is_finished())

	var dead_unit: UnitState = _unit(13)
	var dead_turn: UnitTurnAction = UnitTurnAction.new(dead_unit)
	dead_unit.enter_downed(4)
	_check("倒地单位不再等待输入", not dead_turn.needs_external_input())


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
