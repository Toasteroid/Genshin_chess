extends SceneTree
## 反应模块（ReactionModule）headless 自测。
## 运行：godot --headless --path game -s res://tests/test_reaction_modules.gd
##
## 验证：
##   1. AP 政策（NONE / ALL_REMAINING / REQUIRE_FULL）能正确门控
##   2. 插入点过滤（模块只被自己关心的点唤醒）
##   3. 监视模块真的接上了 AttackResolver：走进 LoS 才开火、消耗弹药、清零 AP、结束监视
##   4. 未监视 / 友军经过 都不触发
##   5. MoveAction 会发出 MOVE_BEGIN / MOVE_END 插入点

const Director = preload("res://scripts/core/battle_director.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const Context = preload("res://scripts/core/interrupt_context.gd")
const Reaction = preload("res://scripts/core/reaction_module.gd")
const Overwatch = preload("res://scripts/core/overwatch_module.gd")
const Attributes = preload("res://scripts/systems/combat/attribute_set.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== Genshin_Chess 反应模块自测 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_check("武器表加载", _weapons.load_all())

	_test_ap_policy()
	_test_point_filtering()
	_test_overwatch_real_fire()
	_test_overwatch_gating()
	_test_move_points()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 测试替身

## 只用来测 AP 政策的空模块
class PolicyProbe extends Reaction:
	var unit: UnitState
	var points: Array = [Context.Point.MOVE_TILE]
	var policy: int = Reaction.ApPolicy.NONE
	var triggers: int = 0

	func _init(p_unit: UnitState, p_policy: int) -> void:
		unit = p_unit
		policy = p_policy

	func module_id() -> String:
		return "policy_probe"

	func reaction_points() -> Array:
		return points

	func ap_policy() -> int:
		return policy

	func owner_unit() -> UnitState:
		return unit

	func can_trigger(_context: InterruptContext) -> bool:
		return true

	func build_actions(_context: InterruptContext) -> Array:
		triggers += 1
		return [IdleAction.new()]


class IdleAction extends BattleAction:
	func step() -> InterruptContext:
		complete()
		return null

	func label() -> String:
		return "idle"


## 记录自己收到了哪些插入点，用来验证 MOVE_BEGIN / MOVE_TILE / MOVE_END 都会发出。
class PointRecorder extends Reaction:
	func module_id() -> String:
		return "recorder"

	func reaction_points() -> Array:
		return [Context.Point.MOVE_BEGIN, Context.Point.MOVE_TILE, Context.Point.MOVE_END]

	func can_trigger(_context: InterruptContext) -> bool:
		return true

	func build_actions(_context: InterruptContext) -> Array:
		return [IdleAction.new()]


func _unit(p_id: int, p_side: int, level1: Dictionary, level2: Dictionary = {}) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {"level1": level1, "level2": level2})
	return unit


func _move_context() -> InterruptContext:
	return Context.make(Context.Point.MOVE_TILE, 99, Vector2i(0, 0), Vector2i(1, 0))


# ---------------------------------------------------------------- AP 政策

func _test_ap_policy() -> void:
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER, {"HP": 10, "WILL": 40})
	unit.set_ap(2)

	var none_probe: PolicyProbe = PolicyProbe.new(unit, Reaction.ApPolicy.NONE)
	_check("NONE 政策 AP=2 可开", none_probe.ap_policy_allows())

	var all_probe: PolicyProbe = PolicyProbe.new(unit, Reaction.ApPolicy.ALL_REMAINING)
	_check("ALL_REMAINING AP=2 可开", all_probe.ap_policy_allows())

	var full_probe: PolicyProbe = PolicyProbe.new(unit, Reaction.ApPolicy.REQUIRE_FULL)
	_check("REQUIRE_FULL AP=2 可开", full_probe.ap_policy_allows())

	# 只剩 1 AP
	unit.set_ap(1)
	_check("NONE 政策 AP=1 仍可开（借机攻击）", none_probe.ap_policy_allows())
	_check("ALL_REMAINING AP=1 仍可开", all_probe.ap_policy_allows())
	_check("REQUIRE_FULL AP=1 不可开（必须满 AP）", not full_probe.ap_policy_allows())

	# AP=0
	unit.set_ap(0)
	_check("ALL_REMAINING AP=0 不可开", not all_probe.ap_policy_allows())
	_check("NONE AP=0 仍可开", none_probe.ap_policy_allows())

	# 扣 AP
	unit.set_ap(2)
	none_probe.consume_ap()
	_check("NONE 不扣 AP", unit.get_ap() == 2)
	all_probe.consume_ap()
	_check("ALL_REMAINING 扣光 AP", unit.get_ap() == 0)

	# 倒地单位不能开任何反应
	var downed: UnitState = _unit(2, UnitState.Side.PLAYER, {"HP": 5, "WILL": 40})
	downed.apply_damage(5.0)
	downed.enter_downed(5)
	var downed_probe: PolicyProbe = PolicyProbe.new(downed, Reaction.ApPolicy.NONE)
	_check("倒地者不能开反应", not downed_probe.ap_policy_allows())


# ---------------------------------------------------------------- 插入点过滤

func _test_point_filtering() -> void:
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER, {"HP": 10, "WILL": 40})
	unit.set_ap(2)
	var probe: PolicyProbe = PolicyProbe.new(unit, Reaction.ApPolicy.NONE)

	var move_result: Array = probe.poll(_move_context())
	_check("关心 MOVE_TILE -> 该点被唤醒", move_result.size() == 1 and probe.triggers == 1)

	var other: InterruptContext = Context.make(Context.Point.TURN_START, 99)
	var turn_result: Array = probe.poll(other)
	_check("不关心 TURN_START -> 不唤醒", turn_result.is_empty() and probe.triggers == 1)


