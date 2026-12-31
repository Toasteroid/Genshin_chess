extends SceneTree
## 2026-12-31 真实场景守卫：意图快照、血条右侧三角按钮与可拖动花边浮框（不再头顶金色标签/悬停弹出）、评分明细折叠展开、可开关 AI 调试日志面板。
## 运行：godot --headless --path game -s res://tests/test_ai_intent_ui.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== P4.2 意图预告与 UI 真实场景守卫 ===")
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(8)
	for i: int in 3:
		_scene.story_runner.skip_chapter()
		await _frames(2)
	_scene._story_battle_start()
	await _frames(8)
	await _scene._advance_until_player_turn()
	await _frames(4)
	_scene._refresh_enemy_intent_icons()
	await _frames(4)
	_scene._ensure_intent_detail_panel()
	await _test_snapshots_and_buttons()
	await _test_detail_button_toggle_drag()
	await _test_debug_panel()
	await _test_no_snapshot_state()
	await _test_no_forbidden_texts()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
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


func _first_snapshot_enemy() -> int:
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		var snap: Dictionary = _scene.intent_presenter.intent_of(unit.unit_id)
		if not snap.is_empty() and not (snap.get("score_items", []) as Array).is_empty():
			return unit.unit_id
	return -1


func _test_snapshots_and_buttons() -> void:
	var count: int = 0
	var missing_fields: Array[int] = []
	var icon_mismatch: Array[int] = []
	var button_bad: Array[int] = []
	var badge_left: Array[int] = []
	var bad_text: Array[int] = []
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active() or unit.is_scripted_idle():
			continue
		count += 1
		var snap: Dictionary = _scene.intent_presenter.intent_of(unit.unit_id)
		if snap.is_empty() or str(snap.get("role_display", "")).is_empty() or str(snap.get("directive_display", "")).is_empty() \
				or str(snap.get("action_text", "")).is_empty() or str(snap.get("short_label", "")).is_empty() \
				or str(snap.get("reason_text", "")).is_empty():
			missing_fields.append(unit.unit_id)
			continue
		if _scene.intent_presenter.text_of(unit.unit_id) != str(snap.get("short_label", "")):
			bad_text.append(unit.unit_id)
		for s: String in [str(snap.get("short_label", "")), str(snap.get("action_text", "")), str(snap.get("reason_text", "")), str(snap.get("role_display", "")), str(snap.get("directive_display", "")), str(snap.get("directive_id", ""))]:
			if _has_forbidden(s):
				bad_text.append(unit.unit_id)
		var view: UnitView = _scene.unit_views.views.get(unit.unit_id, null)
		if view != null:
			if view.intent_icon != StringName(str(snap.get("icon", ""))):
				icon_mismatch.append(unit.unit_id)
			if not view.has_intent_button():
				button_bad.append(unit.unit_id)
			var rect: Rect2 = view.intent_button_rect(view._bar_offset_y())
			var bar_w: float = view.hp_bar_width()
			if rect.size.x <= 0.0 or rect.position.x <= bar_w * 0.5:
				button_bad.append(unit.unit_id)
			if view.get_node_or_null("IntentBadge") != null or view.has_method("intent_badge_label"):
				badge_left.append(unit.unit_id)
	_check("真实场景存在可行动的敌人快照（%d 个）" % count, count > 0)
	_check("所有敌人快照含角色/指令/中文动作/短标签/原因（缺 %s）" % str(missing_fields), missing_fields.is_empty())
	_check("快照图标与视图图标一致（不一致 %s）" % str(icon_mismatch), icon_mismatch.is_empty())
	_check("每个敌人血条右侧显示三角按钮（异常 %s）" % str(button_bad), button_bad.is_empty())
	_check("旧头顶金色短标签已彻底移除（残留 %s）" % str(badge_left), badge_left.is_empty())
	_check("快照文案不含点号与竖线（异常 %s）" % str(bad_text), bad_text.is_empty())
	_check("UI 按钮 AI 日志已建且默认关闭", _scene.hud.ai_log_button != null and _scene.hud.ai_log_button.text == "AI 日志" and _scene.ai_debug_panel == null)
	# 快照在玩家回合内保持不重算
	var before: String = JSON.stringify(_scene.intent_presenter.intents)
	_scene.intent_presenter.tick()
	await _frames(40)
	_scene.intent_presenter.tick()
	_scene._refresh_enemy_intent_icons()
	var after: String = JSON.stringify(_scene.intent_presenter.intents)
	_check("玩家回合内快照保持不变（含 tick 与刷新调用）", before == after and not after.is_empty() and before.contains("short_label"))


