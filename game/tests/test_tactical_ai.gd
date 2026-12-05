extends SceneTree
## 战术 AI（v2）契约自测 —— 先红后绿。
## 运行：godot --headless --path game -s res://tests/test_tactical_ai.gd
##
## 用户口径（2026-12-05）：
##   近战：主动往敌人脸上冲，能贴到就打。
##   远程：太远拉近、太近后撤，把敌人卡在**自己射程的边缘**。
##   一切以「在尽量获取掩体防护的前提下打出最高 DPR」为目标。
##
## 本套件只测决策层：不跑战斗、不改状态。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== 战术 AI v2 决策契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()

	_test_ranged_kites_when_too_close()
	_test_ranged_closes_when_too_far()
	_test_melee_charges()
	_test_melee_attacks_when_adjacent()
	_test_move_always_affordable()
	_test_deterministic()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_hp: int = 90, p_speed: int = 5) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": p_speed},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _weapon(p_id: String) -> WeaponState:
	return _registry.create_state(p_id)


func _grid(size: Vector2i = Vector2i(20, 12)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


func _pathfinder(grid: GridState) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	return finder


func _decide(actor: UnitState, weapon: WeaponState, targets: Array,
		grid: GridState, finder: BattlePathfinder) -> AiDecision:
	return AiBrain.decide(
		actor, grid.get_cell_of(actor.unit_id), weapon, finder, targets, grid,
		Callable(grid, "cell_kind_at"), _balance, _weights, [], [])


func _budget_ok(actor: UnitState, decision: AiDecision) -> bool:
	if decision.kind != AiDecision.Kind.MOVE:
		return true
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	return ApEconomy.can_purchase(actor.get_ap(), ApEconomy.move_cost(decision.path.size(), speed))


# ---------------------------------------------------------------- 远程：太近要后撤

func _test_ranged_kites_when_too_close() -> void:
	var grid: GridState = _grid()
	var archer: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(11, Vector2i(8, 5))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")
	var d0: int = BoardMetrics.chebyshev(Vector2i(5, 5), Vector2i(8, 5))
	var decision: AiDecision = _decide(archer, bow, [enemy], grid, finder)
	_check("远程太近：决策应为走位（当前 %s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.MOVE)
	if decision.kind == AiDecision.Kind.MOVE:
		var d1: int = BoardMetrics.chebyshev(decision.dest_cell, Vector2i(8, 5))
		_check("远程太近：落点比原地更远（%d -> %d）" % [d0, d1], d1 > d0)
		_check("远程太近：落点仍在射程内（%d <= %d）" % [d1, bow.definition.max_range],
			d1 <= bow.definition.max_range)


# ---------------------------------------------------------------- 远程：太远要拉近

func _test_ranged_closes_when_too_far() -> void:
	var grid: GridState = _grid()
	var archer: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(11, Vector2i(15, 5))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")
	var decision: AiDecision = _decide(archer, bow, [enemy], grid, finder)
	_check("远程太远：决策应为走位（当前 %s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.MOVE)
	if decision.kind == AiDecision.Kind.MOVE:
		var d1: int = BoardMetrics.chebyshev(decision.dest_cell, Vector2i(15, 5))
		_check("远程太远：落点更接近（13 -> %d）" % d1, d1 < 13)


# ---------------------------------------------------------------- 近战：往脸上冲

func _test_melee_charges() -> void:
	var grid: GridState = _grid()
	var blade: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(3, 5))
	grid.place_unit(11, Vector2i(12, 5))
	var finder: BattlePathfinder = _pathfinder(grid)
	var sword: WeaponState = _weapon("sword_01")
	var decision: AiDecision = _decide(blade, sword, [enemy], grid, finder)
	_check("近战：决策应为冲脸（当前 %s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.MOVE)
	if decision.kind == AiDecision.Kind.MOVE:
		var d1: int = BoardMetrics.chebyshev(decision.dest_cell, Vector2i(12, 5))
		_check("近战：落点更接近（9 -> %d）" % d1, d1 < 9)


# ---------------------------------------------------------------- 近战：贴脸就打

func _test_melee_attacks_when_adjacent() -> void:
	var grid: GridState = _grid()
	var blade: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(11, Vector2i(6, 5))
	var finder: BattlePathfinder = _pathfinder(grid)
	var sword: WeaponState = _weapon("sword_01")
	var decision: AiDecision = _decide(blade, sword, [enemy], grid, finder)
	_check("近战贴脸：决策应为开火（当前 %s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.ATTACK)
	if decision.kind == AiDecision.Kind.ATTACK:
		_check("近战贴脸：目标是相邻敌人", decision.target_unit_id == 11)


# ---------------------------------------------------------------- 预算：绝不规划付不起的路

func _test_move_always_affordable() -> void:
	var grid: GridState = _grid(Vector2i(24, 12))
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(21, 6))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")
	for ap: int in [0, 1, 2]:
		var archer: UnitState = _unit(1, UnitState.Side.PLAYER)
		archer.set_ap(ap)
		grid.place_unit(1, Vector2i(1, 6))
		finder.sync_cells([Vector2i(1, 6), Vector2i(21, 6)])
		var decision: AiDecision = _decide(archer, bow, [enemy], grid, finder)
		_check("AP=%d：返回的移动必须付得起（%s）" % [ap, decision.label()],
			_budget_ok(archer, decision))
		grid.remove_unit(1)


# ---------------------------------------------------------------- 确定性

func _test_deterministic() -> void:
	var grid: GridState = _grid()
	var archer: UnitState = _unit(1, UnitState.Side.PLAYER)
	var a: UnitState = _unit(11, UnitState.Side.ENEMY)
	var b: UnitState = _unit(12, UnitState.Side.ENEMY, 40)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(11, Vector2i(9, 3))
	grid.place_unit(12, Vector2i(9, 7))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")
	var d1: AiDecision = _decide(archer, bow, [a, b], grid, finder)
	var d2: AiDecision = _decide(archer, bow, [b, a], grid, finder)
	_check("确定性：同一局面两次决策一致",
		d1.kind == d2.kind and d1.dest_cell == d2.dest_cell
		and d1.target_unit_id == d2.target_unit_id and d1.path == d2.path)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
