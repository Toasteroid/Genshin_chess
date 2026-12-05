extends SceneTree
## Overwatch / 反应射击进入站位分的契约。
## 运行：godot --headless --path game -s res://tests/test_ai_overwatch.gd
##
## 覆盖：
##   1. 敌人处于监视时，它覆盖的格子**更危险**（威胁权重放大）
##   2. 我方站位能覆盖的敌人数量被正确统计（covered）
##   3. 覆盖更多敌人的格子得分更高（overwatch_cover_bonus 生效，权重为 0 时无差别）
##   4. 没有回归：无法开火时仍然会落到「落地监视」兜底

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== Overwatch 进入站位分 契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()

	_test_enemy_overwatch_raises_threat()
	_test_covered_count()
	_test_cover_bonus_changes_score()
	_test_hold_fallback()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _unit(p_id: int, p_side: int, p_hp: int = 90) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _grid(size: Vector2i = Vector2i(30, 14)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


func _pathfinder(grid: GridState) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	return finder


func _weapon(p_id: String) -> WeaponState:
	return _registry.create_state(p_id)


func _weapon_of(map: Dictionary) -> Callable:
	return func(unit_id: int) -> WeaponState:
		return map.get(unit_id, null) as WeaponState


# ---------------------------------------------------------------- 1. 敌人监视 = 更危险

func _test_enemy_overwatch_raises_threat() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(20, 7))
	var weapons: Dictionary = {11: _weapon("fatui_rifle")}
	var probe: Vector2i = Vector2i(15, 7)
	var calm: AiDangerMap = AiDangerMap.build(hero, [enemy], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of(weapons), 1)
	enemy.set_on_overwatch(true)
	var watchful: AiDangerMap = AiDangerMap.build(hero, [enemy], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of(weapons), 2)
	var v_calm: float = calm.value_at(probe)
	var v_watch: float = watchful.value_at(probe)
	_check("敌人在监视时该格更危险（%.2f -> %.2f）" % [v_calm, v_watch], v_watch < v_calm)
	_check("放大倍数 = overwatch_threat_mult（%.1f）" % _weights.overwatch_threat_mult,
		_weights.overwatch_threat_mult > 1.0)


# ---------------------------------------------------------------- 2. covered 统计

func _test_covered_count() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var a: UnitState = _unit(11, UnitState.Side.ENEMY)
	var b: UnitState = _unit(12, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(5, 7))
	grid.place_unit(11, Vector2i(12, 6))
	grid.place_unit(12, Vector2i(12, 8))
	var finder: BattlePathfinder = _pathfinder(grid)
	var slots: Array = TacticalPosition.gather(hero, Vector2i(5, 7), finder, grid, 4)
	var evaluated: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(hero, Vector2i(5, 7), _weapon("bow_01"), [a, b], grid, Callable(grid, "cell_kind_at"), _balance, _weights))
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(evaluated, Vector2i(5, 7))
	_check("原地能同时覆盖两个敌人（covered=%d）" % (0 if stay == null else stay.covered),
		stay != null and stay.covered == 2)


# ---------------------------------------------------------------- 3. 覆盖更多 => 分更高

func _test_cover_bonus_changes_score() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var a: UnitState = _unit(11, UnitState.Side.ENEMY)
	var b: UnitState = _unit(12, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(5, 7))
	grid.place_unit(11, Vector2i(12, 6))
	grid.place_unit(12, Vector2i(12, 8))
	var finder: BattlePathfinder = _pathfinder(grid)
	var slots: Array = TacticalPosition.gather(hero, Vector2i(5, 7), finder, grid, 4)
	# 同一批候选：把监视加分关掉，总分应整体降低「covered × bonus」
	var zero: AiWeights = AiWeights.from_dict(_weights.to_dict())
	zero.overwatch_cover_bonus = 0.0
	# 注意：evaluate 会**原地写** Slot 对象，所以两次评估必须各自 gather 一份，
	# 否则第二次会把第一次的结果覆盖掉，差值恒为 0（本次就踩了）。
	var slots_with: Array = TacticalPosition.gather(hero, Vector2i(5, 7), finder, grid, 4)
	var slots_without: Array = TacticalPosition.gather(hero, Vector2i(5, 7), finder, grid, 4)
	var with_bonus: Array = TacticalPosition.evaluate(slots_with, AiEvalContext.make(hero, Vector2i(5, 7), _weapon("bow_01"), [a, b], grid, Callable(grid, "cell_kind_at"), _balance, _weights))
	var without: Array = TacticalPosition.evaluate(slots_without, AiEvalContext.make(hero, Vector2i(5, 7), _weapon("bow_01"), [a, b], grid, Callable(grid, "cell_kind_at"), _balance, zero))
	var s_with: TacticalPosition.Slot = TacticalPosition.stay_slot(with_bonus, Vector2i(5, 7))
	var s_without: TacticalPosition.Slot = TacticalPosition.stay_slot(without, Vector2i(5, 7))
	if s_with == null or s_without == null:
		_check("两个权重下原地都在候选里", false)
		return
	var delta: float = s_with.total - s_without.total
	var expected: float = _weights.overwatch_cover_bonus * float(s_with.covered)
	_check("总分差 = covered × overwatch_cover_bonus（%.2f ≈ %.2f）" % [delta, expected],
		is_equal_approx(delta, expected))


# ---------------------------------------------------------------- 4. 兜底不回归

func _test_hold_fallback() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(5, 7))
	var finder: BattlePathfinder = _pathfinder(grid)
	var decision: AiDecision = AiBrain.decide(
		hero, Vector2i(5, 7), _weapon("bow_01"), finder, [], grid,
		Callable(grid, "cell_kind_at"), _balance, _weights, [], [], &"", null)
	_check("没有目标时仍然落地监视（%s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.OVERWATCH)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
