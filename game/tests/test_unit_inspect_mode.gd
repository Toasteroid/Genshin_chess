extends SceneTree
## 战斗「查看单位」模式（2026-12-27 用户口径）：
##   · 「掩体边界」正上方新增同款按钮「查看单位」；进入后屏幕边缘出现一圈细线框；
##   · 点击任意单位（我方/敌人/盟友/第三方/假人）→ 右侧 INFO 自动弹出该单位状态；查看期间不触发移动/攻击/正常选择；
##   · 左侧「技能」显示被查看单位的只读技能（不可施放）；无技能单位显示空态「该单位没有可查看的技能」并保留单位名；
##   · 再点「查看单位」或按 Esc 退出；退出恢复进入前的 INFO 可见性、技能面板开关与当前角色正常内容。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 查看单位模式（按钮 / 边框 / INFO / 只读技能 / 退出恢复 / 真实点击）===")
	await _test_inspect_flow()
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
	if control == null:
		return
	await _click_at(control.get_viewport(), control.get_global_rect().get_center())


func _press_escape(viewport: Viewport) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.physical_keycode = KEY_ESCAPE
		ev.pressed = pressed
		viewport.push_input(ev, true)
		await process_frame
	await _frames(2)


func _current_id(battle: Node) -> int:
	if battle.session == null or battle.session.current_unit() == null:
		return -1
	return battle.session.current_unit().unit_id


