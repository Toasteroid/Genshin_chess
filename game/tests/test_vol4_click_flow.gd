extends SceneTree
## vol4 真实入口流程（选人页真实点击敌情简报 → 战斗场景开场 → 真实点击【掷网】完成要求 →
## 跳过章节到尾声 → 真实点击对白至结尾 video 动作（headless 显式跳过）→ wait flag → level_clear）。
## 运行：godot --headless --path game -s res://tests/test_vol4_click_flow.gd

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const PartyScene = preload("res://scenes/ui/party_select.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const MAP_VOL4: String = "res://data/maps/fairy_village_trainground_2.json"
const LEVEL_ID: String = "fairy_village_trainground_2"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 真实入口流程（选人简报 / 掷网 / 结尾 video） ===")
	await _test_party_briefing_real_click()
	await _test_battle_click_flow()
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


func _click_at(viewport: Viewport, pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		viewport.push_input(ev, true)
		await process_frame
	await _frames(2)


func _click_control(control: Control) -> void:
	await _click_at(control.get_viewport(), control.get_global_rect().get_center())


func _current_id(battle: Node) -> int:
	if battle.session == null or battle.session.current_unit() == null:
		return -1
	return battle.session.current_unit().unit_id


func _wait_player_ready(battle: Node, max_frames: int = 400) -> bool:
	for i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			return true
	return false


func _test_party_briefing_real_click() -> void:
	print("-- 选人页：真实点击 vol4 敌情简报 --")
	var page = PartyScene.instantiate()
	page.level_path_override = MAP_VOL4
	root.add_child(page)
	await _frames(4)
	_check("vol4 高难度选人页有敌情简报按钮", page.has_briefing_button() and page._briefing_button != null)
	if page._briefing_button != null:
		await _click_control(page._briefing_button)
		_check("真实点击敌情简报 → 弹层打开", page.is_briefing_open())
		var data: Dictionary = page.briefing_data()
		# vol4 的 5 个待机假人只由剧本按章生成、不在波次名单里，所以波次统计天然只有 16 个真敌（excluded_idle=0）
		_check("简报自动统计：16 敌军 / 无假人混入（total=%d excluded_idle=%d）" % [
			int(data.get("total", -1)), int(data.get("excluded_idle", -1))],
			int(data.get("total", -1)) == 16 and int(data.get("excluded_idle", -1)) == 0)
		_check("简报文本不含「假人」且非空", not page.briefing_text().is_empty() and not page.briefing_text().contains("假人"))
		var close_btn: Button = page.find_child("BriefingClose", true, false) as Button
		_check("弹层有关闭按钮", close_btn != null)
		if close_btn != null:
			await _click_control(close_btn)
			_check("真实点击关闭 → 弹层收起", not page.is_briefing_open())
	page.queue_free()
	await _frames(2)


func _test_battle_click_flow() -> void:
	print("-- 战斗场景真实点击流程（vol4） --")
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	_check("vol4 战斗场景装配成功（%s）" % str(battle.scenario.errors if battle.scenario != null else "null"),
		battle.session != null and battle.scenario != null and not battle.scenario.has_errors())
	if battle.session == null or battle.story_runner == null:
		battle.queue_free()
		await _frames(2)
		return
	_check("开场章节 = vol4_1_prelude（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_1_prelude")
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	# ① 真实点击对白：prelude → vol4_2_jeremia（特训章：只允许操作车尔尼 u1，按章生成假人 101）
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("真实点击推进序章对白到特训章（%s）" % battle.story_runner.current_chapter(),
		adv and battle.story_runner.current_chapter() == "vol4_2_jeremia")
	var dummy101: UnitState = battle.scenario.unit_by_id(101)
	_check("按章生成假人 101 在 (19,76)（训练场左半侧）且 scripted_idle（不占行动轴）",
		dummy101 != null and battle.grid.get_cell_of(101) == Vector2i(19, 76) and dummy101.is_scripted_idle())
	_check("control_units 白名单只允许车尔尼（%s）" % str(battle.session.controlled_units),
		battle.session.controlled_units == [1] and battle.session.is_player_controlled(1)
		and not battle.session.is_player_controlled(2))
	var dummy_view101 = battle.unit_views.view_of(101)
	_check("scripted_idle 假人 101 没有意图图标（presenter 跳过 + 不画空方块；icon=%s view_icon=%s）" % [
		str(battle.enemy_intent_icon_of(101)), str(dummy_view101.intent_icon) if dummy_view101 != null else "no_view"],
		battle.enemy_intent_icon_of(101) == &"" and dummy_view101 != null and dummy_view101.intent_icon == &"")
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_player_ready(battle)
	_check("轮到车尔尼（current=u%d input=u%d）" % [_current_id(battle), battle.input_unit_id],
		_current_id(battle) == 1 and battle.input_unit_id == 1)
	# ② 真实点击【掷网】→ 点相邻假人 101（先断言：掷网只在角色面板，不在底部技能栏出现第二个面）
	_check("掷网只在角色技能面板（底部技能栏无同 id 条目）",
		battle.hud.skill_bar.slot_of(&"jeremia_net") == null
		and battle.hud.character_skill_panel.button_of(&"jeremia_net") != null)
	var selected: bool = await driver._select_actor(1)
	_check("真实点击选中车尔尼", selected)
	# 假人在训练场左半侧：真实点击走位过去（车尔尼 SPEED 6，两段移动 = 2 AP），再等下一回合施放
	var walked: bool = await driver._walk_to({"unit": 1, "cell": [20, 76], "radius": 0, "timeout": 25.0})
	await _frames(4)
	_check("真实点击走位到假人 101 身旁（u1 @%s）" % str(battle.grid.get_cell_of(1)),
		walked and BoardMetrics.chebyshev(battle.grid.get_cell_of(1), Vector2i(19, 76)) == 1)
	# 两段移动用光 2 AP → 回合自动结束（UnitTurnAction AP<=0）→ 新回合车尔尼 AP 回满 2
	var ready_again: bool = false
	for _i: int in 200:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == 1 \
				and battle.session.current_unit() != null and battle.session.current_unit().get_ap() >= 2:
			ready_again = true
			break
	_check("走位耗尽 AP 后自动结束回合 → 新回合车尔尼 AP2（AP=%d）" % battle.session.current_unit().get_ap(),
		ready_again)
	var selected2: bool = await driver._select_actor(1)
	_check("新回合重新选中车尔尼", selected2)
	var clicked: bool = await driver._click_skill_button("jeremia_net")
	await _frames(4)
	var candidates: Array = battle.board_view.skill_candidate_cells()
	_check("真实点击【掷网】进入目标选择，且绿色判定框高亮射程内假人 101（候选 %s）" % str(candidates),
		clicked and battle.selection.mode == SelectionState.Mode.SKILL_TARGET and candidates.has(Vector2i(19, 76)))
	await driver._click_world(Vector2i(19, 76))
	await _frames(10)
	_check("掷网命中：假人 101 获得【被困网中】（hediff=%s）" % str(dummy101.has_hediff("stuck_in_net")),
		dummy101 != null and dummy101.has_hediff("stuck_in_net"))
	_check("剧本事件账本记下 ACTION net（unit=1）",
		battle.story_host.adapter.event_count({"kind": "ACTION", "unit": 1, "text": "net"}) >= 1)
	_check("车尔尼每场掷网次数 3→2", battle.scenario.unit_by_id(1).skill_uses_left(&"jeremia_net") == 2)
	_check("掷网命中后覆盖层为持续简笔画蛛网（stuck_in_net overlay_style=spider_web，不闪一次性大网贴图）",
		dummy101 != null and dummy101.hediff_overlays().any(func(o: Dictionary) -> bool: return str(o.get("style", "")) == "spider_web")
		and not battle.presentation_log.any(func(s: String) -> bool: return s.begins_with("skill_fx:jeremia_net@")))
	# ③ 继续真实点击对白：要求满足 → 章节完成 → vol4_3_semion（假人 101 回收、假人 102 生成）
	var adv2: bool = await driver._advance_dialogue(150)
	await _frames(12)
	_check("真实点击推进到下一特训章（%s）" % battle.story_runner.current_chapter(),
		adv2 and battle.story_runner.current_chapter() == "vol4_3_semion")
	var dummy102: UnitState = battle.scenario.unit_by_id(102)
	var dummy101_gone: bool = not battle.session.units.any(func(u: UnitState) -> bool: return u.unit_id == 101)
	_check("假人 101 已回收（不在会话/棋盘）/ 假人 102 在 (19,80) 且 scripted_idle",
		dummy101_gone and dummy102 != null and battle.session.units.has(dummy102)
		and battle.grid.get_cell_of(102) == Vector2i(19, 80) and dummy102.is_scripted_idle())
	# ④ 跳到尾声章：真实点击对白走完两屏字幕前的全部台词 → video 动作 → wait flag → level_clear
	var guard: int = 0
	while battle.story_runner.current_chapter() != "vol4_8_epilogue" and guard < 12:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(6)
	_check("跳转到尾声章（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_8_epilogue")
	var all_controlled: bool = true
	for uid: int in range(1, 6):
		if not battle.session.is_player_controlled(uid):
			all_controlled = false
	_check("vol4_6_prebattle 已交还全员操作权（1..5 均可行动；白名单=%s）" % str(battle.session.controlled_units),
		all_controlled and battle.session.controlled_units == [1, 2, 3, 4, 5])
	var video_requests: Array = []
	battle.story_host.port.video_requested.connect(func(path: String, skippable: bool, flag: String, subtitles: Array, ending: Dictionary) -> void:
		video_requests.append({"path": path, "skippable": skippable, "flag": flag, "subtitles": subtitles, "ending": ending}))
	# 逐帧真实点击对白，直到「通关记录已落」那一帧立刻检查黑幕（此时若立即释放视频层就会闪回 settle_4 CG）
	var clicked_story: int = 0
	var guard3: int = 0
	while guard3 < 900 and not battle.level_cleared_recorded:
		guard3 += 1
		if battle.story_view != null and battle.story_view.is_busy():
			await driver._click_story()
			clicked_story += 1
		await process_frame
	_check("尾声真实点击对白推进到结尾（点击 %d 次）" % clicked_story, clicked_story >= 10)
	_check("尾声触发 video 动作：path=res://assets/video/vol4_mv.ogv / skippable / flag=vol4_mv_done（%s）" % str(video_requests),
		video_requests.size() == 1
		and str((video_requests[0] as Dictionary).get("path", "")) == "res://assets/video/vol4_mv.ogv"
		and bool((video_requests[0] as Dictionary).get("skippable", false))
		and str((video_requests[0] as Dictionary).get("flag", "")) == "vol4_mv_done")
	var req_subs: Array = (video_requests[0] as Dictionary).get("subtitles", []) as Array if video_requests.size() == 1 else []
	_check("video 动作携带 10 条中英台词（首条 from=%.3f，末条 to=%.3f）" % [
		float((req_subs[0] as Dictionary).get("from", -1.0)) if req_subs.size() > 0 else -1.0,
		float((req_subs[req_subs.size() - 1] as Dictionary).get("to", -1.0)) if req_subs.size() > 0 else -1.0],
		req_subs.size() == 10
		and absf(float((req_subs[0] as Dictionary).get("from", -1.0)) - 16.652) < 0.001
		and absf(float((req_subs[9] as Dictionary).get("to", -1.0)) - 104.252) < 0.001)
	var req_end: Dictionary = (video_requests[0] as Dictionary).get("ending", {}) as Dictionary if video_requests.size() == 1 else {}
	var req_cards: Array = req_end.get("cards", []) as Array
	_check("video 动作携带结尾报幕（start=%.3f，2 张卡）" % float(req_end.get("start", -1.0)),
		absf(float(req_end.get("start", -1.0)) - 104.252) < 0.001 and req_cards.size() == 2
		and str((req_cards[0] as Dictionary).get("texture", "")).ends_with("assets/video/ending/card1.png")
		and str((req_cards[1] as Dictionary).get("texture", "")).ends_with("assets/video/ending/card2.png"))
	_check("headless 下视频显式跳过并写 flag（vol4_mv_done=%s）" % str(battle.story_host.adapter.flag("vol4_mv_done")),
		battle.story_host.adapter.flag("vol4_mv_done"))
	_check("wait flag 后 level_clear 被执行（level_cleared=%s）" % str(battle.story_runner.level_cleared),
		battle.story_runner.level_cleared)
	_check("通关记录已落（level_cleared_recorded=%s）" % str(battle.level_cleared_recorded),
		battle.level_cleared_recorded)
	_check("MV 段 BGM=metal_and_steel 且不循环（current=%s / looping=%s）" % [
		battle.bgm_player.current_path() if battle.bgm_player != null else "null",
		str(battle.bgm_player.is_looping()) if battle.bgm_player != null else "null"],
		battle.bgm_player != null and battle.bgm_player.current_path().ends_with("metal_and_steel.ogg")
		and not battle.bgm_player.is_looping())
	_check("MV 结束→通关瞬间：视频黑幕仍盖在剧本最后一张 CG 之上（cover=%s / CG可见=%s / level_clear=%s）" % [
		str(battle.has_video_cover()), str(battle.story_view.has_background()), str(battle.story_runner.level_cleared)],
		battle.has_video_cover() and battle.story_view.has_background() and battle.story_runner.level_cleared)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
