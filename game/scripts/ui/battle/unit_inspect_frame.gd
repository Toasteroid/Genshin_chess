extends Control
## 查看单位模式：屏幕边缘的一圈细线框（类似瞄准框线）。
## 只画边缘细线 + 四角准星括号 + 四边中点短刻线；不拦截鼠标（mouse_filter=IGNORE），不参与任何逻辑。

const MARGIN: float = 14.0
const CORNER_LEN: float = 42.0
const CORNER_WIDTH: float = 2.4
const EDGE_WIDTH: float = 1.2
const LINE_COLOR: Color = Color(0.88, 0.78, 0.54, 0.92)
const DIM_COLOR: Color = Color(0.88, 0.78, 0.54, 0.34)
const TICK_LEN: float = 10.0

var _active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_to_viewport()
	if not get_viewport().size_changed.is_connected(_sync_to_viewport):
		get_viewport().size_changed.connect(_sync_to_viewport)
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)


## 画在 CanvasLayer 上：显式贴合当前视口可见矩形（分辨率切换/四档宽高比测试也正确）。
func _sync_to_viewport() -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var visible_rect: Rect2 = get_viewport().get_visible_rect()
	if visible_rect.size.x <= 0.0 or visible_rect.size.y <= 0.0:
		return
	position = Vector2.ZERO
	size = visible_rect.size
	queue_redraw()


func set_active(value: bool) -> void:
	_active = value
	visible = value
	queue_redraw()


func is_active() -> bool:
	return _active


func _draw() -> void:
	if not _active:
		return
	var w: float = size.x
	var h: float = size.y
	if w <= 2.0 * MARGIN or h <= 2.0 * MARGIN:
		return
	var left: float = MARGIN
	var top: float = MARGIN
	var right: float = w - MARGIN
	var bottom: float = h - MARGIN
	# 最外圈：细线（暗）
	draw_rect(Rect2(left, top, right - left, bottom - top), DIM_COLOR, false, EDGE_WIDTH)
	# 四角准星括号（亮、稍粗）
	var corners: Array = [
		[Vector2(left, top), Vector2(1, 0), Vector2(0, 1)],
		[Vector2(right, top), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(left, bottom), Vector2(1, 0), Vector2(0, -1)],
		[Vector2(right, bottom), Vector2(-1, 0), Vector2(0, -1)],
	]
	for c: Array in corners:
		var origin: Vector2 = c[0] as Vector2
		draw_line(origin, origin + (c[1] as Vector2) * CORNER_LEN, LINE_COLOR, CORNER_WIDTH, true)
		draw_line(origin, origin + (c[2] as Vector2) * CORNER_LEN, LINE_COLOR, CORNER_WIDTH, true)
	# 四边中点短刻线（指向画面内）
	var mid_x: float = (left + right) * 0.5
	var mid_y: float = (top + bottom) * 0.5
	draw_line(Vector2(mid_x, top), Vector2(mid_x, top + TICK_LEN), LINE_COLOR, 1.6, true)
	draw_line(Vector2(mid_x, bottom), Vector2(mid_x, bottom - TICK_LEN), LINE_COLOR, 1.6, true)
	draw_line(Vector2(left, mid_y), Vector2(left + TICK_LEN, mid_y), LINE_COLOR, 1.6, true)
	draw_line(Vector2(right, mid_y), Vector2(right - TICK_LEN, mid_y), LINE_COLOR, 1.6, true)
