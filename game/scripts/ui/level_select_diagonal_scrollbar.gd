class_name LevelSelectDiagonalScrollbar
extends Control
## 选关页侧面的斜向滚动条：轨道与内容斜轨同斜率（上右 → 下左）。
## 可拖动/点击跳转正常滚动范围；滚轮在滚动条上也能滚动内容。
## 拖动时用一个固定长度的小斜条作 handle，内容超滚时 handle 沿同方向越出轨道一段。

const COLUMN_WIDTH: float = 112.0
const TRACK_VERTICAL: float = 430.0
const HANDLE_LENGTH: float = 72.0
const HANDLE_WIDTH: float = 10.0
const OVERSHOOT_TRAVEL: float = 42.0
const WHEEL_STEP: float = 46.0
const TRACK_COLOR: Color = Color(0.06, 0.17, 0.27, 0.30)
const TRACK_RAIL_FILL: Color = Color(1.0, 1.0, 1.0, 0.22)
const TRACK_RAIL_EDGE: Color = Color(0.06, 0.17, 0.27, 0.20)
const TRACK_HALF_WIDTH: float = 8.0
const TRACK_OVERSCROLL_COLOR: Color = Color(0.12, 0.44, 0.61, 0.48)
const HANDLE_COLOR: Color = Color("1f6f9b")
const HANDLE_HOVER_COLOR: Color = Color("2a7fab")
const HANDLE_EDGE: Color = Color(0.96, 0.99, 1.0, 0.95)
const END_MARK_COLOR: Color = Color(0.06, 0.17, 0.27, 0.42)

var scroller: LevelSelectScroller = null
var slope: float = 0.0
var _dragging: bool = false
var _hovering: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(COLUMN_WIDTH, 0.0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_process_input(true)


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_hovering = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hovering = false
		if not _dragging:
			queue_redraw())
	resized.connect(queue_redraw)


func bind_scroller(p_scroller: LevelSelectScroller) -> void:
	scroller = p_scroller
	slope = scroller.slope if scroller != null else 0.0
	if scroller != null:
		scroller.scroll_changed.connect(func(_offset: float) -> void: queue_redraw())
	queue_redraw()


## 轨道两端点（局部坐标）：上右 → 下左；内容滚轮/拖动都能从这里被测试读取。
func track_points() -> PackedVector2Array:
	var vertical: float = minf(TRACK_VERTICAL, maxf(120.0, size.y - 40.0))
	var dx: float = slope * vertical
	var start_x: float = (size.x + dx) * 0.5
	var top_y: float = maxf(20.0, (size.y - vertical) * 0.5)
	return PackedVector2Array([Vector2(start_x, top_y), Vector2(start_x - dx, top_y + vertical)])


## 当前 handle 的四个角（局部坐标），用于绘制和测试斜向 handle 是否随进度移动。
func handle_points() -> PackedVector2Array:
	var points: PackedVector2Array = track_points()
	var start: Vector2 = points[0]
	var end: Vector2 = points[1]
	var track: Vector2 = end - start
	var track_length: float = maxf(1.0, track.length())
	var direction: Vector2 = track / track_length
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x)
	var handle_length: float = minf(HANDLE_LENGTH, track_length)
	var progress: float = _progress()
	var travel: float = maxf(0.0, track_length - handle_length)
	var extra: Vector2 = direction * (OVERSHOOT_TRAVEL * _overscroll_fraction())
	var head: Vector2 = start + direction * (progress * travel) + extra
	var tail: Vector2 = head + direction * handle_length
	var half_width: Vector2 = perpendicular * (HANDLE_WIDTH * 0.5)
	return PackedVector2Array([
		head - half_width,
		tail - half_width,
		tail + half_width,
		head + half_width,
	])


func _progress() -> float:
	if scroller == null:
		return 0.0
	var maximum: float = scroller.normal_max()
	if maximum <= 0.001:
		return 0.0
	return clampf(scroller.scroll_offset / maximum, 0.0, 1.0)


