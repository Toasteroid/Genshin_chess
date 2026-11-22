class_name RangeOutline
extends RefCounted
## 表现层几何：把「同一档位的连通地块」画成一圈**圆角描边**（UI-12-B 第 2 条）。
##
## 用户要求（2026-11-21）：像 XCOM2 那样，只在连续区域的**外边界**描一圈荧光边框，
## 而不是逐格填充；**相邻的两个区域各画自己的一圈，不合并轮廓**。
##
## 纯几何：输入格子集合，输出边界线段与圆角弧 —— 不读棋盘、不改状态，方便 headless 断言。
## 已知取舍：**凹角保持直角**（只对凸角做圆角），因为凹角圆角需要判定缺失象限的朝向，
## 收益低、易出错；实际地图上凹角几乎看不出来。

const EPS: float = 0.0001


## 把同一档位的格子按 4 邻域切成若干连通区域。
static func components(cells: Array[Vector2i]) -> Array:
	var remaining: Dictionary = {}
	for cell: Vector2i in cells:
		remaining[cell] = true
	var out: Array = []
	while not remaining.is_empty():
		var start: Vector2i = remaining.keys()[0]
		var component: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		remaining.erase(start)
		while not queue.is_empty():
			var current: Vector2i = queue.pop_back()
			component.append(current)
			for offset: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var neighbor: Vector2i = current + offset
				if remaining.has(neighbor):
					remaining.erase(neighbor)
					queue.append(neighbor)
		out.append(component)
	return out


## 一个连通区域的边界线段（单位 = 格；不含圆角处理）。
## 每条线段是 [起点: Vector2, 终点: Vector2]。
static func boundary_edges(component: Array[Vector2i]) -> Array:
	var inside: Dictionary = {}
	for cell: Vector2i in component:
		inside[cell] = true
	var edges: Array = []
	for cell: Vector2i in component:
		var left: float = cell.x
		var top: float = cell.y
		var right: float = cell.x + 1.0
		var bottom: float = cell.y + 1.0
		if not inside.has(cell + Vector2i(0, -1)):
			edges.append([Vector2(left, top), Vector2(right, top)])
		if not inside.has(cell + Vector2i(0, 1)):
			edges.append([Vector2(left, bottom), Vector2(right, bottom)])
		if not inside.has(cell + Vector2i(-1, 0)):
			edges.append([Vector2(left, top), Vector2(left, bottom)])
		if not inside.has(cell + Vector2i(1, 0)):
			edges.append([Vector2(right, top), Vector2(right, bottom)])
	return edges


## 凸角顶点（只被一个格子占据的格点）。每个元素 {vertex: Vector2i, inward: Vector2}。
## inward 指向「区域内侧」（即那个唯一被占据的象限方向）。
static func convex_corners(component: Array[Vector2i]) -> Array:
	var inside: Dictionary = {}
	for cell: Vector2i in component:
		inside[cell] = true
	var corners: Array = []
	var seen_vertices: Dictionary = {}
	for cell: Vector2i in component:
		for vertex: Vector2i in [
				Vector2i(cell.x, cell.y), Vector2i(cell.x + 1, cell.y),
				Vector2i(cell.x, cell.y + 1), Vector2i(cell.x + 1, cell.y + 1)]:
			if seen_vertices.has(vertex):
				continue
			seen_vertices[vertex] = true
			var occupied: Array[Vector2i] = []
			for corner_cell: Vector2i in [
					Vector2i(vertex.x - 1, vertex.y - 1),
					Vector2i(vertex.x, vertex.y - 1),
					Vector2i(vertex.x - 1, vertex.y),
					Vector2i(vertex.x, vertex.y)]:
				if inside.has(corner_cell):
					occupied.append(corner_cell)
			if occupied.size() != 1:
				continue   # 0/2/3/4 个象限都不是「凸角」
			var only: Vector2i = occupied[0]
			# inward：从顶点指向该象限内部
			var inward: Vector2 = Vector2(
				-1.0 if only.x < vertex.x else 1.0,
				-1.0 if only.y < vertex.y else 1.0)
			corners.append({"vertex": vertex, "inward": inward})
	return corners