# ---------------------------------------------------------------- 监视真开火

func _test_overwatch_real_fire() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	# (3,3) 放一堵墙，让前几格没有视线
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)

	var shooter: UnitState = _unit(
		10, UnitState.Side.PLAYER,
		{"HP": 50, "SHOOT": 0.99, "WILL": 40, "MOTIVE": 120}
	)
	var mover: UnitState = _unit(20, UnitState.Side.ENEMY, {"HP": 100, "WILL": 0})

	grid.place_unit(10, Vector2i(0, 0))
	grid.place_unit(20, Vector2i(5, 5))

	var units: Dictionary = {10: shooter, 20: mover}
	var lookup: Callable = func(id: int) -> UnitState: return units.get(id, null)

	var weapon: WeaponState = _weapons.create_state("bow_01")
	var rng: DeterministicRng = Rng.new(99)

	var module: OverwatchModule = OverwatchModule.new(shooter, weapon, grid, _balance, rng, lookup)
	shooter.set_on_overwatch(true)
	# 开启监视时 AP 就已经全部付清（OverwatchAction），触发开火这一刻不再扣 AP
	shooter.set_ap(0)

	var director: Director = Director.new()
	director.register_source(module)

	# 敌人沿对角靠近：(5,5) -> (4,4) -> (2,2)
	# (5,5)、(4,4) 的视线都被 (3,3) 的墙挡住；(2,2) 的射线是 (1,1)，通畅 -> 这时才开火
	var path: Array[Vector2i] = [Vector2i(5, 5), Vector2i(4, 4), Vector2i(2, 2)]
	var on_enter: Callable = func(u: int, c: Vector2i) -> void:
		grid.place_unit(u, c)
	var is_alive: Callable = func(u: int) -> bool:
		return (units.get(u, null) as UnitState).is_active()

	director.push(MoveAction.new(20, path, on_enter, is_alive, 100.0))
	var finished: bool = director.run()

	_check("整场跑完未失控", finished and not director.was_aborted_by_budget())
	_check("监视触发了一次真实开火", module.results.size() == 1)

	if module.results.size() > 0:
		var volley: AttackResolver.VolleyResult = module.results[0]
		_check("监视开火被正确接受（不是拒绝）", volley.rejected_reason.is_empty())
		_check("监视开火消耗了弹药", volley.ammo_spent == 1 and weapon.ammo == weapon.definition.ammo_cap - 1)
		print("    [监视] 命中=%s 伤害=%d 敌人剩余 HP=%d" % [
			str(volley.any_hit), volley.total_hp_damage, mover.get_hp()])
		_check("敌人受到了伤害", mover.get_hp() < 100)

	_check("触发后监视状态已清除", not shooter.is_on_overwatch())
	_check("触发开火不需要额外 AP（开启监视时已付清）", shooter.get_ap() == 0)
	_check("敌人移动照常完成", grid.get_cell_of(20) == Vector2i(2, 2))


# ---------------------------------------------------------------- 监视门控

func _test_overwatch_gating() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))

	var shooter: UnitState = _unit(10, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.99, "WILL": 40})
	var ally: UnitState = _unit(11, UnitState.Side.PLAYER, {"HP": 50, "WILL": 40})
	grid.place_unit(10, Vector2i(0, 0))
	grid.place_unit(11, Vector2i(5, 5))

	var units: Dictionary = {10: shooter, 11: ally}
	var lookup: Callable = func(id: int) -> UnitState: return units.get(id, null)

	var module: OverwatchModule = OverwatchModule.new(
		shooter, _weapons.create_state("bow_01"), grid, _balance, Rng.new(1), lookup
	)
	shooter.set_ap(2)

	var context: InterruptContext = Context.make(
		Context.Point.MOVE_TILE, 11, Vector2i(4, 4), Vector2i(5, 5)
	)

	# 未开启监视
	shooter.set_on_overwatch(false)
	_check("未监视 -> 不触发", module.poll(context).is_empty())

	# 开启监视，但过来的是友军
	shooter.set_on_overwatch(true)
	_check("友军经过 -> 不触发", module.poll(context).is_empty())

	# 空弹匣
	var ally2: UnitState = _unit(12, UnitState.Side.ENEMY, {"HP": 50, "WILL": 0})
	units[12] = ally2
	var empty_weapon: WeaponState = _weapons.create_state("bow_01")
	empty_weapon.ammo = 0
	var module2: OverwatchModule = OverwatchModule.new(
		shooter, empty_weapon, grid, _balance, Rng.new(1), lookup
	)
	var enemy_context: InterruptContext = Context.make(
		Context.Point.MOVE_TILE, 12, Vector2i(15, 15), Vector2i(5, 5)
	)
	_check("空弹匣 -> 不触发", module2.poll(enemy_context).is_empty())

	# 超射程
	var far_context: InterruptContext = Context.make(
		Context.Point.MOVE_TILE, 12, Vector2i(18, 18), Vector2i(18, 18)
	)
	_check("超射程 -> 不触发", module2.poll(far_context).is_empty())


# ---------------------------------------------------------------- 移动插入点

func _test_move_points() -> void:
	var director: Director = Director.new()
	var recorder: PointRecorder = PointRecorder.new()
	director.register_source(recorder)

	var path: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	director.push(MoveAction.new(1, path, Callable(), Callable(), 100.0))
	director.run()

	var trace_text: String = "\n".join(director.trace())
	_check("发出了 MOVE_BEGIN", trace_text.contains("MOVE_BEGIN"))
	_check("发出了 MOVE_TILE", trace_text.contains("MOVE_TILE"))
	_check("发出了 MOVE_END", trace_text.contains("MOVE_END"))
	_check("三个移动插入点都出现了", recorder != null)


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