func _click_enemy_button(uid: int) -> bool:
	var screen_rect: Rect2 = _scene.enemy_intent_button_screen_rect(uid)
	if screen_rect.size.x <= 0.0 or screen_rect.size.y <= 0.0:
		return false
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = screen_rect.get_center()
	_scene._unhandled_input(ev)
	return true


func _second_snapshot_enemy(exclude_uid: int) -> int:
	for unit: UnitState in _scene.scenario.units:
		if unit.unit_id == exclude_uid or unit.side != UnitState.Side.ENEMY or not unit.is_active() or unit.is_scripted_idle():
			continue
		if not _scene.intent_presenter.intent_of(unit.unit_id).is_empty():
			return unit.unit_id
	return -1


func _dismiss_story_dialogue() -> void:
	var guard: int = 0
	while _scene.story_host != null and _scene.story_host.blocks_input() and guard < 30:
		_scene.story_view.advance()
		await _frames(2)
		guard += 1


func _test_detail_button_toggle_drag() -> void:
	var uid: int = _first_snapshot_enemy()
	await _dismiss_story_dialogue()
	_check("找到可测试详情的敌人（u%d）" % uid, uid >= 0)
	if uid < 0:
		return
	var panel: EnemyIntentDetailPanel = _scene.enemy_intent_detail
	var view: UnitView = _scene.unit_views.view_of(uid)
	_check("初始面板隐藏、三角按钮向右（收起）", panel != null and not panel.visible and view != null and view.has_intent_button() and not view.intent_panel_open)
	# 悬停不再自动弹窗（用户 2026-12-31 口径：取消悬停自动弹出）
	var cell: Vector2i = _scene.scenario.grid.get_cell_of(uid)
	_scene.selection.set_hover(cell)
	await _frames(5)
	_check("悬停敌人不再自动弹出意图块", not panel.visible)
	# 真实入口：点击血条右侧三角按钮 → 展开
	_check("能取到三角按钮的屏幕坐标", await _click_enemy_button(uid))
	await _frames(3)
	_check("点击三角按钮展开意图浮框（可见=%s，当前 u%d）" % [str(panel.visible), panel.current_unit_id()],
		panel.visible and panel.current_unit_id() == uid and panel.is_pinned() and view.intent_panel_open)
	_check("浮框复用半透明花边框 + BattleGlass（FlowerFrame=%s，玻璃=%s）" % [str(panel.get_node_or_null("FlowerFrame") != null), str(panel.get_node_or_null("BattleGlassBackdrop") != null)],
		panel.get_node_or_null("FlowerFrame") is NinePatchRect and panel.get_node_or_null("BattleGlassBackdrop") is ColorRect)
	var locate_text: String = panel.title_label.text
	_check("金色定位行含「敌人定位」、单位名与坐标（%s）" % locate_text,
		locate_text.contains("敌人定位：") and locate_text.contains("u%d" % uid) and locate_text.contains("位置 (") and not _has_forbidden(locate_text))
	var snap: Dictionary = _scene.intent_presenter.intent_of(uid)
	_check("详情角色/指令行含中文名（%s）" % panel.role_label.text,
		panel.role_label.text.contains(str(snap.get("role_display", ""))) and panel.role_label.text.contains(str(snap.get("directive_display", ""))) and panel.role_label.text.contains("角色：") and panel.role_label.text.contains("指令："))
	_check("详情下一步行含动作与目标/落点（%s）" % panel.next_label.text,
		panel.next_label.text.begins_with("下一步：") and panel.next_label.text.contains(str(snap.get("action_text", ""))))
	_check("评分行含评分值且明细默认收起（%s，展开=%s）" % [panel.score_label.text, str(panel.is_score_expanded())],
		panel.score_label.text.begins_with("评分：") and not panel.is_score_expanded() and panel.score_toggle.visible and panel.score_toggle.text == "展开评分明细" and not panel.score_items_box.visible)
	panel.score_toggle.pressed.emit()
	await _frames(1)
	var item_texts: Array[String] = []
	for child: Node in panel.score_items_box.get_children():
		if child is Label:
			item_texts.append((child as Label).text)
	_check("点击展开后评分明细可见且有中文得分项（%d 项）" % item_texts.size(),
		panel.is_score_expanded() and panel.score_items_box.visible and panel.score_toggle.text == "收起评分明细" and not item_texts.is_empty() and not _has_forbidden(" ".join(item_texts)))
	panel.score_toggle.pressed.emit()
	await _frames(1)
	_check("再次点击收起评分明细", not panel.is_score_expanded() and not panel.score_items_box.visible and panel.score_toggle.text == "展开评分明细")
	# 拖动：位置移动并记住
	var before_pos: Vector2 = panel.position
	panel.apply_drag_delta(Vector2(86.0, 42.0))
	await _frames(2)
	var dragged_pos: Vector2 = panel.position
	_check("浮框可拖动并记住位置（%s → %s）" % [str(before_pos), str(dragged_pos)],
		panel.is_user_positioned() and dragged_pos.distance_to(before_pos) > 10.0)
	# 再次点击同一三角按钮 → 收起，按钮恢复向右
	_check("再次点击同一按钮", await _click_enemy_button(uid))
	await _frames(2)
	_check("再次点击后浮框隐藏、三角按钮恢复收起", not panel.visible and not view.intent_panel_open)
	# 再次展开保留拖动后的位置
	_check("重新展开同一敌人", await _click_enemy_button(uid))
	await _frames(2)
	_check("重新展开后浮框保持在拖动后的位置（误差 %.2f）" % panel.position.distance_to(dragged_pos),
		panel.visible and panel.current_unit_id() == uid and panel.position.distance_to(dragged_pos) <= 2.0)
	# 点另一个敌人的三角按钮：切换内容并同步箭头方向
	var uid2: int = _second_snapshot_enemy(uid)
	if uid2 >= 0:
		var view2: UnitView = _scene.unit_views.view_of(uid2)
		_check("可点击另一个敌人的三角按钮", await _click_enemy_button(uid2))
		await _frames(2)
		_check("切换敌人：旧箭头收起、新箭头展开、内容切换（u%d）" % uid2,
			panel.visible and panel.current_unit_id() == uid2 and not view.intent_panel_open and view2 != null and view2.intent_panel_open and panel.title_label.text.contains("u%d" % uid2))
		_check("再点新敌人按钮收起", await _click_enemy_button(uid2))
		await _frames(2)
		_check("新敌人浮框隐藏且箭头恢复", not panel.visible and view2 != null and not view2.intent_panel_open)
	# 查看单位模式：不再自动弹窗；三角按钮仍可点
	if _scene.inspect_mode != null:
		_scene.inspect_mode.enter()
		_scene.inspect_mode_inspect_cell(cell)
		await _frames(3)
		_check("查看单位模式选中敌人不再自动弹窗", not panel.visible)
		await _click_enemy_button(uid)
		await _frames(2)
		_check("查看单位模式下点击三角按钮仍可展开", panel.visible and panel.current_unit_id() == uid)
		_scene.inspect_mode.exit()
		await _frames(2)
		_check("退出查看模式后浮框保持（只能由按钮收起）", panel.visible)
		await _click_enemy_button(uid)
		await _frames(1)
		_check("退出后按钮收起", not panel.visible)
	_scene.selection.set_hover(Vector2i(-1, -1))

