extends SceneTree
## 实拍：图鉴·敌人页，验证所有敌人技能使用统一默认图标 kit.icon.enemy_skill_default。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/codex_enemy_shot.gd -- --unit=fatui_towerguard --out=<abs.png>

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	var unit_id: String = "fatui_towerguard"
	var out_path: String = "D:/Genshin_chess/doc/enemy_skill_icon_shot.png"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--unit="):
			unit_id = arg.substr(7)
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
	var page = load("res://scenes/ui/codex.tscn").instantiate()
	root.add_child(page)
	await _frames(4)
	page._on_tab_pressed("enemies")
	await _frames(2)
	page._on_roster_unit_selected(unit_id)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err, " unit=", unit_id)
	quit(0 if err == OK else 1)
