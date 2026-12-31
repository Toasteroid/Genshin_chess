extends SceneTree
## 真实战斗场景墙/门/栅栏 HD 实拍（非 headless）：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/wall_hd_shot.gd -- ##     --level=fairy_village_01 --x=103 --y=44 --zoom=4 --out=<abs.png>
## 说明：进入真实关卡（跳过开场剧情 → 开战 → 我方回合），隐藏 HUD/剧情/小人/棋盘叠加层，
## 相机对准指定格并放大，截真实 root viewport（墙层 A/B/C + 门 + 栅栏 + 家具 + 地表全部真实资产）。

func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	var level: String = "fairy_village_01"
	var out_path: String = "D:/Genshin_chess/doc/墙族POC/wall_layers/final_materials/screenshots/wall_hd_shot.png"
	var cx: float = 103.0
	var cy: float = 44.0
	var zoom: float = 4.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="): level = arg.substr(8)
		elif arg.begins_with("--out="): out_path = arg.substr(6)
		elif arg.begins_with("--x="): cx = float(arg.substr(4))
		elif arg.begins_with("--y="): cy = float(arg.substr(4))
		elif arg.begins_with("--zoom="): zoom = float(arg.substr(7))
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = level
	root.add_child(scene)
	await _frames(12)
	if scene.story_runner != null and scene.story_runner.is_running():
		scene.story_runner.skip_chapter()
		await _frames(8)
	if scene.has_method("_story_battle_start"):
		scene._story_battle_start()
		await _frames(8)
	if scene.has_method("_advance_until_player_turn") and scene.session != null and not scene.session.is_over():
		await scene._advance_until_player_turn()
		await _frames(6)
	# 隐藏 UI/小人与棋盘叠加，只看地图真实渲染（墙/门/栅栏/家具/地表）
	for n: Node in [scene.hud, scene.story_view, scene.unit_layer, scene.board_view, scene.fx_layer,
			scene.get_node_or_null("BattleHUD"), scene.get_node_or_null("BubbleLayer"), scene.get_node_or_null("FxLayer")]:
		if n is CanvasItem:
			(n as CanvasItem).visible = false
		elif n != null:
			for c: Node in n.get_children():
				if c is CanvasItem:
					(c as CanvasItem).visible = false
	await _frames(4)
	# 等开场/回合聚焦的延迟 tween 全部结束，再停跟随/杀 tween/定点/设缩放
	await _frames(50)
	var cc = scene.camera_controller
	if cc != null:
		cc.stop_follow()
		if cc._focus_tween != null and cc._focus_tween.is_valid():
			cc._focus_tween.kill()
		cc.set_process(false)
		cc.set_physics_process(false)
		cc.focus_on(Vector2i(int(cx), int(cy)))
		cc.set_zoom(zoom)
		# CC.set_zoom 会夹到 [1,2]；拍照用直接设 Camera2D.zoom（控制器已停 process，不会再改回）
		if scene.camera != null:
			scene.camera.zoom = Vector2(zoom, zoom)
			scene.camera.reset_smoothing()
	else:
		var cam: Camera2D = scene.camera
		if cam != null:
			cam.global_position = Vector2(cx * 32.0, cy * 32.0)
			cam.zoom = Vector2(zoom, zoom)
	await _frames(10)
	print("CAM ", scene.camera.global_position if scene.camera != null else "nil", " zoom=", scene.camera.zoom if scene.camera != null else "nil", " cc=", cc != null)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err, " level=", level, " focus=", cx, ",", cy, " zoom=", zoom)
	quit(0 if err == OK else 1)
