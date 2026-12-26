extends StyleBox
## 右上切角矩形（精确几何件）：与局外页面 geo.sheet 的右上 45° 切角语言一致。
## 仅用于战斗 HUD 次级面板/标签/按钮底板（替代圆角 StyleBoxFlat 与默认 Button 主题）：
## 淡玻璃填充 + 深蓝灰细边 + 内侧霜白细线；只切右上角，其余三角保持直角。
## 用户 2026-12-27 口径：右侧栏圆角药丸/圆角矩形「AI 味」→ 统一成其他页面用的右上切角矩形。

var bg_color: Color = Color(0.87, 0.94, 0.98, 0.78)
var border_color: Color = Color(0.17, 0.29, 0.39, 0.90)
var border_width: float = 1.2
var frost_color: Color = Color(1.0, 1.0, 1.0, 0.72)
var frost_width: float = 1.0
var cut_size: float = 8.0
var show_frost: bool = true


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var w: float = rect.size.x
	var h: float = rect.size.y
	if w <= 0.0 or h <= 0.0:
		return
	var cut: float = clampf(cut_size, 0.0, minf(w, h) * 0.45)
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = x0 + w
	var y1: float = y0 + h
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(x0, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut),
		Vector2(x1, y1), Vector2(x0, y1),
	])
	if bg_color.a > 0.001:
		RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, _colors(pts.size(), bg_color))
	if border_width > 0.0 and border_color.a > 0.001:
		_stroke(to_canvas_item, pts, border_color, border_width)
	if show_frost and frost_width > 0.0 and frost_color.a > 0.001:
		var inset: float = border_width + 1.6
		if w > inset * 2.0 + 2.0 and h > inset * 2.0 + 2.0:
			var cut2: float = clampf(cut - inset * 0.45, 1.0, minf(w - inset * 2.0, h - inset * 2.0) * 0.45)
			var ipts: PackedVector2Array = PackedVector2Array([
				Vector2(x0 + inset, y0 + inset),
				Vector2(x1 - cut2 - inset * 0.6, y0 + inset),
				Vector2(x1 - inset, y0 + cut2 + inset * 0.6),
				Vector2(x1 - inset, y1 - inset),
				Vector2(x0 + inset, y1 - inset),
			])
			_stroke(to_canvas_item, ipts, frost_color, frost_width)


func _colors(count: int, color: Color) -> PackedColorArray:
	var out: PackedColorArray = PackedColorArray()
	for i: int in count:
		out.append(color)
	return out


func _stroke(to_canvas_item: RID, pts: PackedVector2Array, color: Color, width: float) -> void:
	var line: PackedVector2Array = PackedVector2Array(pts)
	line.append(pts[0])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, line, _colors(line.size(), color), width, true)
