extends SceneTree
## 滚轮归属（用户 2026-12-06 报障）：鼠标在右侧 INFO 侧栏里滚轮时，
## 只应该滚侧栏，不能同时缩放地图。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 滚轮不穿透到地图缩放 ===")
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	var hud = scene.hud
	var camera_ctl = scene.camera_controller
	_check("场景有 HUD 与相机控制器", hud != null and camera_ctl != null)
	if hud == null or camera_ctl == null:
		scene.queue_free()
		_quit()
		return

	# 打开右侧 INFO
	hud.info_toggle.pressed.emit()
	await _frames(2)
	_check("信息栏已展开", hud.info_panel_host != null and hud.info_panel_host.visible)

	# 2026-12-06：面板只占「内容的实际矩形」，不再铺满整条右侧竖带（见 test_ui_panel_click_through）
	var panel_rect: Rect2 = hud.info_panel.content_global_rect() \
		if hud.info_panel != null and hud.info_panel.has_method("content_global_rect") \
		else hud.info_panel_host.get_global_rect()
	var in_panel: Vector2 = panel_rect.get_center()
	var on_board: Vector2 = Vector2(320.0, 320.0)
	_check("面板中心被判定为可滚面板（%s）" % str(in_panel), hud.is_point_over_scroll_panel(in_panel))
	_check("地图区域的点不算面板（%s）" % str(on_board), not hud.is_point_over_scroll_panel(on_board))

	# 缩放到中位：初始是 MAX_ZOOM，往上滚不会再变大
	camera_ctl.set_zoom(1.0)
	await _frames(1)
	var zoom_before: float = camera_ctl.camera.zoom.x
	var handled_in_panel: bool = camera_ctl.handle_input(_wheel(in_panel, MOUSE_BUTTON_WHEEL_UP))
	await _frames(1)
	_check("面板里滚轮不被相机接管（handled=%s）" % str(handled_in_panel), not handled_in_panel)
	_check("面板里滚轮不改变缩放（%.3f -> %.3f）" % [zoom_before, camera_ctl.camera.zoom.x],
		absf(camera_ctl.camera.zoom.x - zoom_before) < 0.0001)

	var handled_on_board: bool = camera_ctl.handle_input(_wheel(on_board, MOUSE_BUTTON_WHEEL_UP))
	await _frames(1)
	_check("地图上滚轮仍然缩放（handled=%s）" % str(handled_on_board), handled_on_board)
	_check("地图上滚轮改变了缩放（%.3f -> %.3f）" % [zoom_before, camera_ctl.camera.zoom.x],
		camera_ctl.camera.zoom.x > zoom_before)

	scene.queue_free()
	await _frames(1)
	_quit()


func _wheel(pos: Vector2, button: int) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = pos
	event.button_index = button
	event.pressed = true
	return event


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