func _test_debug_panel() -> void:
	# 先清空日志验证空态，再走真实 AiDriver 日志入口写入一条再打开面板
	_scene.scenario.ai_decision_log.clear()
	_scene.hud.ai_log_button.pressed.emit()
	await _frames(2)
	_scene._ensure_ai_debug_panel()
	await _frames(2)
	var panel: AiDebugLogPanel = _scene.ai_debug_panel
	_check("点击 AI 日志按钮打开调试面板且按钮按下", panel != null and panel.visible and _scene.hud.ai_log_button.button_pressed)
	_check("空日志显示空态文案（%s）" % panel.empty_label.text, panel.empty_label.visible and panel.empty_label.text == "暂无 AI 决策记录" and panel.rows.is_empty())
	panel.close_button.pressed.emit()
	await _frames(2)
	_check("关闭按钮隐藏面板并同步按钮弹起", not panel.visible and not _scene.hud.ai_log_button.button_pressed)
	# 写入真实日志：用真实敌人单位与带元数据的决策
	var uid: int = _first_snapshot_enemy()
	var enemy: UnitState = _scene.scenario.unit_by_id(uid)
	var d: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	d.target_unit_id = 1
	d.score = 33.1
	d.breakdown = {"dpr": 11.0, "fire": 25.0, "target_focus": 6.0}
	d.role_id = "artillery"
	d.directive_id = "HOLD"
	Explainer.enrich(d, "artillery", "HOLD")
	_scene.ai_source.driver._log_ai_decision(_scene.session, _scene.scenario, enemy, d)
	_check("AiDriver 真实入口写入场景日志（%d 条）" % _scene.scenario.ai_decision_log.size(), _scene.scenario.ai_decision_log.size() == 1)
	_scene.hud.ai_log_button.pressed.emit()
	await _frames(2)
	panel.show_panel()
	await _frames(2)
	_check("打开面板后展示日志条目（行数=%d）" % panel.rows.size(), panel.visible and panel.rows.size() == 1 and not panel.empty_label.visible)
	if panel.rows.is_empty():
		return
	var row: Dictionary = panel.rows[0] as Dictionary
	var toggle_btn: Button = row.get("toggle", null) as Button
	var detail_box: VBoxContainer = row.get("detail", null) as VBoxContainer
	_check("日志摘要为中文可读（%s）" % toggle_btn.text,
		toggle_btn.text.contains("第") and toggle_btn.text.contains("回合") and toggle_btn.text.contains("炮兵") and toggle_btn.text.contains("固守") and toggle_btn.text.contains("开火") and toggle_btn.text.contains("评分") and not _has_forbidden(toggle_btn.text))
	_check("日志评分明细默认收起", not detail_box.visible)
	panel.toggle_row(0)
	await _frames(1)
	var detail_texts: PackedStringArray = PackedStringArray()
	for ch: Node in detail_box.get_children():
		if ch is Label:
			detail_texts.append((ch as Label).text)
	_check("点击日志行展开评分明细（%d 行）" % detail_texts.size(),
		detail_box.visible and detail_texts.size() >= 2 and " ".join(detail_texts).contains("开火奖励 +25.0") and not _has_forbidden(" ".join(detail_texts)))
	panel.toggle_row(0)
	await _frames(1)
	_check("再次点击日志行收起明细", not detail_box.visible)
	panel.close_button.pressed.emit()
	await _frames(2)
	_check("日志面板关闭后按钮弹起", not panel.visible and not _scene.hud.ai_log_button.button_pressed)


