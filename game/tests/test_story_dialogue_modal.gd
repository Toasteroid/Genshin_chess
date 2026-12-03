extends SceneTree
## 对话期间：左键全屏推进；右键拖动/滚轮仍归相机。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 对话模态输入 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	_check("开场对话在播", scene.story_view.is_busy())
	var first_text: String = scene.story_view.current_text()
	var selected_before: int = scene.selection.selected_unit_id
	# 地图中央左键：应只推进对话，不选中地图单位
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	left.position = Vector2(960, 540)
	get_root().push_input(left)
	await _frames(4)
	_check("左键推进了对话", scene.story_view.current_text() != first_text or not scene.story_view.is_busy())
	_check("左键没有穿透到地图", scene.selection.selected_unit_id == selected_before)

	# 滚轮：对话期间仍缩放
	var zoom_before: float = scene.camera.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(960, 540)
	get_root().push_input(wheel)
	await _frames(2)
	_check("滚轮在对话期间仍缩放（%.2f -> %.2f）" % [zoom_before, scene.camera.zoom.x],
		not is_equal_approx(scene.camera.zoom.x, zoom_before))

	# 右键拖动：对话期间仍平移
	var pos_before: Vector2 = scene.camera.global_position
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = Vector2(960, 540)
	get_root().push_input(right)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(1020, 540)
	# 相机当前在左边界；向右拖会撞钳制，改用向左拖（镜头右移）
	motion.relative = Vector2(-60, 0)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_root().push_input(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.pressed = false
	release.position = Vector2(1020, 540)
	get_root().push_input(release)
	await _frames(2)
	_check("右键拖动在对话期间仍平移（%s -> %s）" % [str(pos_before), str(scene.camera.global_position)],
		not scene.camera.global_position.is_equal_approx(pos_before))

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
