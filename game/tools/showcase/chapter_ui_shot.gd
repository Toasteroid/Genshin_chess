extends SceneTree
## 真实章节战斗 UI 实拍（非 headless）：按章节进入真实战斗（跳过开场剧情 → 战斗开始 → 我方回合），
## 点开真实入口面板并可选中敌方目标（显示选中目标卡 + 开火预判卡），截图用于 UI 排查/验收。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/chapter_ui_shot.gd -- \
##   --level=fairy_village_trainground --skips=2 --out=<abs.png> [--open-panels] [--select-enemy]

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	var level: String = "fairy_village_01"
	var skips: int = 3
	var out_path: String = "D:/Genshin_chess/doc/chapter_ui_shot.png"
	var open_panels: bool = false
	var select_enemy: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			level = arg.substr(8)
		elif arg.begins_with("--skips="):
			skips = int(arg.substr(8))
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg == "--open-panels":
			open_panels = true
		elif arg == "--select-enemy":
			select_enemy = true
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = level
	root.add_child(scene)
	await _frames(10)
	for i: int in skips:
		if scene.story_runner != null:
			scene.story_runner.skip_chapter()
			await _frames(2)
	if scene.has_method("_story_battle_start"):
		scene._story_battle_start()
		await _frames(8)
	if scene.has_method("_advance_until_player_turn") and scene.session != null and not scene.session.is_over():
		await scene._advance_until_player_turn()
		await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	await _frames(3)
	if open_panels and scene.hud != null:
		scene.hud._on_character_skill_toggle_pressed()
		if scene.hud.info_toggle != null:
			scene.hud.info_toggle.pressed.emit()
		if scene.hud.cover_button != null:
			scene.hud.cover_button.pressed.emit()
		await _frames(4)
	if select_enemy and scene.session != null and scene.scenario != null and scene.selection != null:
		var actor: UnitState = scene.session.current_unit()
		var foe: UnitState = null
		for u: UnitState in scene.scenario.units:
			if u.side == UnitState.Side.ENEMY and not u.is_gone() and not u.is_scripted_idle():
				foe = u
				break
		if actor != null and foe != null:
			scene.selection.selected_unit_id = actor.unit_id
			scene.selection.mode = SelectionState.Mode.ATTACK_TARGET
			scene.selection.target_unit_id = foe.unit_id
			scene.hud.refresh_info_panel()
			await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