## 把一条边界线段按圆角要求缩短：两端若紧挨凸角，就各自让出 radius。
static func shorten_edge(edge: Array, radius: float, convex_vertices: Dictionary) -> Array:
	var from: Vector2 = edge[0]
	var to: Vector2 = edge[1]
	var direction: Vector2 = (to - from).normalized()
	var start: Vector2 = from
	var end: Vector2 = to
	if convex_vertices.has(_vertex_key(from)):
		start = from + direction * radius
	if convex_vertices.has(_vertex_key(to)):
		end = to - direction * radius
	return [start, end]


## 画一个连通区域：边界线段（已缩短）+ 凸角圆弧，整体按 inset 向区域内缩。
## `cell_size` 是格子边长（像素）；几何在「格」坐标系里算，画的时候乘上去。
static func draw_region(
	canvas: CanvasItem,
	component: Array[Vector2i],
	color: Color,
	cell_size: float,
	width: float = 2.0,
	inset: float = 3.0,
	radius: float = 5.0
) -> void:
	if canvas == null or component.is_empty():
		return
	var inside: Dictionary = {}
	for cell: Vector2i in component:
		inside[cell] = true
	var corners: Array = convex_corners(component)
	var corner_lookup: Dictionary = {}
	for corner: Dictionary in corners:
		corner_lookup[_vertex_key(corner["vertex"] as Vector2i)] = corner["inward"]

	# 1) 直线段：按格坐标算出，再换算到像素 + 内缩
	for edge: Array in boundary_edges(component):
		var shortened: Array = shorten_edge(edge, radius / maxf(1.0, cell_size), corner_lookup)
		var a: Vector2 = _to_pixel(shortened[0], inside, cell_size, inset)
		var b: Vector2 = _to_pixel(shortened[1], inside, cell_size, inset)
		canvas.draw_line(a, b, color, width)

	# 2) 凸角圆弧：圆心在顶点内侧 (radius+inset) 处，跨 90°
	for corner: Dictionary in corners:
		var vertex: Vector2i = corner["vertex"]
		var inward: Vector2 = corner["inward"]
		var center: Vector2 = Vector2(vertex.x * cell_size, vertex.y * cell_size) \
			+ inward * (radius + inset)
		var start_angle: float = _arc_start_angle(inward)
		canvas.draw_arc(center, radius, start_angle, start_angle + PI * 0.5, 8, color, width, true)


## 顶点 -> 像素坐标，并按「朝区域内侧」内缩。
## 只有一侧有格子时（凸角）向内缩；两侧都有格子时（直边）沿法线内缩。
static func _to_pixel(point: Vector2, inside: Dictionary, cell_size: float, inset: float) -> Vector2:
	var pixel: Vector2 = Vector2(point.x * cell_size, point.y * cell_size)
	var gx: int = int(round(point.x))
	var gy: int = int(round(point.y))
	var left_occupied: bool = inside.has(Vector2i(gx - 1, gy - 1)) or inside.has(Vector2i(gx - 1, gy))
	var right_occupied: bool = inside.has(Vector2i(gx, gy - 1)) or inside.has(Vector2i(gx, gy))
	var up_occupied: bool = inside.has(Vector2i(gx - 1, gy - 1)) or inside.has(Vector2i(gx, gy - 1))
	var down_occupied: bool = inside.has(Vector2i(gx - 1, gy)) or inside.has(Vector2i(gx, gy))
	if not left_occupied:
		pixel.x += inset
	if not right_occupied:
		pixel.x -= inset
	if not up_occupied:
		pixel.y += inset
	if not down_occupied:
		pixel.y -= inset
	return pixel


## 圆弧起始角：让弧线从「离开这条边」的方向扫到「进入下一条边」的方向。
static func _arc_start_angle(inward: Vector2) -> float:
	# inward = (-1,-1) 左上象限 -> 弧从 180° 扫到 270°
	if inward.x < 0.0 and inward.y < 0.0:
		return PI
	if inward.x > 0.0 and inward.y < 0.0:
		return PI * 1.5
	if inward.x > 0.0 and inward.y > 0.0:
		return 0.0
	return PI * 0.5


static func _vertex_key(vertex: Vector2i) -> String:
	return "%d,%d" % [vertex.x, vertex.y]