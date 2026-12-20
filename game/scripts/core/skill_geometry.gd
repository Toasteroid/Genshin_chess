class_name SkillGeometry
extends RefCounted
## 技能几何纯函数（公用，不写角色名）：
##   · 圆与格子相交（圆-方格只要有一点相交就算命中；直线距离 < radius）
##   · 直线路径经过的格子（Bresenham）
##   · 路径扫掠的判定圆心（起点 + 每位移 1.0 距离 + 终点额外一次）
##   · 直线移动技能的合法终点（欧氏距离 ≤ max_distance、可站立、直线中间格可通行；单位不阻挡）
## 坐标约定：格子 (x,y) 是中心在 (x,y) 的 1×1 正方形 [x-0.5,x+0.5]×[y-0.5,y+0.5]。

static func point_rect_distance(center: Vector2, cell: Vector2i) -> float:
	var dx: float = maxf(absf(center.x - float(cell.x)) - 0.5, 0.0)
	var dy: float = maxf(absf(center.y - float(cell.y)) - 0.5, 0.0)
	return sqrt(dx * dx + dy * dy)


static func circle_hits_cell(center: Vector2, cell: Vector2i, radius: float) -> bool:
	if radius <= 0.0:
		return false
	return point_rect_distance(center, cell) < radius - 1e-9


## 圆（圆心 center，连续坐标）相交的所有格子（可按 grid 过滤界内）；行优先（y 升序、x 升序）。
static func cells_in_circle(center: Vector2, radius: float, grid: GridState = null) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius <= 0.0:
		return out
	var min_x: int = int(floor(center.x - radius - 0.5))
	var max_x: int = int(ceil(center.x + radius + 0.5))
	var min_y: int = int(floor(center.y - radius - 0.5))
	var max_y: int = int(ceil(center.y + radius + 0.5))
	for cy: int in range(min_y, max_y + 1):
		for cx: int in range(min_x, max_x + 1):
			var cell: Vector2i = Vector2i(cx, cy)
			if grid != null and not grid.is_inside(cell):
				continue
			if circle_hits_cell(center, cell, radius):
				out.append(cell)
	return out


## 从 start 到 end 的直线经过的格子（含两端；Bresenham）。
static func line_cells(start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx: int = absi(end.x - start.x)
	var dy: int = absi(end.y - start.y)
	var sx: int = 1 if start.x < end.x else -1
	var sy: int = 1 if start.y < end.y else -1
	var err: int = dx - dy
	var x: int = start.x
	var y: int = start.y
	var guard: int = 0
	while guard < 1000:
		guard += 1
		out.append(Vector2i(x, y))
		if x == end.x and y == end.y:
			break
		var e2: int = 2 * err
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return out


## 扫掠判定圆心（格子中心坐标）：
##   起点 1 次 + 每位移 1.0 距离 1 次 + 终点额外 1 次。
## 终点若正好是 1.0 整点 → 会连续出现两个相同的终点圆心（按口径：到达终点额外判定一次）。
static func sweep_checks(start: Vector2i, end: Vector2i) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var a: Vector2 = Vector2(start)
	var b: Vector2 = Vector2(end)
	var total: float = a.distance_to(b)
	out.append(a)
	if total > 1e-9:
		var dir: Vector2 = (b - a) / total
		var k: int = 1
		while float(k) <= total + 1e-6:
			out.append(a + dir * float(k))
			k += 1
	out.append(b)
	return out


## 直线技能合法终点（不含起点自身）：界内、可站立、无人占据、欧氏距离 ≤ max_distance、
## 直线经过的中间格（除起点）都可通行（单位不阻挡：会被旋转命中）。
static func endpoint_cells(start: Vector2i, max_distance: float, grid: GridState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid == null or max_distance <= 0.0:
		return out
	var r: int = int(ceil(max_distance))
	for cy: int in range(start.y - r, start.y + r + 1):
		for cx: int in range(start.x - r, start.x + r + 1):
			var end: Vector2i = Vector2i(cx, cy)
			if end == start:
				continue
			if not grid.is_inside(end) or not grid.is_terrain_walkable(end):
				continue
			if grid.get_occupant(end) >= 0:
				continue
			var distance: float = Vector2(end - start).length()
			if distance > max_distance + 1e-6:
				continue
			var blocked: bool = false
			for cell: Vector2i in line_cells(start, end):
				if cell == start:
					continue
				if not grid.is_terrain_walkable(cell):
					blocked = true
					break
			if not blocked:
				out.append(end)
	return out