func _wait_player_ready(battle: Node, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			return true
	return false


func _test_inspect_flow() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("进入 vol4_2_jeremia 特训章（%s）" % battle.story_runner.current_chapter(),
		adv and battle.story_runner.current_chapter() == "vol4_2_jeremia")
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_player_ready(battle)
	_check("轮到车尔尼且玩家可操作（current=u%d input=u%d）" % [_current_id(battle), battle.input_unit_id],
		_current_id(battle) == 1 and battle.input_unit_id == 1)
	var hud = battle.hud
	var inspect_btn: Button = hud.inspect_button
	var cover_btn: Button = hud.cover_button
	var frame: Control = hud.inspect_frame
	_check("HUD 存在「查看单位」按钮且位于「掩体边界」正上方（同锚点/同宽/同高/间距 %.0fpx）" % (
		(cover_btn.offset_top - inspect_btn.offset_bottom) if inspect_btn != null and cover_btn != null else -1.0),
		inspect_btn != null and inspect_btn.visible and inspect_btn.text == "查看单位"
		and inspect_btn.anchor_left == cover_btn.anchor_left and inspect_btn.anchor_top == cover_btn.anchor_top
		and inspect_btn.anchor_right == cover_btn.anchor_right and inspect_btn.anchor_bottom == cover_btn.anchor_bottom
		and is_equal_approx(inspect_btn.offset_left, cover_btn.offset_left)
		and is_equal_approx(inspect_btn.offset_right, cover_btn.offset_right)
		and is_equal_approx(inspect_btn.offset_bottom - inspect_btn.offset_top, cover_btn.offset_bottom - cover_btn.offset_top)
		and inspect_btn.offset_bottom <= cover_btn.offset_top - 3.0)
	_check("屏幕边缘细线框存在、初始隐藏、不拦截鼠标（InspectFrame）",
		frame != null and frame.name == "InspectFrame" and not frame.visible
		and frame.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	# 记录进入前的正常状态：不选任何单位、INFO 关闭、技能面板关闭
	var ap_before: int = battle.session.current_unit().get_ap()
	var current_before: int = _current_id(battle)
	var mode_before: int = battle.selection.mode
	var sel_before: int = battle.selection.selected_unit_id
	_check("进入查看前：INFO 与技能面板默认关闭", not hud.is_info_panel_visible() and not hud.is_character_skill_open())
	# ① 真实点击「查看单位」进入查看模式
	await _click_control(inspect_btn)
	await _frames(3)
	_check("真实点击「查看单位」→ 进入只读查看模式（active=%s / 按钮=%s / 边框可见=%s）" % [
		str(battle.is_inspect_mode_active()), inspect_btn.text, str(frame.visible)],
		battle.is_inspect_mode_active() and inspect_btn.text == "查看单位：开"
		and inspect_btn.button_pressed and frame.visible and bool(frame.is_active()))
	var vp_rect: Rect2 = frame.get_viewport().get_visible_rect()
	_check("细线框铺满当前视口可见矩形（frame=%s / viewport=%s）" % [str(frame.size), str(vp_rect.size)],
		frame.size.is_equal_approx(vp_rect.size) and frame.position == Vector2.ZERO)
	# ② 真实点击假人 101（scripted_idle 敌方单位）→ INFO 自动弹出该单位状态；不改变正常选择/AP
	var dummy_cell: Vector2i = battle.grid.get_cell_of(101)
	await driver._click_world(dummy_cell)
	await _frames(4)
	_check("真实点击假人 101 → 被查看单位=101 且右侧 INFO 自动弹出（visible=%s）" % str(hud.is_info_panel_visible()),
		battle.inspect_mode.inspected_unit_id() == 101 and hud.is_info_panel_visible()
		and hud.info_panel.inspect_unit() != null and hud.info_panel.inspect_unit().unit_id == 101)
	var dummy_lines: String = "\n".join(hud.info_panel.lines())
	_check("INFO 卡片标题=查看单位、含假人名字/HP 等状态（lines 首行=%s）" % (
		hud.info_panel.lines()[0] if hud.info_panel.lines().size() > 0 else ""),
		hud.info_panel.lines().size() > 0 and hud.info_panel.lines()[0] == "查看单位"
		and dummy_lines.contains(battle.scenario.name_of(101)) and dummy_lines.contains("HP ")
		and hud.info_panel.title_text().contains(battle.scenario.name_of(101)))
	_check("查看假人时不会触发正常选择/移动/攻击（mode %d→%d / 选中 %d→%d / AP %d→%d）" % [
		mode_before, battle.selection.mode, sel_before, battle.selection.selected_unit_id,
		ap_before, battle.session.current_unit().get_ap()],
		battle.selection.mode == mode_before and battle.selection.selected_unit_id == sel_before
		and battle.session.current_unit().get_ap() == ap_before and _current_id(battle) == current_before
		and battle.story_host.adapter.event_count({"kind": "MOVE_STARTED"}) == 0
		and battle.story_host.adapter.event_count({"kind": "SHOT_RESOLVED"}) == 0)
	# ③ 真实点击左侧「技能」→ 打开只读面板；假人无技能 → 空态提示 + 保留单位名
	await _click_control(hud.character_skill_toggle)
	await _frames(3)
	var panel = hud.character_skill_panel
	_check("查看假人时真实点击左侧「技能」→ 展开面板（open=%s / read_only=%s）" % [
		str(hud.is_character_skill_open()), str(panel.is_read_only())],
		hud.is_character_skill_open() and panel.is_read_only())
	_check("假人无技能：空态提示「该单位没有可查看的技能」且标题保留单位名（标题=%s / 空态=%s）" % [
		panel.title_text(), panel.empty_text()],
		panel.title_text().begins_with("查看单位") and panel.title_text().contains(battle.scenario.name_of(101))
		and panel.empty_text() == "该单位没有可查看的技能" and panel.hint_text() == "只读查看（不可施放）"
		and panel.visible_entries().is_empty())
	# ④ 真实点击我方另一名角色（西蒙 u2）→ INFO/技能面板都切到被查看单位；技能条目只读禁用
	var semion_cell: Vector2i = battle.grid.get_cell_of(2)
	await driver._click_world(semion_cell)
	await _frames(4)
	_check("点击我方西蒙 → 被查看单位=2，INFO 切到西蒙（含名字/HP）且面板保持展开",
		battle.inspect_mode.inspected_unit_id() == 2 and hud.is_info_panel_visible()
		and hud.info_panel.inspect_unit().unit_id == 2
		and "\n".join(hud.info_panel.lines()).contains(battle.scenario.name_of(2))
		and "\n".join(hud.info_panel.lines()).contains("HP "))
	var entries_now = panel.visible_entries()
	var has_blink: bool = false
	for e: SkillCatalog.Entry in entries_now:
		if e.id == &"semion_blink":
			has_blink = true
	var blink_btn: Button = panel.button_of(&"semion_blink")
	_check("左侧技能面板显示西蒙的技能（条目 %d 个，含翔闪；全部只读禁用）" % entries_now.size(),
		panel.is_read_only() and panel.title_text().contains(battle.scenario.name_of(2))
		and has_blink and blink_btn != null and blink_btn.disabled)
	var skill_events_before: int = battle.story_host.adapter.event_count({"kind": "SKILL"})
	var emitted_skill: Array = []
	panel.skill_pressed.connect(func(id: StringName) -> void: emitted_skill.append(id))
	if blink_btn != null:
		await _click_control(blink_btn)
	await _frames(2)
	_check("查看模式技能只读：真实点击禁用技能按钮不会发射 skill_pressed / SKILL 事件（emitted=%s）" % str(emitted_skill),
		emitted_skill.is_empty() and battle.story_host.adapter.event_count({"kind": "SKILL"}) == skill_events_before)
	# ⑤ 查看期间直接调用结束回合/技能入口被拒绝并留痕（不静默）
	var warnings_before: int = RejectClass.recent().size()
	battle.intents.request_end_turn()
	battle.intents.on_skill_pressed(&"semion_blink")
	battle._on_undo_pressed()
	await _frames(2)
	_check("查看模式中战斗操作入口（结束回合/技能/悔棋）被拒绝并留痕（Reject 记录 +%d；回合/AP 不变）" % (RejectClass.recent().size() - warnings_before),
		RejectClass.recent().size() > warnings_before and _current_id(battle) == current_before
		and battle.session.current_unit().get_ap() == ap_before)
	# ⑥ 点空地不改变当前查看对象，也不退出查看模式
	var empty_cell: Vector2i = Vector2i(10, 10)
	if battle.grid.get_occupant(empty_cell) >= 0 or not battle.grid.is_terrain_walkable(empty_cell):
		for y: int in range(0, 40):
			var found := false
			for x: int in range(0, 15):
				var c: Vector2i = Vector2i(x, y)
				if battle.grid.is_inside(c) and battle.grid.is_terrain_walkable(c) and battle.grid.get_occupant(c) < 0:
					empty_cell = c
					found = true
					break
			if found:
				break
	await driver._click_world(empty_cell)
	await _frames(3)
	_check("查看模式点空地：不退出查看模式、不改变当前被查看单位（仍=2）",
		battle.is_inspect_mode_active() and battle.inspect_mode.inspected_unit_id() == 2)
	# ⑦ 关闭 INFO 后再点单位 → INFO 自动重新弹出
	await _click_control(hud.info_toggle)
	await _frames(2)
	_check("真实点击 INFO 开关可收起信息栏（visible=%s）" % str(hud.is_info_panel_visible()), not hud.is_info_panel_visible())
	await driver._click_world(dummy_cell)
	await _frames(4)
	_check("再次点击单位 → 右侧 INFO 自动重新弹出并切回假人 101",
		hud.is_info_panel_visible() and battle.inspect_mode.inspected_unit_id() == 101
		and hud.info_panel.inspect_unit().unit_id == 101)
	# ⑧ 按 Esc 退出：恢复进入前的 HUD 状态（INFO 关闭、技能面板关闭、内容恢复当前角色）
	await _press_escape(root)
	await _frames(4)
	_check("按 Esc 退出查看模式（active=%s / 按钮=%s / 边框可见=%s）" % [
		str(battle.is_inspect_mode_active()), inspect_btn.text, str(frame.visible)],
		not battle.is_inspect_mode_active() and inspect_btn.text == "查看单位"
		and not inspect_btn.button_pressed and not frame.visible and not bool(frame.is_active()))
	_check("退出后 INFO 恢复进入前可见性（关闭）且清除查看覆盖（inspect=%s）" % str(hud.info_panel.inspect_unit()),
		not hud.is_info_panel_visible() and hud.info_panel.inspect_unit() == null)
	_check("退出后技能面板恢复进入前开关（关闭）且回到当前角色正常内容（read_only=%s / 标题=%s）" % [
		str(panel.is_read_only()), panel.title_text()],
		not hud.is_character_skill_open() and not panel.is_read_only() and panel.title_text() == "角色技能")
	_check("退出后战斗操作闸门解除（不再处于只读查看）", not bool(battle.intents._inspect_only_active()))
	# ⑨ 进入前技能面板已打开 → 进入显示占位空态 → 点单位刷新 → 再点按钮退出恢复打开状态/当前角色内容
	await _click_control(hud.character_skill_toggle)
	await _frames(3)
	_check("先正常打开技能面板（open=%s / 标题=%s）" % [str(hud.is_character_skill_open()), panel.title_text()],
		hud.is_character_skill_open() and not panel.is_read_only() and panel.title_text() == "角色技能")
	await _click_control(inspect_btn)
	await _frames(3)
	_check("带着打开的技能面板进入查看模式：立刻切为只读占位空态（标题=%s / 空态=%s）" % [
		panel.title_text(), panel.empty_text()],
		battle.is_inspect_mode_active() and hud.is_character_skill_open() and panel.is_read_only()
		and panel.title_text() == "查看单位" and panel.empty_text().contains("尚未选择查看单位"))
	await driver._click_world(dummy_cell)
	await _frames(3)
	_check("查看模式中点击假人 → 占位空态刷新为假人的空态（含单位名）",
		panel.is_read_only() and panel.title_text().contains(battle.scenario.name_of(101))
		and panel.empty_text() == "该单位没有可查看的技能")
	await _click_control(inspect_btn)
	await _frames(4)
	_check("再次点击「查看单位」按钮退出：技能面板恢复打开且回到当前角色正常内容（open=%s / read_only=%s / 标题=%s）" % [
		str(hud.is_character_skill_open()), str(panel.is_read_only()), panel.title_text()],
		not battle.is_inspect_mode_active() and hud.is_character_skill_open()
		and not panel.is_read_only() and panel.title_text() == "角色技能"
		and panel.visible_entries().size() >= 1)
	_check("退出后右侧 INFO 仍恢复为进入前关闭状态", not hud.is_info_panel_visible())
	# ⑩ 退出后恢复正常操作：真实点击当前行动者仍走正常选择（不是查看分支）
	await _click_control(hud.character_skill_toggle)
	await _frames(2)
	var sel_before_after: int = battle.selection.selected_unit_id
	await driver._click_world(battle.grid.get_cell_of(1))
	await _frames(3)
	_check("退出查看后真实点击车尔尼恢复走正常选择（选中 u%d，不再只读查看）" % battle.selection.selected_unit_id,
		not battle.is_inspect_mode_active() and battle.selection.selected_unit_id == 1
		and battle.inspect_mode.inspected_unit_id() == -1)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(3)
