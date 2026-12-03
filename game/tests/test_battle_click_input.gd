extends SceneTree
## 地图点击路由 / 对话隐藏技能栏 / 右上角头像。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 点击路由 / HUD 修复 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	scene._advance_until_player_turn()
	await _frames(4)
	var view: StoryView = scene.story_view
	_check("开场对话进行中", view != null and view.is_busy())
	_check("对话时技能栏隐藏", scene.hud.skill_panel != null and not scene.hud.skill_panel.visible)
	_check("左上角头像位置", scene.hero_portrait != null and scene.hero_portrait.position.x == 12.0)
	_check("当前主控头像已加载", scene.hero_portrait != null and scene.hero_portrait.has_portrait())
	var hint: Control = scene.get_node_or_null("BattleHUD/SkillBar/Hint") as Control
	_check("技能栏左上角小字已隐藏", hint != null and not hint.visible)

	# 推完开场对话，直到目标出现
	var guard: int = 0
	while guard < 60 and view.is_busy():
		view.advance()
		await _frames(2)
		guard += 1
	_check("对话结束后技能栏恢复", scene.hud.skill_panel.visible)
	_check("对话文字下移（top=%s）" % str(view._text.offset_top), view._text.offset_top >= 60.0)

	# 真实鼠标事件点自己：走 scene._unhandled_input → intents.on_input
	var cell: Vector2i = scene.grid.get_cell_of(1)
	var screen: Vector2 = BoardInteraction.world_to_screen(
		BoardInteraction.cell_center(cell), scene.camera.get_canvas_transform())
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = screen
	scene._unhandled_input(event)
	await _frames(3)
	_check("点击地图选中自己（selected=%d）" % scene.selection.selected_unit_id,
		scene.selection.selected_unit_id == 1)

	# 再点「沃雅妮莎身边」的空格：这一步是用户卡死的真实路径
	var target: Vector2i = Vector2i(50, 45)
	var target_screen: Vector2 = BoardInteraction.world_to_screen(
		BoardInteraction.cell_center(target), scene.camera.get_canvas_transform())
	var move_event: InputEventMouseButton = InputEventMouseButton.new()
	move_event.button_index = MOUSE_BUTTON_LEFT
	move_event.pressed = true
	move_event.position = target_screen
	scene._unhandled_input(move_event)
	await _frames(30)
	_check("点击空格后真的移动（%s）" % str(scene.grid.get_cell_of(1)),
		scene.grid.get_cell_of(1) == target)
	_check("到达后剧本继续（目标=%s）" % view.objective_text(),
		view.objective_text().contains("按 F"))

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
