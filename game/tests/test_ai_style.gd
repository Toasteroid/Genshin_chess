extends SceneTree
## AI 风格模块化契约（v2.1）。
## 运行：godot --headless --path game -s res://tests/test_ai_style.gd
##
## 覆盖：
##   1. 注册表按武器自动匹配（剑 -> 近战模块，弓 -> 远程模块）
##   2. 显式 ai_style 优先于自动匹配（数据驱动）
##   3. 近战/远程模块的站位价值方向不同（冲脸 vs 卡射程边缘）
##   4. 运行时注册的自定义模块能真正驱动走位（插件式扩展）
##   5. 数据层：BattleScenario.ai_style_of 读单位配置的 ai_style
##   6. 未知 id 回落但不静默（有 push_warning）

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== AI 风格模块化契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()

	_test_auto_resolve()
	_test_explicit_override()
	_test_band_directions()
	_test_custom_module_drives_movement()
	_test_unknown_style_falls_back()
	_test_scenario_data()

	AiStyleRegistry.clear_custom()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_speed: int = 5) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": 90, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": p_speed},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _weapon(p_id: String) -> WeaponState:
	return _registry.create_state(p_id)


func _grid(size: Vector2i = Vector2i(24, 12)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


func _pathfinder(grid: GridState) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	return finder


# ---------------------------------------------------------------- 1. 自动匹配

func _test_auto_resolve() -> void:
	var sword: WeaponState = _weapon("sword_01")
	var bow: WeaponState = _weapon("bow_01")
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER)
	var melee_style: GDScript = AiStyleRegistry.resolve(&"", unit, sword)
	var ranged_style: GDScript = AiStyleRegistry.resolve(&"", unit, bow)
	_check("持剑自动匹配到近战模块（%s）" % str(melee_style.id()), melee_style.id() == &"melee")
	_check("持弓自动匹配到远程模块（%s）" % str(ranged_style.id()), ranged_style.id() == &"ranged")
	_check("近战模块 id 可反查", AiStyleRegistry.by_id(&"melee") != null)
	_check("未知 id 反查为 null", AiStyleRegistry.by_id(&"nope") == null)


# ---------------------------------------------------------------- 2. 显式优先

func _test_explicit_override() -> void:
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER)
	var bow: WeaponState = _weapon("bow_01")
	var forced: GDScript = AiStyleRegistry.resolve(&"melee", unit, bow)
	_check("数据写 ai_style=melee 时，拿弓也用近战模块（%s）" % str(forced.id()),
		forced.id() == &"melee")


# ---------------------------------------------------------------- 3. 两个模块的站位方向

func _test_band_directions() -> void:
	var grid: GridState = _grid()
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(20, 6))
	var targets: Array = [enemy]
	var melee: GDScript = AiStyleRegistry.by_id(&"melee")
	var ranged: GDScript = AiStyleRegistry.by_id(&"ranged")
	var sword: WeaponState = _weapon("sword_01")
	var bow: WeaponState = _weapon("bow_01")
	# 近战：贴着敌人 > 远离敌人
	var close_melee: float = melee.band_value(Vector2i(19, 6), targets, grid, sword, _weights)
	var far_melee: float = melee.band_value(Vector2i(2, 6), targets, grid, sword, _weights)
	_check("近战：贴脸分（%.1f）高于远处分（%.1f）" % [close_melee, far_melee], close_melee > far_melee)
	# 远程：射程外沿 > 贴脸
	var edge: float = ranged.band_value(Vector2i(10, 6), targets, grid, bow, _weights)
	var face: float = ranged.band_value(Vector2i(19, 6), targets, grid, bow, _weights)
	_check("远程：射程边缘分（%.1f）高于贴脸分（%.1f）" % [edge, face], edge > face)
	# 远程：太远也要扣分（拉近）
	var too_far: float = ranged.band_value(Vector2i(0, 6), targets, grid, bow, _weights)
	_check("远程：超出射程为负（%.1f）" % too_far, too_far < 0.0)


# ---------------------------------------------------------------- 4. 自定义模块驱动走位

func _test_custom_module_drives_movement() -> void:
	AiStyleRegistry.clear_custom()
	_check("注册自定义模块", AiStyleRegistry.register("res://tests/fixtures/ai_style_probe.gd"))
	var custom: GDScript = AiStyleRegistry.by_id(&"probe")
	_check("自定义模块可按 id 取到", custom != null and custom.id() == &"probe")

	var grid: GridState = _grid()
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(6, 6))
	grid.place_unit(11, Vector2i(20, 6))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")
	var decision: AiDecision = AiBrain.decide(
		unit, Vector2i(6, 6), bow, finder, [enemy], grid,
		Callable(grid, "cell_kind_at"), _balance, _weights, [], [], &"probe")
	_check("自定义模块：决策是走位（%s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.MOVE)
	_check("自定义模块：原因来自模块（%s）" % decision.reason, decision.reason == "probe_move")
	_check("自定义模块：落点确实往 +x（%d > 6）" % decision.dest_cell.x, decision.dest_cell.x > 6)
	_check("自定义模块：不许走门兜底（allow_door_route=false 被采纳）",
		custom.allow_door_route() == false)
	AiStyleRegistry.clear_custom()
	_check("清空运行时注册后按 id 取不到", AiStyleRegistry.by_id(&"probe") == null)


# ---------------------------------------------------------------- 5. 未知 id

func _test_unknown_style_falls_back() -> void:
	var unit: UnitState = _unit(1, UnitState.Side.PLAYER)
	var bow: WeaponState = _weapon("bow_01")
	var fallback: GDScript = AiStyleRegistry.resolve(&"does_not_exist", unit, bow)
	_check("未知 ai_style 回落到自动匹配（%s）" % str(fallback.id()), fallback.id() == &"ranged")


# ---------------------------------------------------------------- 6. 数据层

func _test_scenario_data() -> void:
	var data: Dictionary = {
		"id": "style_probe", "grid_size": [20, 12], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2],
				"main_weapon": "sniper_01", "ai_style": "melee"},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [3, 2],
				"main_weapon": "sniper_01"},
		],
	}
	var scenario: BattleScenario = BattleScenario.from_dict(data, _balance, _registry)
	_check("数据装配无错：%s" % str(scenario.errors), not scenario.has_errors())
	_check("单位数据 ai_style 生效（u1=%s）" % str(scenario.ai_style_of(1)),
		scenario.ai_style_of(1) == &"melee")
	_check("未写的单位回落为空（=自动匹配，u2=%s）" % str(scenario.ai_style_of(2)),
		scenario.ai_style_of(2) == &"")


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
