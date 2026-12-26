extends SceneTree
## 第 16/21 批实拍：结算页（通关/未通关）、存档槽位选择（空/有数据）、暂停菜单。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/overlay_ui_shot.gd -- \
##   --mode=result|result_fail|picker|picker_filled|pause --level=fairy_village_01 --out=<abs.png>

## 实拍用假存档源（仅 list_slots；不读写任何真实存档目录）。
class FilledStore:
	func list_slots() -> Array:
		return [
			{"slot": 1, "name": "决战前夜", "updated_at": "2026-12-27 10:20", "chapter": "妖精村的黄昏"},
			{"slot": 3, "name": "", "updated_at": "2026-12-26 22:05", "chapter": "贝特佳勒湖战役"},
			{"slot": 7, "name": "长名字测试：第一次军事演习之前夜", "updated_at": "2026-12-25 18:40", "chapter": "第一次军事演习：上"},
		]

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	var mode: String = "result"
	var level_id: String = "fairy_village_01"
	var out_path: String = "D:/Genshin_chess/doc/overlay_ui_shot.png"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--level="):
			level_id = arg.substr(8)
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = level_id
	root.add_child(scene)
	await _frames(12)
	if scene.story_view != null:
		scene.story_view.visible = false
	if mode == "result" or mode == "result_fail":
		var level: Dictionary = ConfigLoader.read_json("res://data/maps/%s.json" % level_id)
		var objectives: Dictionary = MissionObjectives.from_level(level)
		if objectives.is_empty():
			objectives = MissionObjectives.from_level({
				"clear": {"type": "rescue", "required": 3, "tiers": [
					{"rescued": 3, "label": "通关"}, {"rescued": 6, "label": "优秀"},
					{"rescued": 9, "label": "完美"}]},
			})
		scene.result_layer.build_ui()
		scene.result_layer.show_result(7 if mode == "result" else 1, objectives)
		await _frames(4)
	elif mode == "picker":
		scene.open_pause_menu()
		await _frames(2)
		scene.open_save_picker()
		await _frames(4)
	elif mode == "picker_filled":
		scene.open_pause_menu()
		await _frames(2)
		scene.open_save_picker()
		await _frames(2)
		var picker: SaveSlotPicker = scene.get_node_or_null("PauseLayer/SaveSlotPicker") as SaveSlotPicker
		if picker == null:
			print("NO_SAVE_PICKER")
			quit(1)
			return
		picker.open(FilledStore.new(), "妖精村的黄昏 · 第一章")
		await _frames(4)
	else:
		scene.open_pause_menu()
		await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
