extends SceneTree
## 欠账清零：P4 可读性验收证据（多编队真实场景：炮兵被护卫、护卫、集火；角色切换、目标死亡口径、preview 对 submit_one 直接对拍）。
## 运行：godot --headless --path game -s res://tests/test_ai_p4_evidence.gd

const SCENE_PATH: String = "res://scenes/tests/battle_p4_readability_ui.tscn"
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

var _checks: int = 0
var _failures: int = 0
var _scene = null
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== P4 可读性验收证据（多编队 + 口径 + 对拍） ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeightsClass.load_from()
	await _open_scene()
	if _scene != null:
		await _test_multi_formation_snapshots_and_detail()
		await _test_target_death_semantics()
		await _test_role_switch_after_hvt_death()
	_test_preview_vs_submit_normal()
	_test_preview_vs_submit_fixed_cycle()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	if _scene != null:
		_scene.queue_free()
		await _frames(2)
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _has_forbidden(text: String) -> bool:
	return text.contains("·") or text.contains("|")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _open_scene() -> void:
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	root.add_child(_scene)
	await _frames(8)
	if _scene.session == null:
		_check("多编队真实场景成功建立战斗会话", false)
		_scene = null
		return
	_scene.session.set_victory_enabled(false)
	if not _scene.session.is_over():
		await _scene._advance_until_player_turn()
	await _frames(6)
	_scene._refresh_enemy_intent_icons()
	await _frames(4)
	_scene._ensure_intent_detail_panel()
	_scene._ensure_ai_debug_panel()


func _snap(uid: int) -> Dictionary:
	return _scene.intent_presenter.intent_of(uid)


func _has_intent_button(uid: int) -> bool:
	var view: UnitView = _scene.unit_views.views.get(uid, null)
	return view != null and is_instance_valid(view) and view.has_intent_button()


func _has_overhead_badge(uid: int) -> bool:
	var view: UnitView = _scene.unit_views.views.get(uid, null)
	return view != null and is_instance_valid(view) and view.get_node_or_null("IntentBadge") != null


func _panel_text() -> String:
	var p = _scene.enemy_intent_detail
	if p == null:
		return ""
	var parts: Array[String] = [
		str(p.title_label.text), str(p.role_label.text), str(p.next_label.text),
		str(p.reason_label.text), str(p.collab_label.text), str(p.score_label.text),
		str(p.score_toggle.text), str(p.commitment_label.text),
	]
	for child: Node in p.score_items_box.get_children():
		if child is Label:
			parts.append(str((child as Label).text))
		elif child is Button:
			parts.append(str((child as Button).text))
	return "  ".join(parts)


func _show_detail(uid: int) -> void:
	var panel: EnemyIntentDetailPanel = _scene.enemy_intent_detail
	if panel == null or not panel.visible or panel.current_unit_id() != uid:
		_scene.toggle_enemy_intent_panel(uid)
	await _frames(2)


