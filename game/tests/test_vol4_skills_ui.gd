extends SceneTree
## vol4 新民兵技能：绿色判定框（可施放技能的敌人高亮）+ 技能特效接线守卫。
## 用户 2026-12-27：怀疑三个民兵的技能都没有接入绿色判定框与技能特效；
## 车尔尼的网需要生成透明底特效素材，西蒙的翔闪 / 萨拉的飞镖（来去无踪）用 char_skill_assets 现有素材。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const FX_PATH: String = "res://data/skill_effects.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 新民兵技能：绿色判定框 + 技能特效 ===")
	_test_effect_mapping()
	await _test_sara_green_and_fx()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _count_png(dir_path: String) -> int:
	var n: int = 0
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return 0
	for name: String in da.get_files():
		if name.to_lower().ends_with(".png"):
			n += 1
	return n


func _test_effect_mapping() -> void:
	var mapping: Dictionary = ConfigLoader.read_json(FX_PATH)
	var net: Dictionary = mapping.get("jeremia_net", {}) as Dictionary
	var net_def: Dictionary = ConfigLoader.read_json("res://data/hediffs/stuck_in_net.json")
	_check("掷网：施放瞬间无一次性大网贴图（jeremia_net skip_cast），命中后由【被困网中】持续蛛网覆盖（overlay_style=%s, scale=%.2f）" % [str(net_def.get("overlay_style", "")), float(net_def.get("overlay_scale", -1.0))],
		bool(net.get("skip_cast", false)) and str(net_def.get("overlay_style", "")) == "spider_web"
		and str(net_def.get("overlay_texture", "")).is_empty() and float(net_def.get("overlay_scale", 0.0)) > 0.0)
	var blink: Dictionary = mapping.get("semion_blink", {}) as Dictionary
	var blink_dir: String = str((blink.get("frames", {}) as Dictionary).get("dir", ""))
	_check("翔闪 semion_blink 用现有 Semion_skill3/flying 帧（%d 帧）" % _count_png(blink_dir),
		blink_dir.ends_with("Semion_skill3/flying") and _count_png(blink_dir) >= 1)
	var vn: Dictionary = mapping.get("yevgeniya_vanishing", {}) as Dictionary
	var vn_dir: String = str((vn.get("frames", {}) as Dictionary).get("dir", ""))
	_check("来去无踪（飞镖）yevgeniya_vanishing 用现有 Yevgeniya_skill3 帧（%d 帧）" % _count_png(vn_dir),
		vn_dir.ends_with("Yevgeniya_skill3") and _count_png(vn_dir) >= 10)


func _test_sara_green_and_fx() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground_2"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 4})
	driver.running = true
	await _frames(2)
	for _i: int in 4:
		battle.story_runner.skip_chapter()
		await _frames(6)
	_check("到达 vol4_5_yevgeniya（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_5_yevgeniya")
	var dummy: UnitState = battle.scenario.unit_by_id(105)
	_check("假人 105 入场于 (19,82)（左半侧）且 scripted_idle",
		dummy != null and battle.grid.get_cell_of(105) == Vector2i(19, 82) and dummy.is_scripted_idle())
	var adv0: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("真实点击对白读完，停在萨拉的要求处（%s）" % str(adv0),
		adv0 and battle.story_runner.current_chapter() == "vol4_5_yevgeniya")
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 4)
	_check("轮到萨拉（input=u%d）" % battle.input_unit_id, battle.input_unit_id == 4)
	# 剧本把萨拉放到假人身旁（走位由玩家完成；这里为聚焦技能框/特效，用剧本端口 move_unit 就位）
	var moved: Dictionary = battle.story_host.port.move_unit(4, Vector2i(20, 82))
	await _frames(8)
	_check("萨拉就位到假人身旁 (20,82)（%s）" % str(moved.get("ok", false)),
		bool(moved.get("ok", false)) and battle.grid.get_cell_of(4) == Vector2i(20, 82))
	# 【劫越】绿色判定框：射程 1 内假人 105 格高亮
	var selected: bool = await driver._select_actor(4)
	_check("真实点击选中萨拉", selected)
	var armed_rob: bool = await driver._click_skill_button("yevgeniya_rob")
	await _frames(4)
	var rob_cells: Array = battle.board_view.skill_candidate_cells()
	_check("【劫越】真实点击后进入选目标，绿色判定框高亮射程内假人 105（候选 %s）" % str(rob_cells),
		armed_rob and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"yevgeniya_rob" and rob_cells.has(Vector2i(19, 82)))
	# 取消后点【来去无踪】：同样有绿色判定框，并真实施放 → 特效日志
	battle._clear_selection()
	await _frames(3)
	await driver._select_actor(4)
	var armed_vn: bool = await driver._click_skill_button("yevgeniya_vanishing")
	await _frames(4)
	var vn_cells: Array = battle.board_view.skill_candidate_cells()
	_check("【来去无踪】真实点击后绿色判定框高亮射程内假人 105（候选 %s）" % str(vn_cells),
		armed_vn and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"yevgeniya_vanishing" and vn_cells.has(Vector2i(19, 82)))
	var hp_before: int = dummy.get_hp()
	await driver._click_world(Vector2i(19, 82))
	await _frames(16)
	_check("【来去无踪】真实点击目标施放成功：假人 105 受伤（%d→%d）/ 账本 ACTION vanishing" % [
		hp_before, dummy.get_hp() if not dummy.is_gone() else 0],
		(dummy.is_gone() or dummy.get_hp() < hp_before)
		and battle.story_host.adapter.event_count({"kind": "ACTION", "unit": 4, "text": "vanishing"}) >= 1)
	_check("来去无踪（飞镖）特效已播放（presentation_log 含 skill_fx:yevgeniya_vanishing）",
		battle.presentation_log.any(func(s: String) -> bool: return s.begins_with("skill_fx:yevgeniya_vanishing@")))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false
