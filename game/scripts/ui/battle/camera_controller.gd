class_name BattleCameraController
extends Node
## 表现层：大地图相机（任务清单 M-51）。
##
## 职责边界：
##   只管「看哪里/看多大」；不改棋盘、不改单位、不参与规则判定。
##   输入只在**明确属于相机**的事件上消费（滚轮 / 中键 / 右键），左键留给战斗交互。
##
## 边界（用户约定）：
##   zoom ∈ [0.5, 2.0]；棋盘比视口小时居中。
##   **允许视角越出棋盘边界一定距离**（2026-12-13 用户报障：棋盘最边上的格子永远点不到）——
##   镜头中心可以在棋盘外多走「¼ 屏」，这样最外圈的格子能被推到屏幕中间来点。
##   缩放以**鼠标位置**为锚点（视觉上更自然），拖动用中键/右键。

const MIN_ZOOM: float = 0.5
const MAX_ZOOM: float = 2.0
const ZOOM_STEP: float = 1.12
const CELL_SIZE: int = 32
## 越界余量 = 半屏视野 × 这个比例（0.5 → 每边可以多走 ¼ 屏）。
## 没有它时，最边上的一列/一行只会贴在屏幕边缘（或被 HUD 压住），玩家点不到。
const OVERSCROLL_SCREENS: float = 0.5

var camera: Camera2D = null
var grid: GridState = null
## 视口尺寸（像素）。setup 时传一次；窗口缩放时调 set_view_size。
var view_size: Vector2 = Vector2(1280, 720)
var errors: Array[String] = []


func setup(p_camera: Camera2D, p_grid: GridState, p_view_size: Vector2 = Vector2.ZERO) -> bool:
	if p_camera == null:
		errors.append("camera 为 null")
		push_error("BattleCameraController: camera 为 null")
		return false
	if p_grid == null:
		errors.append("grid 为 null")
		push_error("BattleCameraController: grid 为 null")
		return false
	camera = p_camera
	grid = p_grid
	if p_view_size != Vector2.ZERO:
		view_size = p_view_size
	camera.make_current()
	set_zoom(camera.zoom.x if camera.zoom.x > 0.0 else 1.0)
	return errors.is_empty()


func set_view_size(size: Vector2) -> void:
	if size.x > 0.0 and size.y > 0.0:
		view_size = size
		_clamp_position()


## 棋盘像素尺寸。
func map_rect() -> Rect2:
	if grid == null:
		return Rect2()
	var size: Vector2i = grid.get_grid_size()
	return Rect2(Vector2.ZERO, Vector2(size.x * CELL_SIZE, size.y * CELL_SIZE))


## 演出跟随的平滑速度（越大越紧跟）
const FOLLOW_SPEED: float = 6.0

## 演出跟随提供者：Callable() -> Vector2i
var _follow: Callable = Callable()


