extends Control
## 选人页空槽：方角长方形 + 右上切角虚线轮廓 + 居中「空位」。
## 属于表现层小构件；空槽只是占位，不接输入。

const StyleClass = preload("res://scripts/ui/party_select_style.gd")
const DASH_COLOR: Color = Color(0.06, 0.17, 0.27, 0.32)


func _init() -> void:
	custom_minimum_size = StyleClass.TILE_SIZE
	size = StyleClass.TILE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_meta("empty_slot", true)


func _ready() -> void:
	resized.connect(queue_redraw)
	var caption: Label = StyleClass.label("空位", 12, StyleClass.KIT_INK_FAINT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2(6.0, 6.0), size - Vector2(12.0, 12.0))
	var points: PackedVector2Array = _chamfered_outline(rect, 16.0)
	for index: int in range(0, points.size() - 1, 2):
		draw_line(points[index], points[index + 1], DASH_COLOR, 1.2, true)


func _chamfered_outline(rect: Rect2, cut: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	_append_edge(points, Vector2(x0, y0), Vector2(x1 - cut, y0))
	_append_edge(points, Vector2(x1 - cut, y0), Vector2(x1, y0 + cut))
	_append_edge(points, Vector2(x1, y0 + cut), Vector2(x1, y1))
	_append_edge(points, Vector2(x1, y1), Vector2(x0, y1))
	_append_edge(points, Vector2(x0, y1), Vector2(x0, y0))
	points.append(points[0])
	return points


func _append_edge(points: PackedVector2Array, from: Vector2, to: Vector2) -> void:
	var steps: int = maxi(2, int(from.distance_to(to) / 7.0))
	for index: int in steps:
		points.append(from.lerp(to, float(index) / float(steps)))
