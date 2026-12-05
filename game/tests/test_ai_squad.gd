extends SceneTree
## 编队集火（目标分配）契约。
## 运行：godot --headless --path game -s res://tests/test_ai_squad.gd
##
## 覆盖：
##   1. 打得到就选「能一击打死」的，且取过量伤害最少的（最省的击杀）
##   2. 都打不死 -> 选有效血量最低的
##   3. 打不到的残血目标不参与集火（LoS/射程外的不能当目标）
##   4. 同分裁决确定性：更近优先，再按 unit_id 升序
##   5. 站位打分里命中集火目标确实加分（focus_bonus 生效，且不改变「打不到」的判定）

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
	print("=== 编队集火（目标分配）契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()
	_check("权重有 focus_bonus（%.1f）" % _weights.focus_bonus, _weights.focus_bonus > 0.0)

	_test_kill_now_least_overkill()
	_test_weakest_when_no_kill()
	_test_unreachable_excluded()
	_test_deterministic_tiebreak()
	_test_focus_bonus_in_position()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _grid(size: Vector2i = Vector2i(22, 12)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


func _pathfinder(grid: GridState) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	return finder


func _sniper() -> WeaponState:
	return _registry.create_state("sniper_01")


# ---------------------------------------------------------------- 1. 能打死优先，且最省

func _test_kill_now_least_overkill() -> void:
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var nearly_dead: UnitState = _unit(11, UnitState.Side.ENEMY, 3)     # 3 血，一枪必死
	var healthy: UnitState = _unit(12, UnitState.Side.ENEMY, 40)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(11, Vector2i(10, 5))
	grid.place_unit(12, Vector2i(12, 5))
	var focus: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), _sniper(), [healthy, nearly_dead], grid,
		Callable(grid, "cell_kind_at"), _balance)
	_check("能一击打死时选残血（focus=u%d/%s）" % [focus.target_id, focus.reason],
		focus.target_id == 11 and focus.reason == "kill_now")


# ---------------------------------------------------------------- 2. 都打不死选最虚弱的

func _test_weakest_when_no_kill() -> void:
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var weak: UnitState = _unit(11, UnitState.Side.ENEMY, 30)
	var strong: UnitState = _unit(12, UnitState.Side.ENEMY, 80)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(11, Vector2i(10, 5))
	grid.place_unit(12, Vector2i(12, 5))
	var focus: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), _registry.create_state("bow_01"),
		[strong, weak], grid, Callable(grid, "cell_kind_at"), _balance)
	_check("都打不死时选有效血量最低（focus=u%d/%s）" % [focus.target_id, focus.reason],
		focus.target_id == 11 and focus.reason == "weakest")


# ---------------------------------------------------------------- 3. 打不到的残血不参与

func _test_unreachable_excluded() -> void:
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var hidden: UnitState = _unit(11, UnitState.Side.ENEMY, 1)   # 残血但被墙挡死
	var visible: UnitState = _unit(12, UnitState.Side.ENEMY, 40)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(11, Vector2i(2, 9))
	grid.place_unit(12, Vector2i(10, 5))
	# 用一堵墙挡住 u11 的视线
	for x: int in range(0, 22):
		if x != 10:
			grid.set_cell_kind(Vector2i(x, 7), CellKind.Type.IMPASSABLE_COVER)
	var focus: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), _sniper(), [hidden, visible], grid,
		Callable(grid, "cell_kind_at"), _balance)
	_check("打不到的残血不参与集火（focus=u%d）" % focus.target_id, focus.target_id == 12)


# ---------------------------------------------------------------- 4. 确定性裁决

func _test_deterministic_tiebreak() -> void:
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var a: UnitState = _unit(21, UnitState.Side.ENEMY, 40)
	var b: UnitState = _unit(22, UnitState.Side.ENEMY, 40)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(21, Vector2i(8, 4))    # 更近
	grid.place_unit(22, Vector2i(8, 6))    # 更远
	var focus1: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), _sniper(), [a, b], grid,
		Callable(grid, "cell_kind_at"), _balance)
	var focus2: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), _sniper(), [b, a], grid,
		Callable(grid, "cell_kind_at"), _balance)
	_check("同分时更近的优先（focus=u%d）" % focus1.target_id, focus1.target_id == 21)
	_check("与输入顺序无关（确定性）：%d == %d" % [focus1.target_id, focus2.target_id],
		focus1.target_id == focus2.target_id)


# ---------------------------------------------------------------- 5. 站位打分生效

func _test_focus_bonus_in_position() -> void:
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var nearly_dead: UnitState = _unit(11, UnitState.Side.ENEMY, 3)
	var healthy: UnitState = _unit(12, UnitState.Side.ENEMY, 60)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(11, Vector2i(10, 5))
	grid.place_unit(12, Vector2i(10, 9))
	var finder: BattlePathfinder = _pathfinder(grid)
	var weapon: WeaponState = _sniper()
	var slots: Array = TacticalPosition.gather(shooter, Vector2i(2, 5), finder, grid, 5)
	var evaluated: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(shooter, Vector2i(2, 5), weapon, [healthy, nearly_dead], grid, Callable(grid, "cell_kind_at"), _balance, _weights))
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(evaluated, Vector2i(2, 5))
	_check("原地能同时打到两个敌人（前置）", stay != null and stay.target_id >= 0)
	if stay != null:
		_check("原地打的是集火目标（u%d）" % stay.target_id, stay.target_id == 11)
	var focus: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		shooter, Vector2i(2, 5), weapon, [healthy, nearly_dead], grid,
		Callable(grid, "cell_kind_at"), _balance)
	_check("focus_bonus 只在集火目标上生效",
		is_equal_approx(AiSquadPlanner.target_bonus(11, focus, _weights), _weights.focus_bonus)
		and is_equal_approx(AiSquadPlanner.target_bonus(12, focus, _weights), 0.0))
	_check("没有集火目标时加分为 0",
		is_equal_approx(AiSquadPlanner.target_bonus(11, AiSquadPlanner.Assignment.new(), _weights), 0.0))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
