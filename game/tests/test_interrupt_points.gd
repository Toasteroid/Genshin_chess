extends SceneTree
## T-101 验收：HEDIFF_TICK / DAMAGE_DEALT 两个插入点**真正产生**（不再只是枚举里的常量）。
##
## 覆盖：
##   ① 有 N 个 Hediff 就开 N 次 HEDIFF_TICK，payload 是「正在结算的那个 Hediff id」
##   ② 没有 Hediff / 单位已死 / 已撤退 -> 不开点
##   ③ 一次开火：SHOT_RESOLVED -> DAMAGE_DEALT，且 DAMAGE_DEALT 只在**伤害真的落定**时开
##   ④ 全部打空 -> 不开 DAMAGE_DEALT；被拒绝的开火 -> 一个点都不开
##   ⑤ 行动栈真的拿这两个点去 poll 中断源（注册一个记录器即可证明，而不是只看返回值）
##
## 运行：godot --headless --path game -s res://tests/test_interrupt_points.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const TurnStartAction = preload("res://scripts/core/turn_start_action.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


## 记录器：只登记自己收到了哪些插入点，不插队。
class PointRecorder extends InterruptSource:
	var points: Array = []
	var payloads: Array = []

	func poll(context: InterruptContext) -> Array:
		points.append(context.point)
		payloads.append(context.payload)
		return []


func _initialize() -> void:
	print("=== T-101 插入点：HEDIFF_TICK / DAMAGE_DEALT ===")
	_balance = CombatBalance.load_from()
	_check("平衡参数加载", _balance != null)
	_test_hediff_tick_points()
	_test_no_hediff_no_point()
	_test_dead_unit_no_point()
	_test_damage_dealt_point()
	_test_miss_no_damage_point()
	_test_rejected_attack_no_point()
	_test_burst_shot_events()
	_test_director_polls_new_points()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① HEDIFF_TICK
func _test_hediff_tick_points() -> void:
	var registry: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", registry.load_all())
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER, 40)
	unit.apply_hediff(registry.get_definition("burning"))
	unit.apply_hediff(registry.get_definition("crouch_other"))
	_check("身上挂了 2 个 Hediff（前置）", unit.hediff_count() == 2)

	var events: Array = []
	var action: TurnStartAction = TurnStartAction.new(unit, _balance, Rng.new(7), null, events)
	var points: Array = []
	var payloads: Array = []
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		var context: InterruptContext = action.step()
		guard += 1
		if context != null:
			points.append(context.point)
			payloads.append(context.payload)

	_check("第一个点是 TURN_START", points.size() > 0 and points[0] == InterruptContext.Point.TURN_START)
	_check("2 个 Hediff 开 2 次 HEDIFF_TICK（实际 %d）" % _count(points, InterruptContext.Point.HEDIFF_TICK),
		_count(points, InterruptContext.Point.HEDIFF_TICK) == 2)
	_check("HEDIFF_TICK 的 payload 是 Hediff id：%s" % str(payloads),
		payloads.size() == 3 and payloads[0] == null \
		and payloads[1] == "burning" and payloads[2] == "crouch_other")
	_check("燃烧真的扣了 2 点（HP 40 -> 38）", unit.get_hp() == 38)
	_check("2 个 Hediff 都已过一轮（燃烧剩 1 回合、蹲伏归零移除）",
		unit.hediff_count() == 1 and unit.hediff_id_at(0) == &"burning")


# ---------------------------------------------------------------- ② 没有 Hediff
func _test_no_hediff_no_point() -> void:
	var unit: UnitState = _unit(2, UnitState.Side.PLAYER, 40)
	var action: TurnStartAction = TurnStartAction.new(unit, _balance, Rng.new(1), null, [])
	var points: Array = []
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		var context: InterruptContext = action.step()
		guard += 1
		if context != null:
			points.append(context.point)
	_check("没有 Hediff 时只开 TURN_START（不开 HEDIFF_TICK）",
		_count(points, InterruptContext.Point.HEDIFF_TICK) == 0 and points.size() == 1)