func _test_multi_formation_snapshots_and_detail() -> void:
	var s3: Dictionary = _snap(3)
	var s6: Dictionary = _snap(6)
	_check("炮兵 u3：真实快照角色=炮兵、被护卫 HVT、短标签「炮兵 被护卫」",
		str(s3.get("role_id", "")) == "artillery" and bool(s3.get("is_protected_hvt", false)) 		and str(s3.get("short_label", "")) == "炮兵 被护卫" and str(s3.get("role_display", "")) == "炮兵")
	_check("护卫 u6：真实快照角色=护卫、保护者、保护炮兵 u3、短标签「护卫」",
		str(s6.get("role_id", "")) == "protector" and bool(s6.get("is_protector", false)) 		and (s6.get("protect_target_ids", []) as Array).has(3) and str(s6.get("short_label", "")) == "护卫")
	var role_set: Dictionary = {}
	var labels: Dictionary = {}
	var button_ok: bool = true
	var badge_left: bool = false
	var forbidden_bad: bool = false
	var enemy_count: int = 0
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		enemy_count += 1
		var snap: Dictionary = _snap(unit.unit_id)
		if snap.is_empty():
			button_ok = false
			continue
		var role_id: String = str(snap.get("role_id", ""))
		role_set[role_id] = true
		labels[str(snap.get("short_label", ""))] = true
		if not _has_intent_button(unit.unit_id):
			button_ok = false
		if _has_overhead_badge(unit.unit_id):
			badge_left = true
		for text: String in [str(snap.get("short_label", "")), str(snap.get("action_text", "")), str(snap.get("role_display", "")), str(snap.get("directive_display", "")), str(snap.get("reason_text", ""))]:
			if _has_forbidden(text):
				forbidden_bad = true
	_check("六个真实敌人全部有快照、血条右侧三角按钮存在且旧头顶标签已移除", enemy_count == 6 and button_ok and not badge_left)
	_check("多编队出现 ≥5 种真实角色（含炮兵/护卫/锚点/先锋/火力支援）",
		role_set.has("artillery") and role_set.has("protector") and role_set.has("anchor") and role_set.has("vanguard") and role_set.has("fire_support"))
	_check("多编队同时出现「炮兵 被护卫」与「护卫」标签", labels.has("炮兵 被护卫") and labels.has("护卫"))
	_check("多编队快照与短标签无点号竖线", not forbidden_bad)
	# 悬停/固定炮兵详情：评分明细默认收起→展开→收起
	await _show_detail(3)
	var p = _scene.enemy_intent_detail
	var text3: String = _panel_text()
	_check("炮兵详情显示角色与指令（角色：炮兵  指令：护送）", text3.contains("角色：炮兵") and text3.contains("指令：护送"))
	_check("炮兵详情显示「状态：正被护卫」与集火目标", text3.contains("状态：正被护卫") and text3.contains("集火目标：") and text3.contains("阿廖莎"))
	_check("炮兵详情评分行存在且评分明细默认收起", p.score_label.text.begins_with("评分：") and p.score_toggle.text == "展开评分明细" and not p.is_score_expanded())
	p.toggle_score_expanded()
	await _frames(2)
	var items_text: String = _panel_text()
	var expected_item_labels: int = 0
	for item: Variant in (s3.get("score_items", []) as Array):
		var label: String = str((item as Dictionary).get("label", ""))
		if not label.is_empty() and items_text.contains(label):
			expected_item_labels += 1
	_check("炮兵详情展开评分明细：显示展开态与评分项", p.is_score_expanded() and p.score_toggle.text == "收起评分明细" and p.score_items_box.visible and p.score_items_box.get_child_count() > 0 and expected_item_labels > 0)
	p.toggle_score_expanded()
	await _frames(2)
	_check("炮兵详情再次收起评分明细", not p.is_score_expanded() and p.score_toggle.text == "展开评分明细")
	# 护卫详情：护卫对象
	await _show_detail(6)
	var text6: String = _panel_text()
	_check("护卫详情显示角色=护卫与护卫对象（u3）", text6.contains("角色：护卫") and text6.contains("指令：护送") and text6.contains("护卫对象：") and text6.contains("u3"))
	_check("详情面板所有文案无点号竖线", not _has_forbidden(_panel_text()))
	_check("护卫三角按钮存在且无旧头顶标签（快照短标签仍为「护卫」）", _has_intent_button(6) and not _has_overhead_badge(6) and str(s6.get("short_label", "")) == "护卫")


func _test_target_death_semantics() -> void:
	var before: Dictionary = _snap(3)
	_check("前置：炮兵当前集火目标为玩家 u2", int(before.get("focus_target_id", -1)) == 2)
	var target: UnitState = _scene.scenario.unit_by_id(2)
	target.force_death()
	_check("前置：集火目标玩家 u2 已阵亡（force_death 模拟玩家阵亡）", target.is_dead() and not target.is_active())
	await _frames(3)
	await _show_detail(3)
	var frozen: Dictionary = _snap(3)
	var frozen_text: String = _panel_text()
	_check("玩家回合内目标阵亡：炮兵快照保持大回合开始值（仍指向 u2）且按钮仍在",
		int(frozen.get("focus_target_id", -1)) == 2 and str(frozen.get("short_label", "")) == str(before.get("short_label", "")) and _has_intent_button(3) and not _has_overhead_badge(3))
	_check("玩家回合内目标阵亡：详情文本仍显示原集火目标（阿廖莎）", frozen_text.contains("集火目标：") and frozen_text.contains("阿廖莎"))
	_scene._refresh_enemy_intent_icons()
	await _frames(4)
	var refreshed: Dictionary = _snap(3)
	var new_focus: int = int(refreshed.get("focus_target_id", -2))
	await _show_detail(3)
	var refreshed_text: String = _panel_text()
	_check("下一回合/重算入口刷新后：炮兵集火目标不再指向已阵亡 u2（实际 %d）" % new_focus, not refreshed.is_empty() and new_focus != 2 and new_focus in [-1, 1])
	_check("刷新后详情文本不再显示已阵亡目标（阿廖莎）且保留有效集火文本", not refreshed_text.contains("阿廖莎") and (new_focus < 0 or refreshed_text.contains("集火目标：") and refreshed_text.contains("马克西姆")))
	_check("刷新后炮兵快照与三角按钮存在且无旧头顶标签", not refreshed.is_empty() and _has_intent_button(3) and not _has_overhead_badge(3))


