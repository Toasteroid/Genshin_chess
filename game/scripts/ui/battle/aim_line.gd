class_name AimLine
extends RefCounted
## 表现层几何：瞄准虚线（UI-12-B 第 3 条）。
##
## 用户要求：选中我方单位后再选敌人，从我方**实际站位**拉一条蓝色虚线到敌人；
## 线上与「阻挡 LoS 的地块」重合的那一段变**红色**。
##
## 纯几何：输入两个格心 + 格子类型查询，输出参数区间与虚线分段 —— headless 可断言。

const EPS: float = 0.0001


## A→B 线段上，被「阻挡 LoS 的格子」覆盖的参数区间列表（Vector2(t0, t1)，0..1）。
##
## ⚠️ **必须用 `CombatLineOfSight.cells_between()` 给出的格子集合**，不能用「线段与所有格子矩形求交」：
## 后者会把只是被线段**擦到角**的格子也算成阻挡。实测真实地图 25440 对里 2398 对（9.4%）误报，
## 表现就是用户报的「瞄准线是红的，敌人却照样打中」——那一枪 LoS 其实是通的。
static func blocked_ranges(
	from_cell: Vector2i,
	to_cell: Vector2i,
	cell_kind_of: Callable
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if cell_kind_of == null or from_cell == to_cell:
		return out
	var p0: Vector2 = Vector2(from_cell.x + 0.5, from_cell.y + 0.5)
	var p1: Vector2 = Vector2(to_cell.x + 0.5, to_cell.y + 0.5)
	for cell: Vector2i in CombatLineOfSight.cells_between(from_cell, to_cell):
		if not CellKind.blocks_los(int(cell_kind_of.call(cell))):
			continue
		var span: Vector2 = _clip_segment_to_cell(p0, p1, cell)
		if span.y - span.x <= EPS:
			# 线段只掠过该格的一点：退化为「该格中心在线段上的投影」附近一小段
			var t: float = _project_t(p0, p1, Vector2(cell.x + 0.5, cell.y + 0.5))
			span = Vector2(clampf(t - 0.004, 0.0, 1.0), clampf(t + 0.004, 0.0, 1.0))
		out.append(span)
	if out.is_empty():
		return out
	# 合并重叠区间（按起点排序后扫一遍）
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var merged: Array[Vector2] = [out[0]]
	for index: int in range(1, out.size()):
		var current: Vector2 = out[index]
		var last: Vector2 = merged[merged.size() - 1]
		if current.x <= last.y + EPS:
			merged[merged.size() - 1] = Vector2(last.x, maxf(last.y, current.y))
		else:
			merged.append(current)
	return merged


## 把一点投影到线段上的参数 t（0..1）。
static func _project_t(p0: Vector2, p1: Vector2, point: Vector2) -> float:
	var d: Vector2 = p1 - p0
	var length_squared: float = d.dot(d)
	if length_squared <= EPS:
		return 0.0
	return clampf((point - p0).dot(d) / length_squared, 0.0, 1.0)


## 线段与一格矩形的相交参数区间（Liang–Barsky）。无交返回 (0,0)。
static func _clip_segment_to_cell(p0: Vector2, p1: Vector2, cell: Vector2i) -> Vector2:
	var t0: float = 0.0
	var t1: float = 1.0
	var d: Vector2 = p1 - p0
	var low: Vector2 = Vector2(cell.x, cell.y)
	var high: Vector2 = Vector2(cell.x + 1.0, cell.y + 1.0)
	# x 轴
	if absf(d.x) < EPS:
		if p0.x < low.x or p0.x > high.x:
			return Vector2.ZERO
	else:
		var ta: float = (low.x - p0.x) / d.x
		var tb: float = (high.x - p0.x) / d.x
		if ta > tb:
			var swap_x: float = ta
			ta = tb
			tb = swap_x
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return Vector2.ZERO
	# y 轴
	if absf(d.y) < EPS:
		if p0.y < low.y or p0.y > high.y:
			return Vector2.ZERO
	else:
		var tc: float = (low.y - p0.y) / d.y
		var td: float = (high.y - p0.y) / d.y
		if tc > td:
			var swap_y: float = tc
			tc = td
			td = swap_y
		t0 = maxf(t0, tc)
		t1 = minf(t1, td)
		if t0 > t1:
			return Vector2.ZERO
	return Vector2(clampf(t0, 0.0, 1.0), clampf(t1, 0.0, 1.0))


## 画虚线：落在 blocked_ranges 里的段用 blocked_color，其余用 ok_color。
static func draw(
	canvas: CanvasItem,
	from_px: Vector2,
	to_px: Vector2,
	blocked_ranges: Array[Vector2],
	ok_color: Color,
	blocked_color: Color,
	dash_length: float = 7.0,
	gap_length: float = 5.0,
	width: float = 2.0
) -> void:
	if canvas == null:
		return
	var delta: Vector2 = to_px - from_px
	var total: float = delta.length()
	if total <= EPS:
		return
	var direction: Vector2 = delta / total
	var stride: float = maxf(1.0, dash_length + gap_length)
	var cursor: float = 0.0
	while cursor < total:
		var dash_end: float = minf(cursor + dash_length, total)
		var t_mid: float = ((cursor + dash_end) * 0.5) / total
		var color: Color = blocked_color if is_blocked(t_mid, blocked_ranges) else ok_color
		canvas.draw_line(from_px + direction * cursor, from_px + direction * dash_end, color, width)
		cursor += stride


## 某个参数点是否落在阻挡区间里。
static func is_blocked(t: float, blocked_ranges: Array[Vector2]) -> bool:
	for span: Vector2 in blocked_ranges:
		if t >= span.x - EPS and t <= span.y + EPS:
			return true
	return false