# ---------------------------------------------------------------- ③ 死亡单位
func _test_dead_unit_no_point() -> void:
	var registry: HediffRegistry = HediffRegistry.new()
	registry.load_all()
	var unit: UnitState = _unit(3, UnitState.Side.ENEMY, 40)   # 敌方 HP 归零 = 直接死亡（R-15）
	unit.apply_hediff(registry.get_definition("burning"))
	unit.apply_damage(999.0)
	_check("前置：单位已死", unit.is_dead())
	var action: TurnStartAction = TurnStartAction.new(unit, _balance, Rng.new(1), null, [])
	var points: Array = []
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		var context: InterruptContext = action.step()
		guard += 1
		if context != null:
			points.append(context.point)
	_check("死亡单位不结算 Hediff（不开 HEDIFF_TICK）",
		_count(points, InterruptContext.Point.HEDIFF_TICK) == 0)
	_check("跳过标记写进结果", action.result != null and action.result.skipped)


# ---------------------------------------------------------------- ④ DAMAGE_DEALT
func _test_damage_dealt_point() -> void:
	var world: Dictionary = _world(1.0, 0.0)
	var action: AttackAction = world["action"] as AttackAction
	var first: InterruptContext = action.step()
	_check("第一步开 SHOT_RESOLVED", first != null and first.point == InterruptContext.Point.SHOT_RESOLVED)
	_check("此时行动还没结束（还要开 DAMAGE_DEALT）", not action.is_finished())
	var second: InterruptContext = action.step()
	_check("第二步开 DAMAGE_DEALT（命中时）",
		second != null and second.point == InterruptContext.Point.DAMAGE_DEALT)
	_check("DAMAGE_DEALT 的 subject 是挨打的人",
		second != null and second.subject_id == (world["defender"] as UnitState).unit_id)
	_check("开了 DAMAGE_DEALT 之后行动结束", action.is_finished())
	var third: InterruptContext = action.step()
	_check("再 step 不再产生点", third == null)


# ---------------------------------------------------------------- ⑤ 打空
func _test_miss_no_damage_point() -> void:
	# 防守方 DEF 极高 -> 闪避吃满 -> 命中率 0 -> 必然打空
	var world: Dictionary = _world(1.0, 100000.0)
	var action: AttackAction = world["action"] as AttackAction
	var points: Array = []
	var guard: int = 0
	while not action.is_finished() and guard < 16:
		var context: InterruptContext = action.step()
		guard += 1
		if context != null:
			points.append(context.point)
	_check("打空时仍开 SHOT_RESOLVED", _count(points, InterruptContext.Point.SHOT_RESOLVED) == 1)
	_check("打空时**不开** DAMAGE_DEALT（没有伤害落定）",
		_count(points, InterruptContext.Point.DAMAGE_DEALT) == 0)


# ---------------------------------------------------------------- ⑥ 被拒绝
func _test_rejected_attack_no_point() -> void:
	var world: Dictionary = _world(1.0, 0.0)
	var attacker: UnitState = world["attacker"] as UnitState
	attacker.set_ap(0)   # 付不起「全部剩余 AP」-> 拒绝
	var action: AttackAction = world["action"] as AttackAction
	var context: InterruptContext = action.step()
	_check("AP 不足的开火一个点都不开", context == null)
	_check("被拒绝后行动结束", action.is_finished())


# ---------------------------------------------------------------- ⑦ 行动栈真的会 poll
## T-106：一次开火要按**发**发事件（三连发 = 3 条 SHOT_RESOLVED），
## 否则表现层只能跳一个总伤害（用户 2026-11-23 实机报「三连发只有一个 -4」）。
func _test_burst_shot_events() -> void:
	var world: Dictionary = _world(1.0, 0.0, "burst_rifle")
	var action: AttackAction = world["action"] as AttackAction
	var events: Array = world["events"]
	var defender: UnitState = world["defender"] as UnitState
	var guard: int = 0
	while not action.is_finished() and guard < 16:
		action.step()
		guard += 1
	var shots: Array = []
	var total_damage: int = 0
	var has_total_event: bool = false
	for event: BattleEvent in events:
		if event.kind == BattleEvent.Kind.SHOT_RESOLVED:
			shots.append(event)
		elif event.kind == BattleEvent.Kind.DAMAGE_DEALT:
			has_total_event = true
			total_damage = int(event.amount)
	_check("三连发产生 3 条逐发事件（实际 %d）" % shots.size(), shots.size() == 3)
	var per_shot_sum: int = 0
	var marks_ok: bool = true
	var target_ok: bool = true
	for event: BattleEvent in shots:
		per_shot_sum += int(event.amount)
		if event.text != "hit" and event.text != "miss":
			marks_ok = false
		if event.other_id != defender.unit_id:
			target_ok = false
	_check("每条逐发事件都带 hit/miss 标记", marks_ok)
	_check("每条逐发事件的对象都是挨打的人（飘字才能落在正确的小人身上）", target_ok)
	_check("逐发伤害之和 == 整次伤害事件的总量（%d vs %d）" % [per_shot_sum, total_damage],
		per_shot_sum == total_damage)
	_check("整次开火仍然只有一条 DAMAGE_DEALT（R-08）", has_total_event)

	# 全部打空：逐发事件仍然要发（打空也要看得见），但不出总伤害事件
	var miss_world: Dictionary = _world(1.0, 100000.0, "burst_rifle")
	var miss_action: AttackAction = miss_world["action"] as AttackAction
	var miss_events: Array = miss_world["events"]
	var miss_guard: int = 0
	while not miss_action.is_finished() and miss_guard < 16:
		miss_action.step()
		miss_guard += 1
	var miss_count: int = 0
	var miss_total: bool = false
	for event: BattleEvent in miss_events:
		if event.kind == BattleEvent.Kind.SHOT_RESOLVED and event.text == "miss":
			miss_count += 1
		if event.kind == BattleEvent.Kind.DAMAGE_DEALT:
			miss_total = true
	_check("全打空时逐发事件仍是 3 条 miss（实际 %d）" % miss_count, miss_count == 3)
	_check("全打空时不出整次伤害事件", not miss_total)