func _test_role_switch_after_hvt_death() -> void:
	var before6: Dictionary = _snap(6)
	_check("前置：u6 当前角色为护卫", str(before6.get("role_id", "")) == "protector" and bool(before6.get("is_protector", false)))
	var hvt: UnitState = _scene.scenario.unit_by_id(3)
	hvt.force_death()
	_check("前置：HVT 炮兵 u3 已阵亡", hvt.is_dead() and not hvt.is_active())
	# 真实死亡事件路径：BattlePresenter 收到死亡事件后调用 host._clear_enemy_intent_icon(unit_id)
	_scene._clear_enemy_intent_icon(3)
	_scene._refresh_enemy_intent_icons()
	await _frames(4)
	var after6: Dictionary = _snap(6)
	var after3: Dictionary = _snap(3)
	_check("HVT 阵亡后重算：u6 不再担任护卫（role=%s，short_label=%s）" % [str(after6.get("role_id", "")), str(after6.get("short_label", ""))],
		not after6.is_empty() and str(after6.get("role_id", "")) != "protector" and not bool(after6.get("is_protector", false)))
	_check("HVT 阵亡后重算：u6 短标签随新角色更新且三角按钮仍在", not after6.is_empty() and str(after6.get("short_label", "")) != "护卫" and _has_intent_button(6) and not _has_overhead_badge(6))
	_check("HVT 阵亡后重算：u3 快照清空且按钮与浮框关闭", after3.is_empty() and not _has_intent_button(3) and not _has_overhead_badge(3))
	var attacker: UnitState = _scene.scenario.unit_by_id(6)
	if not after6.is_empty():
		await _show_detail(6)
		var txt: String = _panel_text()
		_check("角色切换后详情显示新角色并保留有效文本", txt.contains("角色：" + str(after6.get("role_display", ""))) and txt.contains("指令：") and not _has_forbidden(txt))


func _advance_to_enemy_current(session: BattleSession) -> UnitState:
	for step: int in 60:
		var state: int = session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			return null
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			return null
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		return actor
	return null


func _make_ai_case(enemies: Array, players: Array, size: Vector2i = Vector2i(24, 18)) -> Dictionary:
	var units: Array = []
	for i: int in enemies.size():
		units.append({"unit_id": i + 1, "config": enemies[i], "side": "ENEMY", "cell": [10 + i, 9]})
	for i: int in players.size():
		units.append({"unit_id": 10 + i, "config": players[i], "side": "PLAYER", "cell": [13, 9 + i],
			"level1_override": {"HP": 999}})
	var s: BattleScenario = BattleScenario.from_dict({"id": "p4_preview_submit", "grid_size": [size.x, size.y], "seed": 3, "units": units}, _balance, _weapons)
	if s == null or s.has_errors():
		return {}
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	return {"session": session, "scenario": s, "driver": driver, "pathfinder": s.make_pathfinder()}


func _compare_decisions(previewed: AiDecision, submitted: AiDecision) -> bool:
	if previewed == null or submitted == null:
		return false
	return previewed.kind == submitted.kind and previewed.target_unit_id == submitted.target_unit_id 		and previewed.dest_cell == submitted.dest_cell and previewed.skill_id == submitted.skill_id 		and previewed.role_id == submitted.role_id and previewed.directive_id == submitted.directive_id 		and previewed.reason_code == submitted.reason_code and previewed.planned_action == submitted.planned_action 		and is_equal_approx(previewed.score, submitted.score)


