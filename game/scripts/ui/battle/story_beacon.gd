class_name StoryBeacon
extends Control
## 剧情导航箭头：目标在画面外时，在屏幕边缘画一个绿色发光小箭头。
## 只做表现；目标格由剧本动作 beacon 提供，不读战斗状态。

var camera: Camera2D = null
var target_world: Vector2 = Vector2.INF
var active: bool = false


func setup(p_camera: Camera2D) -> void:
	camera = p_camera
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_target(world: Vector2) -> void:
	target_world = world
	active = world != Vector2.INF
	queue_redraw()


func clear() -> void:
	active = false
	target_world = Vector2.INF
	queue_redraw()


func _process(_delta: float) -> void:
	visible = active and camera != null
	if visible:
		queue_redraw()


func _draw() -> void:
	if not active or camera == null:
		return
	var view: Vector2 = get_viewport_rect().size
	var screen: Vector2 = camera.get_canvas_transform() * target_world
	var margin: float = 70.0
	var inner: Rect2 = Rect2(Vector2(margin, margin), view - Vector2(margin * 2.0, margin * 2.0))
	if inner.has_point(screen):
		return
	var center: Vector2 = view * 0.5
	var dir: Vector2 = (screen - center)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	# 从中心向四边射线，取最先碰到的边
	var half: Vector2 = view * 0.5 - Vector2(margin, margin)
	var tx: float = INF if absf(dir.x) < 0.001 else half.x / absf(dir.x)
	var ty: float = INF if absf(dir.y) < 0.001 else half.y / absf(dir.y)
	var t: float = minf(tx, ty)
	var point: Vector2 = center + dir * t
	# 绿色发光三角箭头，尖端指向目标
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var tip: Vector2 = point + dir * 16.0
	var back: Vector2 = point - dir * 10.0
	var left: Vector2 = back + side * 13.0
	var right: Vector2 = back - side * 13.0
	var glow: Color = Color(0.25, 1.0, 0.38, 0.20)
	var green: Color = Color(0.35, 1.0, 0.45, 0.98)
	for width: float in [8.0, 5.0]:
		draw_polyline(PackedVector2Array([left, tip, right, left]),
			Color(glow.r, glow.g, glow.b, 0.16), width, true)
	draw_colored_polygon(PackedVector2Array([tip, left, right]), green)
	draw_polyline(PackedVector2Array([tip, left, right, tip]), Color(0.05, 0.30, 0.12, 0.9), 2.0, true)
