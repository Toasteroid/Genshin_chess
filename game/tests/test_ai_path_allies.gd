extends SceneTree
## P2.1 守卫：AI 寻路统一口径（同阵营可穿不可停留、敌军/.地形阻挡、门感知路线、飞行走廊）。
## 运行：godot --headless --path game -s res://tests/test_ai_path_allies.gd

const GridStateClass = preload("res://scripts/core/grid_state.gd")
const UnitStateClass = preload("res://scripts/core/unit_state.gd")
const PathQuery = preload("res://scripts/core/ai/ai_path_query.gd")
const Position = preload("res://scripts/core/ai/tactical_position.gd")

var _checks: int = 0
var _failures: int = 0
var _sides: Dictionary = {}
var _active_by_id: Dictionary = {}


func _initialize() -> void:
	print("=== P2.1 AI 寻路统一：友军可穿不可停留 / 门 / 阻挡 ===")
	_test_corridor_allies()
	_test_enemy_blocks()
	_test_door_route()
	_test_deterministic()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _unit(uid: int, side: int, cell: Vector2i, grid: GridState) -> UnitState:
	var unit: UnitState = UnitStateClass.new()
	unit.setup(uid, side, {
		"level1": {"HP": 30, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.6, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	grid.place_unit(unit.unit_id, cell)
	_sides[unit.unit_id] = side
	return unit


func _finder(grid: GridState, units: Array) -> BattlePathfinder:
	_sides.clear()
	_active_by_id.clear()
	for u: UnitState in units:
		_sides[u.unit_id] = u.side
		_active_by_id[u.unit_id] = u.is_active()
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, func(uid: int) -> bool: return bool(_active_by_id.get(uid, false)))
	finder.set_unit_side_lookup(func(uid: int) -> int: return int(_sides.get(uid, -1)))
	finder.rebuild()
	return finder


func _corridor_grid(size: Vector2i, open_row: int) -> GridState:
	var grid: GridState = GridStateClass.new()
	grid.set_grid_size(size)
	for x: int in size.x:
		for y: int in size.y:
			if y != open_row:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	return grid


func _test_corridor_allies() -> void:
	var grid: GridState = _corridor_grid(Vector2i(12, 5), 2)
	var actor: UnitState = _unit(1, UnitState.Side.ENEMY, Vector2i(1, 2), grid)
	var ally_a: UnitState = _unit(2, UnitState.Side.ENEMY, Vector2i(3, 2), grid)
	var ally_b: UnitState = _unit(3, UnitState.Side.ENEMY, Vector2i(4, 2), grid)
	var finder: BattlePathfinder = _finder(grid, [actor, ally_a, ally_b])
	var path: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(1, 2), Vector2i(8, 2), actor.side)
	_check("1 格走廊：AI 可穿过两名友军（路径 %d 步）" % path.size(), path.size() == 7)
	_check("路径包含友军 A 所在格 (3,2)", path.has(Vector2i(3, 2)))
	_check("路径包含友军 B 所在格 (4,2)", path.has(Vector2i(4, 2)))
	_check("同阵营友军格可穿越（can_traverse=true）", PathQuery.can_traverse(finder, grid, Vector2i(3, 2), actor.side))
	_check("同阵营友军格不可停留（can_stand=false）", not PathQuery.can_stand(finder, grid, Vector2i(3, 2), actor.side))
	var slots: Array = Position.gather(actor, Vector2i(1, 2), finder, grid, 8)
	var dest_slot: TacticalPosition.Slot = null
	var has_ally_slot: bool = false
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot.cell == Vector2i(8, 2):
			dest_slot = slot
		if slot.cell == Vector2i(3, 2) or slot.cell == Vector2i(4, 2):
			has_ally_slot = true
	_check("TacticalPosition.gather：目标空格可达且路径穿过友军", dest_slot != null and dest_slot.path.has(Vector2i(3, 2)))
	_check("TacticalPosition.gather：不把友军所在格当作落点", not has_ally_slot)


func _test_enemy_blocks() -> void:
	var grid: GridState = _corridor_grid(Vector2i(12, 5), 2)
	var actor: UnitState = _unit(1, UnitState.Side.ENEMY, Vector2i(1, 2), grid)
	var enemy: UnitState = _unit(9, UnitState.Side.PLAYER, Vector2i(4, 2), grid)
	var finder: BattlePathfinder = _finder(grid, [actor, enemy])
	var path: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(1, 2), Vector2i(8, 2), actor.side)
	_check("1 格走廊：敌军仍阻挡路径", path.is_empty())
	_check("敌方单位格不可穿越也不可停留",
		not PathQuery.can_traverse(finder, grid, Vector2i(4, 2), actor.side) and not PathQuery.can_stand(finder, grid, Vector2i(4, 2), actor.side))


func _room_grid() -> GridState:
	var grid: GridState = GridStateClass.new()
	grid.set_grid_size(Vector2i(16, 12))
	for x: int in range(2, 9):
		for y: int in range(2, 9):
			if x == 2 or x == 8 or y == 2 or y == 8:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	var door: Vector2i = Vector2i(5, 8)
	grid.set_cell_kind(door, CellKind.Type.OPEN)
	grid.set_door(door, CellKind.Type.IMPASSABLE_COVER)
	return grid


func _test_door_route() -> void:
	var grid: GridState = _room_grid()
	var actor: UnitState = _unit(1, UnitState.Side.ENEMY, Vector2i(4, 5), grid)
	var ally: UnitState = _unit(2, UnitState.Side.ENEMY, Vector2i(5, 6), grid)
	var target: UnitState = _unit(9, UnitState.Side.PLAYER, Vector2i(5, 10), grid)
	var finder: BattlePathfinder = _finder(grid, [actor, ally, target])
	var direct: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(4, 5), Vector2i(5, 9), actor.side)
	var through: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(4, 5), Vector2i(5, 9), actor.side, false, true)
	_check("闭合门：普通 find_path 不能直接穿门", direct.is_empty())
	_check("闭合门：门感知路线可达且包含门格", not through.is_empty() and through.has(Vector2i(5, 8)))
	var clipped: Array[Vector2i] = Position.clip_before_closed_door(through, grid)
	_check("门感知路线在执行前截到闭合门之前（不含门格）", clipped.is_empty() or not clipped.has(Vector2i(5, 8)))
	var slots: Array = Position.gather(actor, Vector2i(4, 5), finder, grid, 6)
	var traverses_door: bool = false
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot.cell.y > 8:
			traverses_door = true
	_check("TacticalPosition.gather：闭合门按可开=可过参与站位规划", traverses_door)


func _test_deterministic() -> void:
	var grid: GridState = _corridor_grid(Vector2i(12, 5), 2)
	var actor: UnitState = _unit(1, UnitState.Side.ENEMY, Vector2i(1, 2), grid)
	var ally: UnitState = _unit(2, UnitState.Side.ENEMY, Vector2i(3, 2), grid)
	var finder: BattlePathfinder = _finder(grid, [actor, ally])
	var a: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(1, 2), Vector2i(8, 2), actor.side)
	var b: Array[Vector2i] = PathQuery.find_path(finder, Vector2i(1, 2), Vector2i(8, 2), actor.side)
	_check("同一输入两次查询路径完全一致（确定性）", a == b)
