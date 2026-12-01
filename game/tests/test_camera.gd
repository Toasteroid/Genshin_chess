extends SceneTree
## M-51 守卫：相机缩放/拖动/边界/跟随（headless 可跑）。
const CELL: int = 32

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 相机守卫（M-51）===")
	_test_big_map()
	_test_small_map()
	_test_input()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make_controller(grid_size: Vector2i, view: Vector2) -> BattleCameraController:
	var grid: GridState = GridState.new()
	grid.set_grid_size(grid_size)
	var camera: Camera2D = Camera2D.new()
	get_root().add_child(camera)
	camera.global_position = Vector2(grid_size.x * CELL * 0.5, grid_size.y * CELL * 0.5)
	var ctl: BattleCameraController = BattleCameraController.new()
	get_root().add_child(ctl)
	ctl.setup(camera, grid, view)
	return ctl


func _test_big_map() -> void:
	var ctl: BattleCameraController = _make_controller(Vector2i(220, 180), Vector2(1280, 720))
	var cam: Camera2D = ctl.camera
	ctl.set_zoom(5.0)
	_check("缩放上限 2.0（实际 %.2f）" % cam.zoom.x, is_equal_approx(cam.zoom.x, 2.0))
	ctl.set_zoom(0.1)
	_check("缩放下限 0.5（实际 %.2f）" % cam.zoom.x, is_equal_approx(cam.zoom.x, 0.5))
	ctl.set_zoom(1.0)
	# 边界：对准左上角，镜头中心不能越过半个视口
	ctl.focus_on(Vector2i(0, 0))
	_check("对准左上角时不越界（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 640.0) and is_equal_approx(cam.global_position.y, 360.0))
	ctl.pan_by(Vector2(-100000, -100000))
	_check("向左上狂拖仍被钳制（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 640.0) and is_equal_approx(cam.global_position.y, 360.0))
	ctl.pan_by(Vector2(100000, 100000))
	_check("向右下狂拖仍被钳制（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 220 * 32 - 640) and is_equal_approx(cam.global_position.y, 180 * 32 - 360))
	# 跟随某格：镜头中心 = 格中心（在边界内时）
	ctl.focus_on(Vector2i(110, 90))
	_check("跟随格 (110,90) 后中心正确（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 110 * 32 + 16) and is_equal_approx(cam.global_position.y, 90 * 32 + 16))
	# 开场取景：两个格子的包围盒中心（阿廖莎 45,45 / 沃雅妮莎 51,45）
	ctl.focus_on_cells([Vector2i(45, 45), Vector2i(51, 45)])
	_check("开场双人取景中心（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 48 * 32 + 16) and is_equal_approx(cam.global_position.y, 45 * 32 + 16))
	var visible: Rect2 = ctl.visible_world_rect()
	_check("可见矩形包含镜头中心", visible.has_point(cam.global_position))
	_check("可见矩形宽度 = 视口/缩放（%.0f）" % visible.size.x, is_equal_approx(visible.size.x, 1280.0))
	# 2 倍缩放后可见范围减半
	ctl.set_zoom(2.0)
	_check("2 倍缩放后可见宽 640（%.0f）" % ctl.visible_world_rect().size.x, is_equal_approx(ctl.visible_world_rect().size.x, 640.0))
	ctl.camera.queue_free()
	ctl.queue_free()


func _test_small_map() -> void:
	# 16×10 = 512×320，比视口小 → 必须居中
	var ctl: BattleCameraController = _make_controller(Vector2i(16, 10), Vector2(1280, 720))
	var cam: Camera2D = ctl.camera
	ctl.set_zoom(1.0)
	ctl.focus_on(Vector2i(0, 0))
	_check("小地图：对准角落也居中（%.0f,%.0f）" % [cam.global_position.x, cam.global_position.y],
		is_equal_approx(cam.global_position.x, 256.0) and is_equal_approx(cam.global_position.y, 160.0))
	ctl.pan_by(Vector2(500, 500))
	_check("小地图：拖动无效（仍居中）",
		is_equal_approx(cam.global_position.x, 256.0) and is_equal_approx(cam.global_position.y, 160.0))
	cam.queue_free()
	ctl.queue_free()


func _test_input() -> void:
	var ctl: BattleCameraController = _make_controller(Vector2i(220, 180), Vector2(1280, 720))
	var cam: Camera2D = ctl.camera
	ctl.set_zoom(1.0)
	ctl.focus_on(Vector2i(110, 90))
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var zoom_before: float = cam.zoom.x
	var consumed: bool = ctl.handle_input(wheel)
	_check("滚轮上被相机消费", consumed)
	_check("滚轮上放大（%.2f -> %.2f）" % [zoom_before, cam.zoom.x], cam.zoom.x > zoom_before)
	var wheel_down: InputEventMouseButton = InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	var zoom_mid: float = cam.zoom.x
	ctl.handle_input(wheel_down)
	_check("滚轮下缩小", cam.zoom.x < zoom_mid)
	# 左键必须不被相机吃掉（否则点格子会失灵）
	var left: InputEventMouseButton = InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	_check("左键不被相机消费", not ctl.handle_input(left))
	# 右键拖动
	var right_press: InputEventMouseButton = InputEventMouseButton.new()
	right_press.button_index = MOUSE_BUTTON_RIGHT
	right_press.pressed = true
	_check("右键按下被相机消费", ctl.handle_input(right_press))
	var before: Vector2 = cam.global_position
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(100, 0)
	_check("拖动被消费", ctl.handle_input(motion))
	_check("拖动后镜头右移（位移 %.1f）" % (cam.global_position.x - before.x), cam.global_position.x < before.x)
	var right_release: InputEventMouseButton = InputEventMouseButton.new()
	right_release.button_index = MOUSE_BUTTON_RIGHT
	right_release.pressed = false
	ctl.handle_input(right_release)
	var after_release: Vector2 = cam.global_position
	ctl.handle_input(motion)
	_check("松开右键后不再拖动", cam.global_position.is_equal_approx(after_release))
	cam.queue_free()
	ctl.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
