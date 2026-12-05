extends SceneTree
## 威胁图（Danger Map）契约。
## 运行：godot --headless --path game -s res://tests/test_ai_danger.gd
##
## 覆盖：
##   1. 敌人在射程内且视线通 -> 该格危险（负分）；墙后 -> 安全（unseen_bonus）
##   2. **射程是新的信息来源**：站在敌人射程外 = 完全安全（老逐格判定表达不了）
##   3. 半掩体比空地安全
##   4. 重火力更吓人（威胁权重随武器 attack 缩放）
##   5. 站位打分确实用威胁图（同一格，有图/无图都给了合法值；有图时等于查表结果）
##   6. 构建耗时可控（大图上 13 敌人 < 500ms）
##   7. 确定性：同输入两次构建结果一致；空敌人 -> 全安全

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
	print("=== 威胁图（Danger Map）契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()

	_test_cover_and_range()
	_test_out_of_range_is_safe()
	_test_heavy_weapon_scarier()
	_test_position_uses_map()
	_test_build_cost_on_big_map()
	_test_deterministic_and_empty()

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


func _grid(size: Vector2i = Vector2i(40, 20)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


func _weapon(p_id: String) -> WeaponState:
	return _registry.create_state(p_id)


func _weapon_of(map: Dictionary) -> Callable:
	return func(unit_id: int) -> WeaponState:
		return map.get(unit_id, null) as WeaponState


# ---------------------------------------------------------------- 1. 掩体与视线

func _test_cover_and_range() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var sniper: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(10, 10))
	grid.place_unit(11, Vector2i(20, 10))
	# 在 (14,10) 放一格半掩体：让 (13,10) 站的人有掩体
	grid.set_cell_kind(Vector2i(14, 10), CellKind.Type.PASSABLE_COVER)
	var map_open: AiDangerMap = AiDangerMap.build(hero, [sniper], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of({11: _weapon("sniper_01")}), 3)
	var v_open: float = map_open.value_at(Vector2i(16, 9))
	var v_cover: float = map_open.value_at(Vector2i(13, 10))
	_check("视线内空地为负（%.1f）" % v_open, v_open < 0.0)
	_check("半掩体（%.1f）比空地（%.1f）安全" % [v_cover, v_open], v_cover > v_open)
	# 墙后：完全看不到
	var wall_grid: GridState = _grid()
	wall_grid.place_unit(11, Vector2i(20, 10))
	for x: int in range(0, 40):
		if x != 20:
			wall_grid.set_cell_kind(Vector2i(x, 12), CellKind.Type.IMPASSABLE_COVER)
	var map_wall: AiDangerMap = AiDangerMap.build(hero, [sniper], wall_grid,
		Callable(wall_grid, "cell_kind_at"), _weights, _weapon_of({11: _weapon("sniper_01")}), 3)
	var v_wall: float = map_wall.value_at(Vector2i(15, 13))
	_check("墙后安全（%.1f >= 0）" % v_wall, v_wall >= 0.0)


# ---------------------------------------------------------------- 2. 射程信息

func _test_out_of_range_is_safe() -> void:
	var grid: GridState = _grid(Vector2i(60, 20))
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var rifle: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(10, 10))
	var map: AiDangerMap = AiDangerMap.build(hero, [rifle], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of({11: _weapon("fatui_rifle")}), 5)
	var in_range: float = map.value_at(Vector2i(14, 10))
	var out_range: float = map.value_at(Vector2i(50, 10))
	_check("射程内危险（%.1f）" % in_range, in_range < 0.0)
	_check("射程外完全安全（%.1f > %.1f）" % [out_range, in_range], out_range > in_range)
	_check("射程外 = 安全基线（%.1f）" % out_range, is_equal_approx(out_range, _weights.unseen_bonus))


# ---------------------------------------------------------------- 3. 重火力更吓人

