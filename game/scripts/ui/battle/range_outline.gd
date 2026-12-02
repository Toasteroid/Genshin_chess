class_name RangeOutline
extends RefCounted
## 表现层几何：把「同一档位的连通地块」画成一圈**圆角荧光描边**（UI-12-B）。
##
## 用户要求（2026-11-21）：像 XCOM2 那样只在连续区域的**外边界**描一圈荧光边框，
## 有圆角、有发光；**相邻的两个区域各画自己的一圈，不合并轮廓**。
##
## 上一版错在：每段边各自判断内缩、圆角弧圆心按象限猜 —— 线条歪扭、圆角对不上。
## 现在改成标准做法：
##   ① 取边界有向边 → 串成闭环；
##   ② 合并共线点（只留拐角）；
##   ③ 把整个闭环**统一内缩** inset（拐角用两条偏移直线的交点）；
##   ④ 每个拐角用**相切圆弧**（半径 r）替换尖角；
##   ⑤ 描三遍（粗+淡、中+较淡、细+实）做出发光。
##
## 纯几何：输入格子集合，输出线段与圆弧 —— 不读棋盘、不改状态，headless 可断言。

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


## 一个连通区域的边界闭环（格坐标，整数顶点，首尾不重复）。
## 走向固定：上边向右、右边向下、下边向左、左边向上（屏幕坐标下的顺时针）。
static func boundary_loops(component: Array[Vector2i]) -> Array:
	var inside: Dictionary = {}
	for cell: Vector2i in component:
		inside[cell] = true
	var outgoing: Dictionary = {}   # "x,y" -> Array[Vector2i]
	for cell: Vector2i in component:
		if not inside.has(cell + Vector2i(0, -1)):
			_add_edge(outgoing, Vector2i(cell.x, cell.y), Vector2i(cell.x + 1, cell.y))
		if not inside.has(cell + Vector2i(1, 0)):
			_add_edge(outgoing, Vector2i(cell.x + 1, cell.y), Vector2i(cell.x + 1, cell.y + 1))
		if not inside.has(cell + Vector2i(0, 1)):
			_add_edge(outgoing, Vector2i(cell.x + 1, cell.y + 1), Vector2i(cell.x, cell.y + 1))
		if not inside.has(cell + Vector2i(-1, 0)):
			_add_edge(outgoing, Vector2i(cell.x, cell.y + 1), Vector2i(cell.x, cell.y))

	var loops: Array = []
	while not outgoing.is_empty():
		var start_key: String = outgoing.keys()[0]
		var start: Vector2i = _parse_vertex(start_key)
		var loop: Array[Vector2i] = [start]
		var current: Vector2i = start
		var previous_direction: Vector2i = Vector2i.ZERO
		var guard: int = 0
		while guard < 10000:
			guard += 1
			var key: String = _vertex_key(current)
			if not outgoing.has(key) or (outgoing[key] as Array).is_empty():
				break
			var candidates: Array = outgoing[key]
			# 优先「右转」（保持贴着外轮廓走），避免在捏合点走出自交的环
			var chosen_index: int = 0
			for index: int in candidates.size():
				var direction: Vector2i = (candidates[index] as Vector2i) - current
				if _is_right_turn(previous_direction, direction):
					chosen_index = index
					break
			var next_vertex: Vector2i = candidates[chosen_index]
			candidates.remove_at(chosen_index)
			if candidates.is_empty():
				outgoing.erase(key)
			previous_direction = next_vertex - current
			current = next_vertex
			if current == start:
				break
			loop.append(current)
		if loop.size() >= 4:
			loops.append(loop)
	return loops


## 合并共线顶点，只保留拐角（闭环）。
static func simplify(loop: Array) -> Array:
	if loop.size() < 3:
		return loop.duplicate()
	var out: Array = []
	var count: int = loop.size()
	for index: int in count:
		var previous: Vector2i = loop[(index - 1 + count) % count]
		var current: Vector2i = loop[index]
		var next: Vector2i = loop[(index + 1) % count]
		var incoming: Vector2i = current - previous
		var outgoing_dir: Vector2i = next - current
		if incoming == outgoing_dir:
			continue   # 直线中间点，丢掉
		out.append(current)
	return out


