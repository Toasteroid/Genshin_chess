class_name CombatLineOfSight
extends RefCounted
## 逻辑层：视线（LoS）几何。叶子模块，不依赖 GridState。
##
## 依据 P0-4（已确认）：
##   从格心到格心做 Bresenham 直线，途经的每一格若有「阻挡视线」属性则 LoS 断开。
##   起点格与终点格不参与阻挡判定（射手与目标所在的格子不挡自己）。
##
## 用 Callable 传入「该格是否挡视线」，因此本模块不依赖 GridState / CellKind，
## 保持零依赖，避免 core 与 combat 之间出现环。
##
## 注意：类名带 Combat 前缀，因为 addons/ai_perception/line_of_sight.gd 已占用全局类名 LineOfSight。


## Bresenham 射线经过的所有格，含起点与终点。
static func cells_on_ray(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = absi(to_cell.x - from_cell.x)
	var dy: int = absi(to_cell.y - from_cell.y)
	var step_x: int = 1 if from_cell.x < to_cell.x else -1
	var step_y: int = 1 if from_cell.y < to_cell.y else -1
	var err: int = dx - dy
	var current: Vector2i = from_cell

	while true:
		cells.append(current)
		if current == to_cell:
			break
		var doubled: int = err * 2
		if doubled > -dy:
			err -= dy
			current.x += step_x
		if doubled < dx:
			err += dx
			current.y += step_y

	return cells


## 起点与终点之间的「中间格」（不含两端）。掩体判定只看这些格。
static func cells_between(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var ray: Array[Vector2i] = cells_on_ray(from_cell, to_cell)
	if ray.size() <= 2:
		return []
	return ray.slice(1, ray.size() - 1)


## 视线是否通畅。is_blocking 接受 Vector2i 返回 bool。
static func has_clear_los(from_cell: Vector2i, to_cell: Vector2i, is_blocking: Callable) -> bool:
	if from_cell == to_cell:
		return true
	for cell: Vector2i in cells_between(from_cell, to_cell):
		if bool(is_blocking.call(cell)):
			return false
	return true
