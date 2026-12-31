extends SceneTree
const Registry = preload("res://scripts/systems/assembly/content_registry.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const PROBE_FIXTURE: String = "res://tests/fixtures/ai_new_enemy_probe.json"
const PROBE_UNIT_ID: String = "ai_probe_warden"
## P4.3 可读性实拍：真实战斗场景（马克西姆撬棍测试场景，玩家与敌人相邻，镜头正对）下截取
##   --mode=detail  头顶角色短标签 + 悬停敌人详情（评分明细展开）
##   --mode=log     Vesna's Operation Room 全屏 AI 日志（真实 AiDriver 日志入口写入条目，含候选/小棋盘）
##   --mode=multi   多编队真实场景（炮兵被护卫 + 护卫 + 集火目标）：截取多角色头顶短标签与炮兵详情（评分明细展开）
##   --mode=probe   P5 新敌人接入样例：测试注入 ai_probe_warden（仅数据），真实 BattleScene 截取新护卫与既有炮兵标签/详情
## 用法（非 headless；建议用临时 APPDATA 隔离存档）：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/p4_intent_shot.gd -- --mode=detail --out=<绝对路径.png>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_path: String = ""
	var mode: String = "detail"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
	if out_path.is_empty():
		if mode == "multi":
			out_path = "D:/Genshin_chess/AI升级执行文档/P4_多编队_炮兵被护卫与护卫.png"
		elif mode == "probe":
			out_path = "D:/Genshin_chess/AI升级执行文档/P5_新敌人接入样例.png"
		else:
			out_path = "D:/Genshin_chess/AI升级执行文档/P4_意图预告_%s.png" % mode
	var scene = null
	if mode == "probe":
		var fixture: Dictionary = ConfigLoader.read_json(PROBE_FIXTURE)
		Registry.register_unit_override_for_test(fixture.get("probe_unit", {}) as Dictionary)
		scene = load("res://scenes/battle/battle.tscn").instantiate()
		scene.scenario_path = PROBE_FIXTURE
		scene.map_path = "res://data/maps/fairy_village_01.json"
		scene.volume_owners_override = {"units": {PROBE_UNIT_ID: "shared"}}
	else:
		var scene_path: String = "res://scenes/tests/battle_p4_readability_ui.tscn" if mode == "multi" else "res://scenes/tests/battle_maxim_crowbar_ui.tscn"
		scene = load(scene_path).instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	root.add_child(scene)
	await _frames(6)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	if mode == "multi" or mode == "probe":
		await create_timer(1.0).timeout
	scene._refresh_enemy_intent_icons()
	await _frames(4)
	scene._ensure_intent_detail_panel()
	scene._ensure_ai_debug_panel()
	var enemy_uid: int = -1
	var enemy_cell: Vector2i = Vector2i(-1, -1)
	var preferred_uid: int = -1
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		var snap: Dictionary = scene.intent_presenter.intent_of(unit.unit_id)
		if snap.is_empty() or (snap.get("score_items", []) as Array).is_empty():
			continue
		if mode == "probe" and bool(snap.get("is_protector", false)):
			preferred_uid = unit.unit_id
			enemy_uid = unit.unit_id
			enemy_cell = scene.scenario.grid.get_cell_of(unit.unit_id)
			break
		if mode == "multi" and bool(snap.get("is_protected_hvt", false)):
			preferred_uid = unit.unit_id
			enemy_uid = unit.unit_id
			enemy_cell = scene.scenario.grid.get_cell_of(unit.unit_id)
			break
		if enemy_uid < 0:
			enemy_uid = unit.unit_id
			enemy_cell = scene.scenario.grid.get_cell_of(unit.unit_id)
	if preferred_uid >= 0:
		enemy_uid = preferred_uid
	if mode == "detail" or mode == "multi" or mode == "probe":
		if scene.enemy_intent_detail != null and enemy_uid >= 0:
			if not scene.enemy_intent_detail.visible or scene.enemy_intent_detail.current_unit_id() != enemy_uid:
				scene.toggle_enemy_intent_panel(enemy_uid)
			await _frames(3)
			if not scene.enemy_intent_detail.is_score_expanded():
				scene.enemy_intent_detail.toggle_score_expanded()
		await _frames(4)
	else:
		if enemy_uid >= 0:
			var ai_driver: AiDriver = scene.ai_source.driver
			var unit: UnitState = scene.scenario.unit_by_id(enemy_uid)
			var origin_cell: Vector2i = scene.scenario.grid.get_cell_of(unit.unit_id)
			var built: Dictionary = ai_driver.preview_decision(scene.session, scene.scenario, unit, scene.pathfinder)
			if bool(built.get("ok", false)) and built.get("decision", null) != null:
				ai_driver._log_ai_decision(scene.session, scene.scenario, unit, built.get("decision", null) as AiDecision, -1, origin_cell)
		scene.hud.ai_log_button.pressed.emit()
		await _frames(4)
		if scene.ai_debug_panel != null:
			scene.ai_debug_panel.refresh()
		await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	scene.queue_free()
	if mode == "probe":
		Registry.clear_unit_overrides_for_test()
	await _frames(2)
	quit(0 if err == OK else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