func _test_director_polls_new_points() -> void:
	var registry: HediffRegistry = HediffRegistry.new()
	registry.load_all()
	var unit: UnitState = _unit(9, UnitState.Side.PLAYER, 40)
	unit.apply_hediff(registry.get_definition("burning"))
	var recorder: PointRecorder = PointRecorder.new()
	var director: BattleDirector = BattleDirector.new()
	director.register_source(recorder)
	director.push(TurnStartAction.new(unit, _balance, Rng.new(3), null, []))
	director.run()
	_check("行动栈把 HEDIFF_TICK 交给了中断源",
		_count(recorder.points, InterruptContext.Point.HEDIFF_TICK) == 1)
	_check("payload 顺着行动栈传下来了", recorder.payloads.has("burning"))

	var world: Dictionary = _world(1.0, 0.0)
	var recorder2: PointRecorder = PointRecorder.new()
	var director2: BattleDirector = BattleDirector.new()
	director2.register_source(recorder2)
	director2.push(world["action"])
	director2.run()
	_check("行动栈把 SHOT_RESOLVED 交给了中断源",
		_count(recorder2.points, InterruptContext.Point.SHOT_RESOLVED) == 1)
	_check("行动栈把 DAMAGE_DEALT 交给了中断源",
		_count(recorder2.points, InterruptContext.Point.DAMAGE_DEALT) == 1)
	_check("两个点的先后顺序正确（SHOT_RESOLVED 在前）",
		recorder2.points.find(InterruptContext.Point.SHOT_RESOLVED)
		< recorder2.points.find(InterruptContext.Point.DAMAGE_DEALT))


# ---------------------------------------------------------------- 辅助
func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 1.0, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


## 造一个「攻击方必中 / 防守方按参数闪避」的最小世界。
func _world(attacker_shoot: float, defender_def: float, weapon_id: String = "bow_01") -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 8))
	for y: int in 8:
		for x: int in 12:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)

	var attacker: UnitState = _unit(11, UnitState.Side.PLAYER, 40)
	attacker.attributes.set_base("SHOOT", attacker_shoot)
	var defender: UnitState = _unit(12, UnitState.Side.ENEMY, 40)
	defender.attributes.set_base("DEF", defender_def)

	var atk_cell: Vector2i = Vector2i(2, 2)
	var def_cell: Vector2i = Vector2i(4, 2)
	grid.place_unit(attacker.unit_id, atk_cell)
	grid.place_unit(defender.unit_id, def_cell)

	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var weapon: WeaponState = registry.create_state(weapon_id)

	var events: Array = []
	var action: AttackAction = AttackAction.new(
		attacker, defender, weapon, atk_cell, def_cell, false,
		Callable(grid, "cell_kind_at"), _balance, Rng.new(4242), events
	)
	return {"action": action, "attacker": attacker, "defender": defender, "grid": grid, "events": events}


func _count(points: Array, point: int) -> int:
	var n: int = 0
	for p: int in points:
		if p == point:
			n += 1
	return n


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