func _test_heavy_weapon_scarier() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var a: UnitState = _unit(11, UnitState.Side.ENEMY)
	var b: UnitState = _unit(12, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(10, 5))
	grid.place_unit(12, Vector2i(10, 15))
	var probe_a: AiDangerMap = AiDangerMap.build(hero, [a], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of({11: _weapon("standard_pistol")}), 1)
	var probe_b: AiDangerMap = AiDangerMap.build(hero, [b], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of({12: _weapon("sniper_01")}), 1)
	var light: float = probe_a.value_at(Vector2i(12, 5))
	var heavy: float = probe_b.value_at(Vector2i(12, 15))
	_check("狙击枪（%.1f）比手枪（%.1f）更危险" % [heavy, light], heavy < light)


# ---------------------------------------------------------------- 4. 站位打分用图

func _test_position_uses_map() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER, 90)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(6, 10))
	grid.place_unit(11, Vector2i(20, 10))
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var map: AiDangerMap = AiDangerMap.build(hero, [enemy], grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of({11: _weapon("bow_01")}), 2)
	var slots: Array = TacticalPosition.gather(hero, Vector2i(6, 10), finder, grid, 5)
	var with_map: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(hero, Vector2i(6, 10), _weapon("bow_01"), [enemy], grid, Callable(grid, "cell_kind_at"), _balance, _weights, null, map))
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(with_map, Vector2i(6, 10))
	_check("有威胁图时 guard 等于查表值（%.2f）" % (0.0 if stay == null else stay.guard),
		stay != null and is_equal_approx(stay.guard, map.value_at(Vector2i(6, 10))))
	# 无图（老行为）也要能跑通，不崩
	var without: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(hero, Vector2i(6, 10), _weapon("bow_01"), [enemy], grid, Callable(grid, "cell_kind_at"), _balance, _weights, null, null))
	_check("没有威胁图时退回逐格判定（不崩）", not without.is_empty())


# ---------------------------------------------------------------- 5. 大图耗时

func _test_build_cost_on_big_map() -> void:
	var grid: GridState = _grid(Vector2i(115, 90))
	var enemies: Array = []
	for index: int in 13:
		var unit: UnitState = _unit(100 + index, UnitState.Side.ENEMY)
		var cell: Vector2i = Vector2i(10 + (index % 5) * 8, 10 + (index / 5) * 9)
		grid.place_unit(unit.unit_id, cell)
		enemies.append(unit)
	var weapons: Dictionary = {}
	for index: int in 13:
		weapons[100 + index] = _weapon("fatui_rifle")
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var start: int = Time.get_ticks_usec()
	var map: AiDangerMap = AiDangerMap.build(hero, enemies, grid,
		Callable(grid, "cell_kind_at"), _weights, _weapon_of(weapons), 9)
	var elapsed_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	_check("大地图 13 敌人构建耗时 %.1fms < 500ms（覆盖 %d 格）" % [elapsed_ms, map.cells],
		elapsed_ms < 500.0)


# ---------------------------------------------------------------- 6. 确定性 / 空集合

func _test_deterministic_and_empty() -> void:
	var grid: GridState = _grid()
	var hero: UnitState = _unit(1, UnitState.Side.PLAYER)
	var a: UnitState = _unit(11, UnitState.Side.ENEMY)
	var b: UnitState = _unit(12, UnitState.Side.ENEMY)
	grid.place_unit(11, Vector2i(10, 5))
	grid.place_unit(12, Vector2i(14, 9))
	var weapons: Dictionary = {11: _weapon("bow_01"), 12: _weapon("sniper_01")}
	var m1: AiDangerMap = AiDangerMap.build(hero, [a, b], grid, Callable(grid, "cell_kind_at"),
		_weights, _weapon_of(weapons), 4)
	var m2: AiDangerMap = AiDangerMap.build(hero, [b, a], grid, Callable(grid, "cell_kind_at"),
		_weights, _weapon_of(weapons), 4)
	var same: bool = true
	for y: int in 20:
		for x: int in 20:
			if not is_equal_approx(m1.value_at(Vector2i(x, y)), m2.value_at(Vector2i(x, y))):
				same = false
	_check("两次构建（敌人顺序不同）结果一致", same)
	var empty: AiDangerMap = AiDangerMap.build(hero, [], grid,
		Callable(grid, "cell_kind_at"), _weights, Callable(), 4)
	_check("没有敌人时处处安全（%.1f）" % empty.value_at(Vector2i(5, 5)),
		is_equal_approx(empty.value_at(Vector2i(5, 5)), 0.0))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
