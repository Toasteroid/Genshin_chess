extends SceneTree
## 局内玻璃部件实拍（真实战斗场景，非 headless）：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/battle_glass_shot.gd -- --out=<abs.png> [--level=fairy_village_trainground]
## 默认进入 vol3 特训第 2 章（安妮西娅训练）：自动推进对话直到技能条/任务面板同时可见，再截图。
func _initialize() -> void:
	_run.call_deferred()
func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
func _run() -> void:
	var level: String = "fairy_village_trainground"
	var out_path: String = "D:/Genshin_chess/doc/局内玻璃_特训_技能条与任务面板_1920x1080.png"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			level = arg.substr(8)
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = level
	root.add_child(scene)
	await _frames(10)
	if scene.story_runner != null and scene.story_runner.is_running():
		scene.story_runner.skip_chapter()
	await _frames(10)
	for i: int in 400:
		if scene.story_runner != null and scene.story_runner.is_running():
			if scene.story_view != null and scene.story_view.is_busy():
				scene.story_view.advance()
			scene.story_runner.tick(0.05)
		if i > 60 and scene.hud != null and scene.hud.skill_panel != null and scene.hud.skill_panel.visible \
				and scene.story_runner != null and scene.story_runner.current_chapter() == "vol3_2_anisya":
			break
		await process_frame
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
