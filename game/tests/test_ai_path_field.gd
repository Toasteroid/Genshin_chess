extends SceneTree
## 路线距离场（AiPathField）契约：
##   走路的人应该按「沿真实路线」的距离思考，而不是按直线距离 ——
##   否则屋里的梯度会指向最近的墙，走到门口又不敢出门（用户 2026-12-05 报的开门 bug）。
##
## 运行：godot --headless --path game -s res://tests/test_ai_path_field.gd

const GridState = preload("res://scripts/core/grid_state.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")

## 房间：墙 (6,6)-(14,14)，门在底边 (10,14)（关着）
const ROOM_MIN: Vector2i = Vector2i(6, 6)
const ROOM_MAX: Vector2i = Vector2i(14, 14)
const DOOR: Vector2i = Vector2i(10, 14)

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 路线距离场契约 ===")
	_test_room_gradient()
	_test_door_is_passable()
	_test_sealed_room()
	_test_flying_ignores_terrain()
	_test_deterministic()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _room_grid() -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(24, 24))
	for x: int in range(ROOM_MIN.x, ROOM_MAX.x + 1):
		for y: int in range(ROOM_MIN.y, ROOM_MAX.y + 1):
			if x == ROOM_MIN.x or x == ROOM_MAX.x or y == ROOM_MIN.y or y == ROOM_MAX.y:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(DOOR, CellKind.Type.OPEN)
	grid.set_door(DOOR, CellKind.Type.IMPASSABLE_COVER)
	return grid


func _enemy(grid: GridState, cell: Vector2i) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(11, UnitState.Side.ENEMY, {
		"level1": {"HP": 50, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.5, "STRIKE": 0.5, "SPEED": 4},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	grid.place_unit(unit.unit_id, cell)
	return unit


# ---------------------------------------------------------------- 1. 屋里的梯度指向门

func _test_room_gradient() -> void:
	var grid: GridState = _room_grid()
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var enemy: UnitState = _enemy(grid, Vector2i(4, 18))
	var field: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	_check("距离场覆盖了房间内外（%d 格）" % field.reached_cells(), field.reached_cells() > 100)
	var corner: int = field.value_at(Vector2i(8, 8))          # 房间左上角（离敌人直线最远/最近都无关）
	var at_door: int = field.value_at(Vector2i(10, 13))       # 门内侧
	var outside: int = field.value_at(Vector2i(10, 15))       # 门外
	_check("门口比房间角落更近（%d < %d）" % [at_door, corner], at_door < corner)
	_check("门外比门内更近（%d < %d）" % [outside, at_door], outside < at_door)
	var straight: int = BoardMetrics.chebyshev(Vector2i(8, 8), Vector2i(4, 18))
	_check("路线距离明显大于直线距离（%d > %d）—— 墙真的被绕过了" % [corner, straight],
		corner > straight)


# ---------------------------------------------------------------- 2. 关着的门算可过

func _test_door_is_passable() -> void:
	var grid: GridState = _room_grid()
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	_check("门此刻是关着的（前置）", not grid.is_door_open(DOOR))
	var enemy: UnitState = _enemy(grid, Vector2i(10, 18))
	var field: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	_check("关门不挡距离场（门外有值 %d）" % field.value_at(Vector2i(10, 16)),
		field.has(Vector2i(10, 16)))


# ---------------------------------------------------------------- 3. 封死的房间 = 不可达

func _test_sealed_room() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(24, 24))
	for x: int in range(6, 15):
		for y: int in range(6, 15):
			if x == 6 or x == 14 or y == 6 or y == 14:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var enemy: UnitState = _enemy(grid, Vector2i(20, 20))
	var field: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	_check("封死的房间里算不到（UNREACHABLE）",
		field.value_at(Vector2i(10, 10)) >= AiPathField.UNREACHABLE)


# ---------------------------------------------------------------- 4. 飞行忽略地形

func _test_flying_ignores_terrain() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(24, 24))
	for x: int in range(0, 24):
		grid.set_cell_kind(Vector2i(x, 12), CellKind.Type.IMPASSABLE_COVER)
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var enemy: UnitState = _enemy(grid, Vector2i(10, 20))
	var grounded: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	var flying: AiPathField = AiPathField.build(grid, finder, [enemy], 80, true)
	_check("地面单位被整面墙挡住（%d）" % grounded.value_at(Vector2i(10, 4)),
		grounded.value_at(Vector2i(10, 4)) >= AiPathField.UNREACHABLE)
	_check("飞行单位能穿过整面墙（%d）" % flying.value_at(Vector2i(10, 4)),
		flying.value_at(Vector2i(10, 4)) < AiPathField.UNREACHABLE)


# ---------------------------------------------------------------- 5. 确定性

func _test_deterministic() -> void:
	var grid: GridState = _room_grid()
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var enemy: UnitState = _enemy(grid, Vector2i(4, 18))
	var a: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	var b: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
	var same: bool = true
	for x: int in range(0, 24):
		for y: int in range(0, 24):
			if a.value_at(Vector2i(x, y)) != b.value_at(Vector2i(x, y)):
				same = false
	_check("两次构建结果完全一致", same)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
