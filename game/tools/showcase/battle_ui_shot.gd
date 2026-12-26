extends SceneTree
## 战斗内 UI 实拍截图（换皮批次验收用）：真窗口 + 真引擎渲染。
## 用法（非 headless）：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/battle_ui_shot.gd -- --out=<绝对路径.png> [--with-intent] [--open-panels]
## 输出：battle_3v3 我方回合（真实 _advance_until_player_turn 流程后的 HUD + 底部技能栏）root viewport 截图；
##   --with-intent：再走一次真实 _refresh_enemy_intent_icons()，让敌人意图图标出现在棋盘上（第二批图标验收用）。

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_path: String = "D:/Genshin_chess/doc/战斗内UI替换_3v3_我方回合_1920x1080.png"
	var with_intent: bool = false
	var open_panels: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg == "--with-intent":
			with_intent = true
		elif arg == "--open-panels":
			open_panels = true
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	root.add_child(scene)
	for _i: int in 6:
		await process_frame
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	for _i: int in 4:
		await process_frame
	if scene.story_view != null:
		scene.story_view.visible = false
	for _i: int in 4:
		await process_frame
	if with_intent:
		scene._refresh_enemy_intent_icons()
		for _i: int in 4:
			await process_frame
	if open_panels:
		# 真实入口：左下面板开关 + 右侧 INFO 开关（与玩家点击同一信号/处理函数）
		scene.hud._on_character_skill_toggle_pressed()
		if scene.hud.info_toggle != null:
			scene.hud.info_toggle.pressed.emit()
		for _i: int in 4:
			await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