## 整个闭环统一向内缩 `inset` 像素（拐角取两条偏移直线的交点）。
## 输入是已 simplify 的闭环（格坐标），输出是像素坐标顶点。
static func inset_loop(loop: Array, cell_size: float, inset: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for vertex: Vector2i in loop:
		points.append(Vector2(vertex.x * cell_size, vertex.y * cell_size))
	var count: int = points.size()
	var out: Array[Vector2] = []
	if count < 3:
		return out
	for index: int in count:
		var previous: Vector2 = points[(index - 1 + count) % count]
		var current: Vector2 = points[index]
		var next: Vector2 = points[(index + 1) % count]
		var inward_in: Vector2 = _inward_normal(previous, current)
		var inward_out: Vector2 = _inward_normal(current, next)
		# 只有 90° 拐角时这个写法精确；共线点已被 simplify 去掉
		out.append(current + (inward_in + inward_out) * inset)
	return out


## 顺时针走向（屏幕坐标 y 向下）时的内侧法线。
static func _inward_normal(from: Vector2, to: Vector2) -> Vector2:
	var direction: Vector2 = (to - from).normalized()
	return Vector2(-direction.y, direction.x)


## 只取最大闭环（外轮廓）。移动范围不画内部障碍洞，避免看起来像“孤岛”。
static func outer_loop(loops: Array) -> Array:
	var best: Array = []
	var best_area: float = -1.0
	for raw: Variant in loops:
		var loop: Array = raw as Array
		var area: float = 0.0
		for index: int in loop.size():
			var a: Vector2i = loop[index]
			var b: Vector2i = loop[(index + 1) % loop.size()]
			area += float(a.x * b.y - b.x * a.y)
		area = absf(area)
		if area > best_area:
			best_area = area
			best = loop
	return best


## 画一个连通区域：统一内缩的闭环 + 相切圆角 + 三遍描边做发光。
static func draw_region(
	canvas: CanvasItem,
	component: Array[Vector2i],
	color: Color,
	cell_size: float,
	width: float = 2.5,
	inset: float = 3.0,
	radius: float = 8.0,
	include_holes: bool = true
) -> void:
	if canvas == null or component.is_empty():
		return
	var loops: Array = boundary_loops(component)
	if not include_holes:
		loops = [outer_loop(loops)]
	for loop_variant: Variant in loops:
		var loop: Array = simplify(loop_variant as Array)
		if loop.size() < 3:
			continue
		var points: Array[Vector2] = inset_loop(loop, cell_size, inset)
		if points.size() < 3:
			continue
		# 发光：从粗到细描三遍（粗的淡、细的实）
		stroke_loop(canvas, points, radius, Color(color.r, color.g, color.b, 0.10), width * 4.5)
		stroke_loop(canvas, points, radius, Color(color.r, color.g, color.b, 0.22), width * 2.4)
		stroke_loop(canvas, points, radius, color, width)


## 绿色武器射程：与移动范围同一套圆角几何，但描边改为虚线。
static func draw_dashed_region(
	canvas: CanvasItem,
	component: Array[Vector2i],
	color: Color,
	cell_size: float,
	width: float = 2.5,
	inset: float = 3.0,
	radius: float = 8.0,
	include_holes: bool = false,
	dash: float = 8.0
) -> void:
	if canvas == null or component.is_empty():
		return
	var loops: Array = boundary_loops(component)
	if not include_holes:
		loops = [outer_loop(loops)]
	for loop_variant: Variant in loops:
		var loop: Array = simplify(loop_variant as Array)
		if loop.size() < 3:
			continue
		var points: Array[Vector2] = inset_loop(loop, cell_size, inset)
		if points.size() < 3:
			continue
		for pass_data: Array in [
			[Color(color.r, color.g, color.b, 0.10), width * 4.5],
			[Color(color.r, color.g, color.b, 0.22), width * 2.4],
			[color, width],
		]:
			_dashed_rounded_loop(canvas, points, radius, pass_data[0] as Color, float(pass_data[1]), dash)


static func _dashed_rounded_loop(canvas: CanvasItem, points: Array[Vector2], radius: float,
		color: Color, width: float, dash: float) -> void:
	var count: int = points.size()
	if count < 3:
		return
	var tangent_in: Array[Vector2] = []
	var tangent_out: Array[Vector2] = []
	var centers: Array[Vector2] = []
	var cuts: Array[float] = []
	for index: int in count:
		var previous: Vector2 = points[(index - 1 + count) % count]
		var current: Vector2 = points[index]
		var next: Vector2 = points[(index + 1) % count]
		var incoming: Vector2 = (current - previous).normalized()
		var outgoing: Vector2 = (next - current).normalized()
		var cross: float = incoming.x * outgoing.y - incoming.y * outgoing.x
		var cut: float = minf(radius, minf((current - previous).length(), (next - current).length()) * 0.5)
		if cross <= EPS or cut <= EPS:
			tangent_in.append(current)
			tangent_out.append(current)
			centers.append(current)
			cuts.append(0.0)
			continue
		tangent_in.append(current - incoming * cut)
		tangent_out.append(current + outgoing * cut)
		centers.append(current + (_inward_normal(previous, current) + _inward_normal(current, next)) * cut)
		cuts.append(cut)
	for index: int in count:
		var next_index: int = (index + 1) % count
		canvas.draw_dashed_line(tangent_out[index], tangent_in[next_index], color, width, dash, true, true)
	for index: int in count:
		if cuts[index] <= EPS:
			continue
		var center: Vector2 = centers[index]
		var start_angle: float = (tangent_in[index] - center).angle()
		var end_angle: float = (tangent_out[index] - center).angle()
		var sweep: float = end_angle - start_angle
		while sweep > PI:
			sweep -= TAU
		while sweep < -PI:
			sweep += TAU
		var steps: int = maxi(3, int(absf(sweep) * cuts[index] / 4.0))
		var prev: Vector2 = center + Vector2(cos(start_angle), sin(start_angle)) * cuts[index]
		for s: int in range(1, steps + 1):
			var angle: float = start_angle + sweep * float(s) / float(steps)
			var next_point: Vector2 = center + Vector2(cos(angle), sin(angle)) * cuts[index]
			canvas.draw_dashed_line(prev, next_point, color, width, dash, true, true)
			prev = next_point


## 把闭环按圆角描出来：**凸角**用相切圆弧替换尖角，**凹角保持尖角**，拐角之间画直线段。
##
## 为什么凹角不圆：凹角的圆心在区域外侧，半径与切点关系不再是 cut（要 √2·cut），
## 之前按凸角公式套就会画出「小疙瘩」。XCOM 的凹角本来也是尖的。
static func stroke_loop(
	canvas: CanvasItem,
	points: Array[Vector2],
	radius: float,
	color: Color,
	width: float
) -> void:
	var count: int = points.size()
	if count < 3:
		return
	var tangent_in: Array[Vector2] = []
	var tangent_out: Array[Vector2] = []
	var centers: Array[Vector2] = []
	var cuts: Array[float] = []
	for index: int in count:
		var previous: Vector2 = points[(index - 1 + count) % count]
		var current: Vector2 = points[index]
		var next: Vector2 = points[(index + 1) % count]
		var incoming: Vector2 = (current - previous).normalized()
		var outgoing: Vector2 = (next - current).normalized()
		# 闭环是顺时针走向（屏幕坐标），凸角的叉积 > 0
		var cross: float = incoming.x * outgoing.y - incoming.y * outgoing.x
		var cut: float = minf(radius, minf((current - previous).length(), (next - current).length()) * 0.5)
		var is_convex: bool = cross > EPS
		if not is_convex or cut <= EPS:
			tangent_in.append(current)
			tangent_out.append(current)
			centers.append(current)
			cuts.append(0.0)
			continue
		tangent_in.append(current - incoming * cut)
		tangent_out.append(current + outgoing * cut)
		centers.append(current + (_inward_normal(previous, current) + _inward_normal(current, next)) * cut)
		cuts.append(cut)

	# 1) 拐角之间的直线段
	for index: int in count:
		var next_index: int = (index + 1) % count
		canvas.draw_line(tangent_out[index], tangent_in[next_index], color, width, true)

	# 2) 凸角圆弧
	for index: int in count:
		if cuts[index] <= EPS:
			continue
		var center: Vector2 = centers[index]
		var start_angle: float = (tangent_in[index] - center).angle()
		var end_angle: float = (tangent_out[index] - center).angle()
		var sweep: float = end_angle - start_angle
		while sweep > PI:
			sweep -= TAU
		while sweep < -PI:
			sweep += TAU
		if absf(sweep) <= EPS:
			continue
		canvas.draw_arc(center, cuts[index], start_angle, start_angle + sweep, 10, color, width, true)


static func _add_edge(outgoing: Dictionary, from_vertex: Vector2i, to_vertex: Vector2i) -> void:
	var key: String = _vertex_key(from_vertex)
	if not outgoing.has(key):
		outgoing[key] = []
	(outgoing[key] as Array).append(to_vertex)


static func _vertex_key(vertex: Vector2i) -> String:
	return "%d,%d" % [vertex.x, vertex.y]


static func _parse_vertex(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))


static func _is_right_turn(previous_direction: Vector2i, direction: Vector2i) -> bool:
	if previous_direction == Vector2i.ZERO:
		return false
	var cross: int = previous_direction.x * direction.y - previous_direction.y * direction.x
	return cross > 0