func _overscroll_fraction() -> float:
	if scroller == null:
		return 0.0
	var extent: float = scroller.overscroll_extent()
	if extent <= 0.0 or scroller.overscroll_limit <= 0.0:
		return 0.0
	return clampf(extent / scroller.overscroll_limit, 0.0, 1.0)


func _draw() -> void:
	var points: PackedVector2Array = track_points()
	var start: Vector2 = points[0]
	var end: Vector2 = points[1]
	var direction: Vector2 = (end - start).normalized()
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x)
	# 细长的斜向玻璃轨道，让滚动条在浅玻璃书页上也能一眼读出是“斜着的滚动条”。
	var rail: PackedVector2Array = PackedVector2Array([
		start - perpendicular * TRACK_HALF_WIDTH,
		end - perpendicular * TRACK_HALF_WIDTH,
		end + perpendicular * TRACK_HALF_WIDTH,
		start + perpendicular * TRACK_HALF_WIDTH,
	])
	var rail_outline: PackedVector2Array = PackedVector2Array(rail)
	rail_outline.append(rail[0])
	draw_colored_polygon(rail, TRACK_RAIL_FILL)
	draw_polyline(rail_outline, TRACK_RAIL_EDGE, 1.0, true)
	draw_line(start, end, TRACK_COLOR, 1.2, true)
	var overscroll: float = _overscroll_fraction()
	if overscroll > 0.001:
		draw_line(end, end + direction * (OVERSHOOT_TRAVEL * overscroll), TRACK_OVERSCROLL_COLOR, 2.0, true)
	_draw_end_mark(start, direction)
	_draw_end_mark(end, direction)
	var handle: PackedVector2Array = handle_points()
	var closed: PackedVector2Array = PackedVector2Array(handle)
	closed.append(handle[0])
	var fill: Color = HANDLE_HOVER_COLOR if (_hovering or _dragging) else HANDLE_COLOR
	draw_colored_polygon(handle, fill)
	draw_polyline(closed, HANDLE_EDGE, 1.2, true)


func _draw_end_mark(center: Vector2, direction: Vector2) -> void:
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x)
	draw_line(center - perpendicular * 5.0, center + perpendicular * 5.0, END_MARK_COLOR, 1.2, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_dragging = true
				_jump_to_pointer(button.position)
			else:
				_dragging = false
			queue_redraw()
			accept_event()
		elif button.pressed and (button.button_index == MOUSE_BUTTON_WHEEL_DOWN or button.button_index == MOUSE_BUTTON_WHEEL_UP):
			_wheel_scroll(button)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_jump_to_pointer(motion.position)
		accept_event()


func _input(event: InputEvent) -> void:
	# 鼠标停在滚动条列上时也能用滚轮；scroller 与滚动条的矩形互不重叠，不会双触发。
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if not button.pressed:
			return
		if button.button_index != MOUSE_BUTTON_WHEEL_DOWN and button.button_index != MOUSE_BUTTON_WHEEL_UP:
			return
		if get_global_rect().has_point(button.position):
			_wheel_scroll(button)
			get_viewport().set_input_as_handled()


func _wheel_scroll(button: InputEventMouseButton) -> void:
	if scroller == null:
		return
	var factor: float = button.factor if button.factor > 0.0 else 1.0
	var amount: float = WHEEL_STEP * factor
	scroller.scroll_by(amount if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -amount)


func _jump_to_pointer(local_position: Vector2) -> void:
	if scroller == null:
		return
	var points: PackedVector2Array = track_points()
	var start: Vector2 = points[0]
	var end: Vector2 = points[1]
	var track: Vector2 = end - start
	var track_length: float = maxf(1.0, track.length())
	var direction: Vector2 = track / track_length
	var along: float = (local_position - start).dot(direction)
	var handle_length: float = minf(HANDLE_LENGTH, track_length)
	var travel: float = maxf(1.0, track_length - handle_length)
	var progress: float = clampf((along - handle_length * 0.5) / travel, 0.0, 1.0)
	scroller.set_progress(progress)
	queue_redraw()
