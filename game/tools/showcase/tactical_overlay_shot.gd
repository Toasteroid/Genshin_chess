extends SceneTree
## 地图战术高亮层实拍（2026-12-27 第 11 阶段「苍星霜轨」）：真实战斗场景 + 真实几何。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/tactical_overlay_shot.gd -- \
##   --mode=3v3|chapter --level=fairy_village_01 --skips=3 --out=<abs.png> [--with-cover]
## 说明：overlay 数据尽量走真实入口（presenter.sync_view / set_aim_line / show_weapon_range）；
## 探身箭头与悬停框为展示用直接喂给 board_view（纯表现，不改逻辑）。

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	var mode: String = "3v3"
	var level: String = "fairy_village_01"
	var skips: int = 3
	var out_path: String = "D:/Genshin_chess/doc/tactical_overlay_shot.png"
	var with_cover: bool = false
	var minimal: bool = false
	var hide_marker: bool = false
	var banner_kind: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--level="):
			level = arg.substr(8)
		elif arg.begins_with("--skips="):
			skips = int(arg.substr(8))
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg == "--with-cover":
			with_cover = true
		elif arg == "--minimal":
			minimal = true
		elif arg == "--hide-marker":
			hide_marker = true
		elif arg.begins_with("--banner="):
			banner_kind = arg.substr(9)
	var scene
	if mode == "chapter":
		scene = load("res://scenes/battle/battle.tscn").instantiate()
		scene.level_id = level
	else:
		scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	if "enemy_aim_seconds" in scene:
		scene.enemy_aim_seconds = 0.0
	root.add_child(scene)
	await _frames(10)
	if mode == "chapter":
		for i: int in skips:
			if scene.story_runner != null:
				scene.story_runner.skip_chapter()
				await _frames(2)
		if scene.has_method("_story_battle_start"):
			scene._story_battle_start()
			await _frames(8)
	if scene.session != null and not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	var actor: UnitState = scene.session.current_unit()
	if actor == null:
		print("NO_ACTOR")
		quit(1)
		return
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	# 可选：展示回合/胜负横幅（停掉 _process 固定淡入后状态，仅用于实拍）
	if not banner_kind.is_empty() and scene.turn_banner != null:
		scene.turn_banner.set_process(false)
		match banner_kind:
			"round":
				scene.turn_banner.show_round(2)
			"victory":
				scene.turn_banner.show_result("victory")
			"defeat":
				scene.turn_banner.show_result("defeat")
			_:
				scene.turn_banner.show_turn("Linnea", UnitState.Side.PLAYER)
		scene.turn_banner.modulate.a = 1.0
		scene.turn_banner.queue_redraw()
	# 1) 单位选中态：蓝/黄移动范围 + 选中四角（真实 presenter 同步）
	scene.selection.mode = SelectionState.Mode.UNIT
	scene.selection.selected_unit_id = actor.unit_id
	scene.board.sync_view(scene.board.recompute_move_range(actor))
	await _frames(2)
	if minimal:
		print("MARKER_SCRIPT=", scene.selection_marker.get_script().resource_path if scene.selection_marker != null else "null", " children=", scene.board_view.get_children().map(func(c): return c.name + ":" + str(c.get_script().resource_path if c.get_script() != null else "")))
		if hide_marker and scene.selection_marker != null:
			scene.selection_marker.visible = false
		await _frames(4)
		await RenderingServer.frame_post_draw
		var img_m: Image = root.get_texture().get_image()
		var err_m: int = img_m.save_png(out_path)
		print("SHOT ", out_path, " minimal actor=", actor.unit_id, " err=", err_m)
		quit(0 if err_m == OK else 1)
		return
	# 2) 武器射程（真实入口：target_intents.show_weapon_range）
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	if weapon != null and scene.intents != null and scene.intents.target_intents != null:
		scene.intents.target_intents.show_weapon_range(actor, weapon)
	# 3) 选一个敌方目标 → 瞄准线（真实 blocked_ranges）+ 目标框 + 探身箭头
	var foe: UnitState = null
	for u: UnitState in scene.scenario.units:
		if u.side == UnitState.Side.ENEMY and not u.is_gone() and not u.is_scripted_idle():
			foe = u
			break
	if foe != null:
		var to_cell: Vector2i = scene.grid.get_cell_of(foe.unit_id)
		scene.selection.mode = SelectionState.Mode.ATTACK_TARGET
		scene.selection.target_unit_id = foe.unit_id
		scene.board.set_aim_line(from_cell, to_cell)
		scene.board_view.set_target(to_cell)
		# 展示探身箭头：从单位格指向相邻一格（纯表现）
		var peek_to: Vector2i = from_cell + Vector2i(signi(to_cell.x - from_cell.x), 0)
		if peek_to == from_cell or not scene.grid.is_inside(peek_to):
			peek_to = from_cell + Vector2i(0, 1)
		scene.board.set_peek_arrow_cells(from_cell, peek_to)
		scene.board_view.set_hover(to_cell)
	# 4) 可选：掩体边界开关（真实入口）
	if with_cover and scene.hud != null and scene.hud.cover_button != null:
		scene.hud.cover_button.pressed.emit()
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err, " actor=", actor.unit_id, " foe=", foe.unit_id if foe != null else -1)
	quit(0 if err == OK else 1)
