extends RefCounted
## 测试辅助：把单位摆到某格，并且**同步寻路缓存**。
##
## 为什么需要：`GridState` 是棋盘状态的唯一所有者，但 `BattlePathfinder` 内部
## 还持有一份 `AStarGrid2D` 固体缓存。测试里为了摆局面直接 `grid.place_unit()` 而不
## 同步寻路器，会让「刚腾空的格子仍算被占」——和线上悔棋那个 bug 是同一类问题。
##
## 用法（`-s` 脚本里）：
##   const GridPlace = preload("res://tests/support/grid_place.gd")
##   GridPlace.move_unit(scene.grid, scene.pathfinder, unit_id, cell)


## 把单位放到 cell（会先移除旧位置）。返回 place_unit 的结果。
## `pathfinder` 传 null 表示该用例不涉及寻路，不做同步。
static func move_unit(
	grid: GridState,
	pathfinder: BattlePathfinder,
	unit_id: int,
	cell: Vector2i
) -> bool:
	if grid == null:
		return false
	# 先确认目标格可用，再动手 —— 否则「先摘掉再放失败」会让单位凭空消失（测试里踩过）
	if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
		return false
	var occupant: int = grid.get_occupant(cell)
	if occupant != -1 and occupant != unit_id:
		return false
	var previous: Vector2i = grid.get_cell_of(unit_id) if grid.has_unit(unit_id) else Vector2i(-1, -1)
	if grid.has_unit(unit_id):
		grid.remove_unit(unit_id)
	var placed: bool = grid.place_unit(unit_id, cell)
	if pathfinder != null and placed:
		# 两格都要同步：旧格腾空、新格被占
		pathfinder.sync_cells([previous, cell])
	return placed


## 断言辅助：寻路器的缓存必须与棋盘一致（每格占用状态对得上）。
## 返回不一致的格子列表，空表示一致。
static func stale_cells(grid: GridState, pathfinder: BattlePathfinder) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid == null or pathfinder == null:
		return out
	var size: Vector2i = grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			var terrain_solid: bool = not grid.is_terrain_walkable(cell)
			var occupant: int = grid.get_occupant(cell)
			var should_be_solid: bool = terrain_solid or occupant != -1
			# 用 A* 缓存值（cached_solid，不触发自动刷新）对拍，守卫才有牙齿：
			# bug 4 修复后 is_cell_solid/solid/find_path 每次都会 refresh 自愈，
			# 若这里直接调 is_cell_solid 就永远测不出「缓存与棋盘不一致」。
			if pathfinder.cached_solid(cell) != should_be_solid:
				out.append(cell)
	return out