func _test_preview_vs_submit_normal() -> void:
	var made: Dictionary = _make_ai_case(["fatui_line_infantry"], ["maxim"])
	_check("preview/submit 对拍（普通敌人）夹具装配", not made.is_empty())
	if made.is_empty():
		return
	var session: BattleSession = made["session"]
	var s: BattleScenario = made["scenario"]
	var driver: AiDriver = made["driver"]
	var pf: BattlePathfinder = made["pathfinder"]
	var actor: UnitState = _advance_to_enemy_current(session)
	_check("preview/submit 对拍（普通敌人）推进到敌方当前回合", actor != null and actor.side == UnitState.Side.ENEMY)
	if actor == null:
		return
	var before_log: int = s.ai_decision_log.size()
	var before_ap: int = actor.get_ap()
	var before_cell: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var built: Dictionary = driver.preview_decision(session, s, actor, pf)
	var previewed: AiDecision = built.get("decision", null) as AiDecision
	_check("preview_decision 成功且不写日志/不改 AP/位置",
		bool(built.get("ok", false)) and previewed != null and s.ai_decision_log.size() == before_log 		and actor.get_ap() == before_ap and s.grid.get_cell_of(actor.unit_id) == before_cell)
	_check("preview_decision 返回角色/指令（%s/%s）" % [previewed.role_id if previewed != null else "?", previewed.directive_id if previewed != null else "?"],
		previewed != null and not previewed.role_id.is_empty() and not previewed.directive_id.is_empty())
	var submitted: AiDecision = driver.submit_one(session, s, pf)
	_check("同状态 preview 与 submit_one 决策逐字段一致（kind=%d target=%d role=%s dir=%s skill=%s）" % [
		submitted.kind if submitted != null else -1, submitted.target_unit_id if submitted != null else -1,
		submitted.role_id if submitted != null else "?", submitted.directive_id if submitted != null else "?",
		submitted.skill_id if submitted != null else "?"], _compare_decisions(previewed, submitted))
	_check("submit_one 实际把本次决策写入日志", s.ai_decision_log.size() == before_log + 1)


func _test_preview_vs_submit_fixed_cycle() -> void:
	var made: Dictionary = _make_ai_case(["fatui_meteorology"], ["vodyanitsa"])
	_check("preview/submit 对拍（BOSS 固定循环）夹具装配", not made.is_empty())
	if made.is_empty():
		return
	var session: BattleSession = made["session"]
	var s: BattleScenario = made["scenario"]
	var driver: AiDriver = made["driver"]
	var pf: BattlePathfinder = made["pathfinder"]
	var actor: UnitState = _advance_to_enemy_current(session)
	_check("preview/submit 对拍（固定循环）推进到敌方当前回合", actor != null and actor.side == UnitState.Side.ENEMY)
	if actor == null:
		return
	actor.action_cycle = ["fatui_meteorology_fire_support"]
	actor.action_cycle_cursor = 0
	actor.set_ap(_balance.ap_max)
	var before_log: int = s.ai_decision_log.size()
	var before_cursor: int = actor.action_cycle_cursor
	var built: Dictionary = driver.preview_decision(session, s, actor, pf)
	var previewed: AiDecision = built.get("decision", null) as AiDecision
	_check("固定循环预览走 SKILL_AREA 且不推进游标/不写日志",
		bool(built.get("ok", false)) and bool(built.get("cycle_decision", false)) and previewed != null 		and previewed.kind == AiDecision.Kind.SKILL_AREA and previewed.skill_id == "fatui_meteorology_fire_support" 		and actor.action_cycle_cursor == before_cursor and s.ai_decision_log.size() == before_log)
	var submitted: AiDecision = driver.submit_one(session, s, pf)
	_check("固定循环 preview 与 submit_one 决策逐字段一致", _compare_decisions(previewed, submitted) and submitted != null and submitted.kind == AiDecision.Kind.SKILL_AREA)
	_check("固定循环提交成功后游标推进（preview 不推进、submit 推进）", actor.action_cycle_cursor == before_cursor + 1 and s.ai_decision_log.size() == before_log + 1)