func set_zoom(value: float) -> void:
	if camera == null:
		return
	var clamped: float = clampf(value, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(clamped, clamped)
	_clamp_position()


## 缩放。anchor_screen 是**屏幕**坐标锚点（传负数表示用视口中心）。
## 不从 camera.get_viewport() 取鼠标位置：headless/测试环境里那个 viewport 可能是 null。
func zoom_by(factor: float, anchor_screen: Vector2 = Vector2(-1, -1)) -> void:
	if camera == null:
		return
	var screen: Vector2 = anchor_screen if anchor_screen.x >= 0.0 else view_size * 0.5
	var before: Vector2 = _screen_to_world(screen)
	set_zoom(camera.zoom.x * factor)
	var after: Vector2 = _screen_to_world(screen)
	camera.global_position += before - after
	_clamp_position()


## 平移（世界坐标增量）。
func pan_by(delta: Vector2) -> void:
	if camera == null:
		return
	camera.global_position += delta
	_clamp_position()


## 跟随某个单位/点（演出用）：每帧把镜头平滑推向目标。
## provider 可返回 Vector2（世界坐标，连续平滑——演出走位时直接给视图位置，user 2026-12-31 bug 4）
## 或 Vector2i（格子坐标，兼容旧调用方）；镜头被夹在棋盘内，不会越界。
func follow_unit(provider: Callable) -> void:
	_follow = provider


## 停止跟随（回到「只受玩家/聚焦控制」的状态）。
func stop_follow() -> void:
	_follow = Callable()


func is_following() -> bool:
	return _follow.is_valid()


func _process(delta: float) -> void:
	if not _follow.is_valid() or camera == null:
		return
	var raw: Variant = _follow.call()
	var target: Vector2
	if raw is Vector2:
		# 连续世界坐标（演出走位视图实时位置）：目标逐帧连续移动，镜头不再跟着「格子中心」一跳一跳
		target = raw as Vector2
	elif raw is Vector2i:
		var cell: Vector2i = raw as Vector2i
		target = Vector2(cell.x * CELL_SIZE + CELL_SIZE * 0.5,
			cell.y * CELL_SIZE + CELL_SIZE * 0.5)
	else:
		return
	# 指数平滑（帧率无关）：每帧都朝连续目标推进，速度随时间常数 FOLLOW_SPEED 收敛
	var weight: float = 1.0 - exp(-FOLLOW_SPEED * maxf(0.0, delta))
	camera.global_position = camera.global_position.lerp(target, clampf(weight, 0.0, 1.0))
	_clamp_position()


## 把镜头对准某格（跟随当前单位用）。
func focus_on(cell: Vector2i) -> void:
	if camera == null:
		return
	camera.global_position = Vector2(cell.x * CELL_SIZE + CELL_SIZE * 0.5, cell.y * CELL_SIZE + CELL_SIZE * 0.5)
	_clamp_position()


## 中等速度平滑对准某格：玩家/敌人回合开始时使用，不瞬移。
func focus_on_smooth(cell: Vector2i, duration: float = 0.35) -> void:
	if camera == null:
		return
	var target: Vector2 = _clamped(Vector2(
		cell.x * CELL_SIZE + CELL_SIZE * 0.5, cell.y * CELL_SIZE + CELL_SIZE * 0.5))
	if duration <= 0.0 or camera.global_position.is_equal_approx(target):
		camera.global_position = target
		return
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = camera.create_tween()
	_focus_tween.tween_property(camera, "global_position", target, duration) 		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 把镜头对准一组格子的包围盒中心（开场同时框住阿廖莎和沃雅妮莎）。
func focus_on_cells(cells: Array[Vector2i]) -> void:
	if camera == null or cells.is_empty():
		return
	var min_cell: Vector2i = cells[0]
	var max_cell: Vector2i = cells[0]
	for cell: Vector2i in cells:
		min_cell.x = mini(min_cell.x, cell.x)
		min_cell.y = mini(min_cell.y, cell.y)
		max_cell.x = maxi(max_cell.x, cell.x)
		max_cell.y = maxi(max_cell.y, cell.y)
	var center_cell: Vector2 = (Vector2(min_cell) + Vector2(max_cell)) * 0.5
	camera.global_position = Vector2(
		(center_cell.x + 0.5) * CELL_SIZE, (center_cell.y + 0.5) * CELL_SIZE)
	_clamp_position()


## 当前视口能看到的世界矩形（供 HUD/测试判断可见性）。
func visible_world_rect() -> Rect2:
	if camera == null:
		return Rect2()
	var half: Vector2 = view_size * 0.5 / camera.zoom.x
	return Rect2(camera.global_position - half, half * 2.0)


## 处理属于相机的事件。返回 true 表示已消费。
## 只认：滚轮（缩放）、中键/右键拖动（平移）。左键一律不碰。
## 滚轮归属判定：返回 true 表示「这个位置归 UI 面板，别缩放地图」。
## 由表现层（BattleScene）注入，相机自己不认识 HUD。
func set_scroll_guard(guard: Callable) -> void:
	_scroll_guard = guard


func _wheel_belongs_to_ui(screen_pos: Vector2) -> bool:
	if _scroll_guard.is_valid() and bool(_scroll_guard.call(screen_pos)):
		return true
	var viewport: Viewport = get_viewport()
	var hovered: Control = viewport.gui_get_hovered_control() if viewport != null else null
	var node: Node = hovered
	while node != null:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false


func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if _wheel_belongs_to_ui(mb.position):
				return false
			zoom_by(ZOOM_STEP, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _wheel_belongs_to_ui(mb.position):
				return false
			zoom_by(1.0 / ZOOM_STEP, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			return true
	if event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		pan_by(-mm.relative / camera.zoom.x)
		return true
	return false


var _dragging: bool = false
## 滚轮归属判定（表现层注入）：{Vector2 -> bool}
var _scroll_guard: Callable = Callable()
var _focus_tween: Tween = null


func _unhandled_input(event: InputEvent) -> void:
	if handle_input(event):
		get_viewport().set_input_as_handled()


## 把镜头中心限制在棋盘内（棋盘比视口大时），否则居中。
func _clamp_position() -> void:
	if camera == null or grid == null:
		return
	camera.global_position = _clamped(camera.global_position)


## 越界余量（世界单位）：镜头中心可以越过棋盘边多少。
## 只影响相机，不影响棋盘/规则；棋盘比视口小时不生效（那种图本来就居中）。
func overscroll_margin_world() -> Vector2:
	if camera == null:
		return Vector2.ZERO
	return view_size * 0.5 / camera.zoom.x * OVERSCROLL_SCREENS


func _clamped(pos: Vector2) -> Vector2:
	if grid == null:
		return pos
	var map: Rect2 = map_rect()
	var half: Vector2 = view_size * 0.5 / camera.zoom.x
	if map.size.x <= half.x * 2.0:
		pos.x = map.get_center().x
	else:
		# 2026-12-13：下限/上限各外扩一个越界余量，最外圈格子才能被推到屏幕中间
		var margin_x: float = half.x * OVERSCROLL_SCREENS
		pos.x = clampf(pos.x, map.position.x + half.x - margin_x, map.end.x - half.x + margin_x)
	if map.size.y <= half.y * 2.0:
		pos.y = map.get_center().y
	else:
		var margin_y: float = half.y * OVERSCROLL_SCREENS
		pos.y = clampf(pos.y, map.position.y + half.y - margin_y, map.end.y - half.y + margin_y)
	return pos


func _screen_to_world(screen: Vector2) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	return camera.get_canvas_transform().affine_inverse() * screen
