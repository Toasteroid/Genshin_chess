extends SceneTree
## 第 13/20 批实拍：任务面板（晨雪玻璃宽幅装饰底板 + 切角完成按钮）、开场标题卡（月夜绯红装饰底板）
## 与台词框长文本压力检查。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/story_ui_shot.gd -- \
##   --mode=objective|title --level=fairy_village_01 --out=<abs.png> [--objective=<text>] [--speaker=<name>] [--line=<text>]

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	var mode: String = "objective"
	var level: String = "fairy_village_01"
	var out_path: String = "D:/Genshin_chess/doc/story_ui_shot.png"
	var objective_text: String = "寻找一个合适位置的掩体"
	var speaker_text: String = "阿廖莎"
	var line_text: String = "……先把脚站稳，再谈别的。"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--level="):
			level = arg.substr(8)
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--objective="):
			objective_text = arg.substr(12)
		elif arg.begins_with("--speaker="):
			speaker_text = arg.substr(10)
		elif arg.begins_with("--line="):
			line_text = arg.substr(7)
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = level
	root.add_child(scene)
	await _frames(12)
	var view: StoryView = scene.story_view
	if view == null:
		print("NO_STORY_VIEW")
		quit(1)
		return
	if mode == "title":
		view.show_title_card("第一次军事演习：上")
		await _frames(4)
	else:
		view.show_line(speaker_text, line_text)
		view.show_objective(objective_text, true)
		await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
