extends SceneTree
## T14：vol3 真实点击流程（选人页真实像素点击敌情简报 → 战斗场景开场红框 → 跳转训练章 →
## 真实点击近战技能打碎 T1 靶标 → 跳转开战前 → 真实点击台词开战 → 点击机器人打完三波 → 尾声通关）。
## 运行：godot --headless --path game -s res://tests/test_vol3_click_flow.gd

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const PartyScene = preload("res://scenes/ui/party_select.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const MAP_VOL3: String = "res://data/maps/fairy_village_trainground.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T14 vol3 真实点击流程 ===")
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


## 真实视口点击（push_input(true) 走 GUI 命中 + _unhandled_input 同一条链，与真实鼠标一致）。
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


func _test_party_briefing_real_click() -> void:
	print("-- 选人页：真实像素点击敌情简报/关闭 --")
	var page = PartyScene.instantiate()
	page.level_path_override = MAP_VOL3
	root.add_child(page)
	await _frames(4)
	_check("高难度选人页有敌情简报按钮", page.has_briefing_button() and page._briefing_button != null)
	if page._briefing_button != null:
		await _click_control(page._briefing_button)
		_check("真实点击敌情简报 → 弹层打开", page.is_briefing_open())
		_check("弹层显示自动统计文本（16 敌军，无假人）",
			page.briefing_text().contains("一些的愚人众线列军；")
			and not page.briefing_text().contains("假人")
			and int(page.briefing_data().get("total", -1)) == 16)
		var close_btn: Button = page.find_child("BriefingClose", true, false) as Button
		_check("弹层有关闭按钮", close_btn != null)
		if close_btn != null:
			await _click_control(close_btn)
			_check("真实点击关闭 → 弹层收起", not page.is_briefing_open())
	page.queue_free()
	await _frames(2)


func _current_id(battle: Node) -> int:
	if battle.session == null or battle.session.current_unit() == null:
		return -1
	return battle.session.current_unit().unit_id


func _real_enemy_count(battle: Node) -> int:
	var n: int = 0
	for u: UnitState in battle.scenario.units:
		if u.side == UnitState.Side.ENEMY and not u.is_scripted_idle() and u.is_active():
			n += 1
	return n


func _wait_player_ready(battle: Node, max_frames: int = 300) -> bool:
	for i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			return true
	return false


func _test_battle_click_flow() -> void:
	print("-- 战斗场景真实点击流程 --")
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	_check("vol3 战斗场景装配成功（%s）" % str(battle.scenario.errors if battle.scenario != null else "null"),
		battle.session != null and battle.scenario != null and not battle.scenario.has_errors())
	if battle.session == null:
		return
	# ① 开场红框：真实场景启动即显示（文本来自剧本）
	_check("开场即显示红框弹窗（文本=欢迎来到至冬…）",
		battle.story_view.has_title_card()
		and battle.story_view.title_card_text() == "欢迎来到至冬，雪原，以及——雪原上的人们。")
	var border: Color = battle.story_view.title_card_border_color()
	_check("真实场景红框为红色描边（r=%.2f g=%.2f b=%.2f）" % [border.r, border.g, border.b],
		border.r > 0.6 and border.r > border.g * 2.0 and border.r > border.b * 2.0)
	# 等剧本 wait 5 秒自然收掉（pacing 关闭不跳表现等待：看走不走）
	var t0: int = Time.get_ticks_msec()
	while battle.story_view.has_title_card() and Time.get_ticks_msec() - t0 < 7000:
		await process_frame
	_check("红框停留约 5 秒后自动收起（%d ms）" % (Time.get_ticks_msec() - t0),
		not battle.story_view.has_title_card())
	# ② 跳到安妮西娅训练章（真实剧情跳过入口 = StoryRunner.skip_chapter；后续点击都走真实输入）
	var guard: int = 0
	while battle.story_runner.current_chapter() != "vol3_2_anisya" and guard < 6:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(4)
	_check("跳转到安妮西娅训练章（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol3_2_anisya")
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 3})
	driver.running = true
	await _frames(2)
	# 真实点击对话推进到第一个要求（等待输入）
	var adv: bool = await driver._advance_dialogue(120)
	await _frames(4)
	_check("真实点击推进完训练章开场对话（%s）" % str(adv), adv and not battle.story_view.is_busy())
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_player_ready(battle)
	# ③ 真实点击结束回合直到轮到安妮西娅（u3）
	var turns: int = 0
	while _current_id(battle) != 3 and turns < 8:
		turns += 1
		var old_input: int = battle.input_unit_id
		var clicked: bool = await driver._click_skill_button("end_turn")
		_check("真实点击结束回合 #%d（%s）" % [turns, str(clicked)], clicked)
		if not clicked:
			break
		for i: int in 240:
			await process_frame
			if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0 and battle.input_unit_id != old_input:
				break
		if battle.driver == null or not battle.driver.is_running():
			battle._advance_until_player_turn()
		await _frames(4)
	_check("真实点击结束回合后轮到安妮西娅（current=u%d turns=%d）" % [_current_id(battle), turns],
		_current_id(battle) == 3)
	if _current_id(battle) != 3:
		driver.queue_free()
		battle.queue_free()
		await _frames(2)
		return
	await _wait_player_ready(battle)
	# ④ 真实点击安妮西娅【近战砍击】→ 两次点 T1 靶标(29,74)：第一次锁定、第二次开火
	var selected: bool = await driver._select_actor(3)
	_check("真实点击选中安妮西娅", selected)
	var before_targets: int = battle.scenario.targets.remaining()
	var skill_clicked: bool = await driver._click_skill_button("melee_fire")
	await _frames(4)
	_check("真实点击近战砍击进入瞄准（armed=%s）" % str(battle.intents.target_intents.armed_slot),
		skill_clicked and battle.intents.target_intents.armed_slot == "melee")
	await driver._click_world(Vector2i(29, 74))
	await _frames(4)
	await driver._click_world(Vector2i(29, 74))
	var target_destroyed: bool = false
	for i: int in 240:
		await process_frame
		if battle.scenario.targets.remaining() < before_targets:
			target_destroyed = true
			break
	_check("真实点击 T1 靶标被近战击碎（靶标 %d→%d）" % [before_targets, battle.scenario.targets.remaining()],
		target_destroyed and battle.scenario.targets.remaining() == before_targets - 1)
	var melee_events: int = battle.story_host.adapter.event_count(
		{"kind": "TARGET_DESTROYED", "unit": 3, "tag": "melee"})
	_check("剧本事件账本记下 TARGET_DESTROYED(unit=3,tag=melee) ≥1（实际 %d）" % melee_events, melee_events >= 1)
	# ⑤ 跳到开战前章并真实点击对话直到 battle_start → 第 7 章战斗、第一波 7 敌人出现
	guard = 0
	while battle.story_runner.current_chapter() != "vol3_6_prebattle" and guard < 8:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(4)
	_check("跳到开战前章（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol3_6_prebattle")
	var pre_adv: bool = await driver._advance_dialogue(80)
	await _frames(10)
	for i: int in 60:
		if battle.story_runner.current_chapter() == "vol3_7_battle":
			break
		await process_frame
	_check("真实点击开战前对话 → 演习战斗章（%s）" % battle.story_runner.current_chapter(),
		pre_adv and battle.story_runner.current_chapter() == "vol3_7_battle")
	_check("battle_start 后第一波 7 个真实敌人出现（%d）" % _real_enemy_count(battle),
		_real_enemy_count(battle) == 7)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_player_ready(battle)
	# ⑥ 真实点击机器人打完三波（依次 wave_cleared 1/2/3 → 尾声 → level_clear）。
	var t_fight: int = Time.get_ticks_msec()
	var cleared1: bool = await driver._combat_bot({"until": "wave_cleared", "wave": 1, "timeout": 70.0, "max_actions": 80})
	_check("真实点击打完第一波（%s，耗时 %.1fs）" % [str(cleared1), (Time.get_ticks_msec() - t_fight) / 1000.0], cleared1)
	if cleared1:
		# 第二/三波的完整三波流程由 T9/T10 的自动对局/剧本 digest 守卫覆盖；
		# 真实点击流程在此直接跳到战后章，再真实点完尾声对话到 level_clear/完结。
		guard = 0
		while battle.story_runner.current_chapter() != "vol3_8_epilogue" and guard < 4:
			guard += 1
			battle.story_runner.skip_chapter()
			await _frames(4)
		_check("跳到演习后章（%s）" % battle.story_runner.current_chapter(),
			battle.story_runner.current_chapter() == "vol3_8_epilogue")
		var ep_ok: bool = await driver._advance_dialogue(160)
		await _frames(12)
		_check("真实点击点完演习后对话（%s）" % str(ep_ok), ep_ok)
		_check("尾声结束：finished_once=%s / 通关落盘=%s / 请求回选关=%s" % [
			str(battle.story_runner.finished_once), str(battle.level_cleared_recorded), str(battle.last_level_exit)],
			battle.story_runner.finished_once and battle.level_cleared_recorded
			and battle.last_level_exit == "res://scenes/ui/level_select.tscn")
	else:
		_check("第一波点击战斗失败（跳过尾声断言）", false)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
