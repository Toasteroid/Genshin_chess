class_name AiPathQuery
extends RefCounted
## P2.1：AI 唯一寻路/可达查询入口。
##
## 口径与玩家点击（BattlePathfinder / MoveRange）保持一致：
##   · 所有查询统一传 pass_side = actor.side：同阵营单位可穿过、不可停留；
##   · 飞行单位穿人不穿墙（ignore_occupants=true），门按可开=可过；
##   · 只读 pathfinder / grid，不写任何棋盘或单位状态。

static func find_path(pathfinder: BattlePathfinder, from_cell: Vector2i, to_cell: Vector2i,
		actor_side: int, flying: bool = false, through_doors: bool = false) -> Array[Vector2i]:
	if pathfinder == null or not pathfinder.is_ready():
		return []
	if through_doors:
		return pathfinder.find_path_through_doors(from_cell, to_cell, actor_side)
	return pathfinder.find_path(from_cell, to_cell, flying, actor_side)


static func is_reachable(pathfinder: BattlePathfinder, from_cell: Vector2i, to_cell: Vector2i,
		actor_side: int, flying: bool = false, through_doors: bool = false) -> bool:
	if pathfinder == null or not pathfinder.is_ready():
		return false
	if from_cell == to_cell:
		return true
	return not find_path(pathfinder, from_cell, to_cell, actor_side, flying, through_doors).is_empty()


static func steps(pathfinder: BattlePathfinder, from_cell: Vector2i, to_cell: Vector2i,
		actor_side: int, flying: bool = false, through_doors: bool = false) -> int:
	if pathfinder == null or not pathfinder.is_ready():
		return -1
	if from_cell == to_cell:
		return 0
	var path: Array[Vector2i] = find_path(pathfinder, from_cell, to_cell, actor_side, flying, through_doors)
	return -1 if path.is_empty() else path.size()


## 该格能否被穿越（含起步/途经）：地形/门/占用规则与 pathfinder.solid_for 同一真相。
static func can_traverse(pathfinder: BattlePathfinder, grid: GridState, cell: Vector2i,
		actor_side: int, flying: bool = false) -> bool:
	if grid == null or pathfinder == null or not pathfinder.is_ready():
		return false
	if not grid.is_inside(cell):
		return false
	# 闭合门按「可开=可过」参与规划；门格上有人时照样阻挡（除非飞行）。
	if grid.is_door(cell):
		return flying or grid.get_occupant(cell) < 0
	return not pathfinder.solid_for(cell, actor_side, flying)


## 该格能否作为落点：能穿越且没有任何单位占用（活人/尸体/同阵营都不能落在上面）。
static func can_stand(pathfinder: BattlePathfinder, grid: GridState, cell: Vector2i,
		actor_side: int, flying: bool = false) -> bool:
	if not can_traverse(pathfinder, grid, cell, actor_side, flying):
		return false
	return grid.get_occupant(cell) < 0