func _test_no_snapshot_state() -> void:
	var uid: int = _first_snapshot_enemy()
	if uid < 0:
		return
	var panel: EnemyIntentDetailPanel = _scene.enemy_intent_detail
	var holder: Dictionary = _scene.intent_presenter.intents.duplicate(true)
	_check("前置：点击按钮打开意图浮框", await _click_enemy_button(uid))
	await _frames(2)
	# 直接清空快照并刷新内容：保留定位，意图显示空态
	_scene.intent_presenter.intents.erase(uid)
	panel.show_for_unit(uid, true)
	await _frames(2)
	_check("敌人无快照时详情显示暂无意图预告（%s）" % panel.empty_label.text, panel.visible and panel.empty_label.visible and panel.empty_label.text == "暂无意图预告" and panel.title_label.text.contains("敌人定位："))
	# 恢复快照
	_scene.intent_presenter.intents = holder
	for u: UnitState in _scene.scenario.units:
		if u.side != UnitState.Side.ENEMY or not u.is_active():
			continue
		var snap: Dictionary = holder.get(u.unit_id, {}) as Dictionary
		if snap.is_empty():
			continue
		_scene.intent_presenter.icons[u.unit_id] = StringName(str(snap.get("icon", "other")))
		_scene.unit_views.set_intent_icon(u.unit_id, StringName(str(snap.get("icon", "other"))))
		_scene._clear_enemy_intent_icon(uid)
		await _frames(1)
		_check("清空意图快照会收起浮框并清除三角按钮状态", not panel.visible)
		break
	_scene.selection.set_hover(Vector2i(-1, -1))


func _test_no_forbidden_texts() -> void:
	var texts: Array[String] = []
	var panel: EnemyIntentDetailPanel = _scene.enemy_intent_detail
	var uid: int = _first_snapshot_enemy()
	if uid >= 0:
		panel.show_for_unit(uid, false)
		panel.toggle_score_expanded()
	await _frames(1)
	for node: Node in _descendants(panel):
		if node is Label:
			texts.append((node as Label).text)
		elif node is Button:
			texts.append((node as Button).text)
	var dbg: AiDebugLogPanel = _scene.ai_debug_panel
	if dbg != null:
		for node2: Node in _descendants(dbg):
			if node2 is Label:
				texts.append((node2 as Label).text)
			elif node2 is Button:
				texts.append((node2 as Button).text)
	var bad: Array[String] = []
	for t: String in texts:
		if _has_forbidden(t):
			bad.append(t)
	_check("详情与调试面板可见/隐藏文本均不含点号与竖线（共 %d 条，异常 %s）" % [texts.size(), str(bad)], bad.is_empty())


func _descendants(node: Node) -> Array:
	var out: Array = []
	if node == null:
		return out
	for child: Node in node.get_children():
		out.append(child)
		out.append_array(_descendants(child))
	return out