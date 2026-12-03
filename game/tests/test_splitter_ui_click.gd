extends SceneTree
## 真实点击：维萨戈面板点分裂人 → 点敌人 → 动作层计算第二段命中。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 分裂人 UI 实际点击 ===")
	var scene = load("res://scenes/tests/battle_visage_ui.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(5)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	var actor: UnitState = scene.session.current_unit()
	var enemy: UnitState = scene.scenario.unit_by_id(2)
	_check("当前是维萨戈", actor != null and actor.unit_id == 1)
	if actor != null and enemy != null:
		scene.hud.refresh_skill_bar(actor)
		await _frames(2)
		var panel: CharacterSkillPanel = scene.hud.character_skill_panel
		var button: Button = panel.button_of(&"visage_splitter") if panel != null else null
		_check("角色面板有分裂人按钮", button != null)
		if button != null:
			var hp_before: int = enemy.get_hp()
			button.pressed.emit()
			await _frames(3)
			_check("进入技能目标选择", scene.selection.mode == SelectionState.Mode.SKILL_TARGET)
			scene.intents.on_click(scene.grid.get_cell_of(enemy.unit_id))
			await _frames(14)
			_check("技能进入 CD 4（%d）" % actor.get_skill_cd(&"visage_splitter"),
				actor.get_skill_cd(&"visage_splitter") == 4)
			_check("敌人受到伤害（%d → %d）" % [hp_before, enemy.get_hp() if not enemy.is_gone() else 0],
				enemy.is_gone() or enemy.get_hp() < hp_before)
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
