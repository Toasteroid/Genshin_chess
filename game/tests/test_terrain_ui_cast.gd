extends SceneTree
## 真实点击路径：面板点地形战术 → 点第二格 → 行动提交/特效/CD。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 地形战术 UI 实际施放 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.set_process(false)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(3)
	var actor: UnitState = scene.session.current_unit()
	_check("当前是阿廖莎", actor != null and actor.unit_id == 1)
	if actor != null:
		scene.hud.refresh_skill_bar(actor)
		var button: Button = scene.hud.character_skill_panel.button_of(&"alyosha_terrain")
		_check("地形技能按钮存在", button != null)
		if button != null:
			button.pressed.emit()
			await _frames(2)
			_check("进入方向选择", scene.selection.mode == SelectionState.Mode.SKILL_DIRECTION)
			var cell: Vector2i = scene.grid.get_cell_of(actor.unit_id) + Vector2i(2, 0)
			scene.intents.on_click(cell)
			await _frames(12)
			_check("点第二格后退出选择", scene.selection.mode != SelectionState.Mode.SKILL_DIRECTION)
			_check("地形战术进入 CD（%d）" % actor.get_skill_cd(&"alyosha_terrain"),
				actor.get_skill_cd(&"alyosha_terrain") > 0)
			_check("地形特效节点已创建", scene.effect_layer.get_child_count() > 0)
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
