extends SceneTree
## 真地图上的「屋子出门」结构守卫（妖精村）：
##   在真实地图里挑一扇门，确认它的**屋内**到「屋外敌人」的路线距离梯度是指向门口的，
##   而不是指向离敌人最近的墙角。这正是用户 2026-12-05 报的「先在屋里绕到左上角再出门」。
##
## 运行：godot --headless --path game -s res://tests/test_ai_fairy_door_gradient.gd

const LEVEL: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 真地图：屋门梯度指向门口 ===")
	# 注意：门是 MapLoader 建格时登记的（BattleScenario.from_json 不建地图几何）
	var map_data: MapData = ContentRegistry.load_map_data(LEVEL)
	_check("地图数据可解析", map_data != null and map_data.is_clean())
	if map_data == null:
		_finish()
		return
	var grid: GridState = MapLoader.load_grid(map_data)
	var door_total: int = 0
	for x: int in range(0, grid.get_grid_size().x):
		for y: int in range(0, grid.get_grid_size().y):
			if grid.is_door(Vector2i(x, y)):
				door_total += 1
	_check("真实地图里登记了门（%d 扇）" % door_total, door_total > 0)
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())

	# 找一扇「两侧都能走」的门，且它的一侧是一个小房间（屋内 < 200 格）
	var house: Dictionary = _find_house_door(grid)
	_check("地图里找到一间带门的屋子（门 %s）" % str(house.get("door", "?")),
		not house.is_empty())
	if house.is_empty():
		_finish()
		return
	var door: Vector2i = house["door"] as Vector2i
	var inside_cells: Array = house["inside"] as Array
	var outside_cell: Vector2i = house["outside"] as Vector2i

	# 用一个「屋外的敌人」建距离场，看屋内各格的值怎么分布
	var enemy: UnitState = UnitState.new()
	enemy.setup(99, UnitState.Side.ENEMY, {
		"level1": {"HP": 50, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.5, "STRIKE": 0.5, "SPEED": 4},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	enemy.begin_turn(2)
	grid.place_unit(99, outside_cell)
	var field: AiPathField = AiPathField.build(grid, finder, [enemy], 200, false)

	# 屋内的「离门最远的格子」必须比「门内侧的格子」远（梯度指向门）
	var farthest: Vector2i = inside_cells[0]
	var farthest_value: int = -1
	for cell: Vector2i in inside_cells:
		var value: int = field.value_at(cell)
		if value > farthest_value and value < AiPathField.UNREACHABLE:
			farthest_value = value
			farthest = cell
	var door_side: Vector2i = _door_inside_neighbor(grid, door, inside_cells)
	var door_side_value: int = field.value_at(door_side)
	_check("屋内最远的格子 %s 比门口 %s 远（%d > %d）" % [str(farthest), str(door_side),
		farthest_value, door_side_value],
		farthest_value > door_side_value and door_side_value < AiPathField.UNREACHABLE)
	_check("离敌人最近的屋内格子不是「最远角落」（否则说明梯度还是直线距离）",
		farthest != _nearest_inside_cell(grid, inside_cells, outside_cell))

	# 直线距离会骗人的证据：屋内最远角的直线距离可能比门口更近
	var straight_far: int = BoardMetrics.chebyshev(farthest, outside_cell)
	var straight_door: int = BoardMetrics.chebyshev(door_side, outside_cell)
	print("  直线距离：最远角 %d，门口 %d（路线距离：%d / %d）" % [
		straight_far, straight_door, farthest_value, door_side_value])
	_finish()


## 找一间「带门的屋子」：门两侧都能走，其中一侧的连通区域（门当墙）比较小（房间）。
func _find_house_door(grid: GridState) -> Dictionary:
	for x: int in range(1, grid.get_grid_size().x - 1):
		for y: int in range(1, grid.get_grid_size().y - 1):
			var door: Vector2i = Vector2i(x, y)
			if not grid.is_door(door):
				continue
			for dir: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var inside_seed: Vector2i = door + dir
				var outside_cell: Vector2i = door - dir
				if not grid.is_inside(inside_seed) or not grid.is_inside(outside_cell):
					continue
				if not grid.is_terrain_walkable(inside_seed) or not grid.is_terrain_walkable(outside_cell):
					continue
				var region: Array = _sealed_region(grid, inside_seed, 400)
				if region.size() >= 6 and region.size() <= 200:
					return {"door": door, "inside": region, "outside": outside_cell}
	return {}


## 把门当成墙，从 seed 出发能走到的连通区域（用来判断哪边是"屋里"）。
func _sealed_region(grid: GridState, seed: Vector2i, limit: int) -> Array:
	var seen: Dictionary = {seed: true}
	var frontier: Array[Vector2i] = [seed]
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < frontier.size() and seen.size() < limit:
		var cell: Vector2i = frontier[head]
		head += 1
		for d: Vector2i in dirs:
			var next: Vector2i = cell + d
			if seen.has(next) or not grid.is_inside(next):
				continue
			if grid.is_door(next) or not grid.is_terrain_walkable(next):
				continue
			seen[next] = true
			frontier.append(next)
	return seen.keys()


func _door_inside_neighbor(grid: GridState, door: Vector2i, inside_cells: Array) -> Vector2i:
	for raw: Variant in inside_cells:
		var cell: Vector2i = raw as Vector2i
		if BoardMetrics.chebyshev(cell, door) == 1:
			return cell
	return inside_cells[0] as Vector2i


func _nearest_inside_cell(grid: GridState, inside_cells: Array, outside_cell: Vector2i) -> Vector2i:
	var best: Vector2i = inside_cells[0] as Vector2i
	var best_distance: int = 1 << 30
	for raw: Variant in inside_cells:
		var cell: Vector2i = raw as Vector2i
		var distance: int = BoardMetrics.chebyshev(cell, outside_cell)
		if distance < best_distance:
			best_distance = distance
			best = cell
	return best


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
