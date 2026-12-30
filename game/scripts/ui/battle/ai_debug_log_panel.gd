class_name AiDebugLogPanel
extends PanelContainer
signal closed
## P4.2：可开关的 AI 决策日志调试面板（表现层，只读；默认隐藏）。
## 读取 BattleScenario.ai_decision_log 环形缓冲（core/ai），不写日志、不改战斗状态。
## 每条摘要可点击展开评分明细（默认收起）；全部文案不含点号与竖线。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const ACCENT: Color = Color(0.98, 0.83, 0.30, 1.0)

var _host: Node = null
var _tick: int = 0
var _last_signature: String = ""

var title_label: Label = null
var close_button: Button = null
var empty_label: Label = null
var list_box: VBoxContainer = null
var scroll: ScrollContainer = null
## 每行：{seq:int, entry:Dictionary, toggle:Button, detail:VBoxContainer}
var rows: Array = []


func _init() -> void:
	name = "AiDebugLogPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _make_style())
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -452.0
	offset_right = -24.0
	offset_top = 96.0
	offset_bottom = 596.0
	_build_ui()


func _make_style() -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.11, 0.17, 0.96)
	sb.border_color = Color(0.76, 0.87, 0.95, 0.82)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _label(text: String, color: Color, size: int = 12) -> Label:
	var label: Label = Label.new()
	label.text = Explainer.sanitize_for_ui(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var outer: VBoxContainer = VBoxContainer.new()
	outer.name = "Outer"
	outer.add_theme_constant_override("separation", 6)
	margin.add_child(outer)
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(header)
	title_label = _label("AI 决策日志", ACCENT, 15)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "关闭"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.add_theme_font_size_override("font_size", 12)
	close_button.add_theme_color_override("font_color", BattleStyleClass.glass_text_color())
	close_button.pressed.connect(_on_close_pressed)
	header.add_child(close_button)
	empty_label = _label("暂无 AI 决策记录", BattleStyleClass.glass_text_secondary(), 12)
	outer.add_child(empty_label)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 380.0)
	outer.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.name = "List"
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(list_box)


func setup(host: Node) -> void:
	_host = host


func _on_close_pressed() -> void:
	hide_panel()
	closed.emit()


func _log() -> AiDecisionLog:
	if _host == null:
		return null
	if _host.get("scenario") == null:
		return null
	return _host.scenario.ai_decision_log as AiDecisionLog


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		hide_panel()
	else:
		show_panel()


func show_panel() -> void:
	visible = true
	_last_signature = ""
	refresh()


func hide_panel() -> void:
	visible = false


func tick() -> void:
	_tick += 1
	if visible and _tick % 15 == 0:
		refresh()


func refresh() -> void:
	if not visible:
		return
	var log: AiDecisionLog = _log()
	var entries: Array = []
	if log != null:
		entries = log.entries()
		entries.reverse()
	var top_seq: int = 0
	if not entries.is_empty():
		top_seq = int((entries[0] as Dictionary).get("seq", 0))
	var signature: String = "%d:%d" % [entries.size(), top_seq]
	if signature == _last_signature:
		return
	_last_signature = signature
	_rebuild(entries)


func _rebuild(entries: Array) -> void:
	for child: Node in list_box.get_children():
		list_box.remove_child(child)
		child.queue_free()
	rows.clear()
	empty_label.visible = entries.is_empty()
	for raw: Variant in entries:
		var e: Dictionary = raw as Dictionary
		var row_box: VBoxContainer = VBoxContainer.new()
		row_box.name = "Entry%d" % int(e.get("seq", 0))
		row_box.add_theme_constant_override("separation", 2)
		list_box.add_child(row_box)
		var toggle: Button = Button.new()
		toggle.name = "Toggle"
		toggle.focus_mode = Control.FOCUS_NONE
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
		toggle.mouse_filter = Control.MOUSE_FILTER_STOP
		toggle.add_theme_font_size_override("font_size", 12)
		toggle.add_theme_color_override("font_color", BattleStyleClass.glass_text_color())
		toggle.text = _summary(e)
		toggle.toggle_mode = true
		row_box.add_child(toggle)
		var detail: VBoxContainer = VBoxContainer.new()
		detail.name = "Detail"
		detail.visible = false
		detail.add_theme_constant_override("separation", 2)
		row_box.add_child(detail)
		var reason_t: String = Explainer.reason_text_from_code(str(e.get("reason_code", "")), str(e.get("reason", "")))
		if not reason_t.is_empty():
			detail.add_child(_label("原因：" + reason_t, BattleStyleClass.glass_text_secondary(), 12))
		for raw_item: Variant in (e.get("score_items", []) as Array):
			var it: Dictionary = raw_item as Dictionary
			detail.add_child(_label("%s %s" % [str(it.get("label", "")), str(it.get("value_text", ""))], BattleStyleClass.glass_text_secondary(), 12))
		var kept: Dictionary = e.get("commitment_kept", {}) as Dictionary
		var kept_parts: PackedStringArray = PackedStringArray()
		if bool(kept.get("target", false)):
			kept_parts.append("保持目标")
		if bool(kept.get("position", false)):
			kept_parts.append("保持站位")
		if bool(kept.get("plan", false)):
			kept_parts.append("保持计划")
		if not kept_parts.is_empty():
			detail.add_child(_label("承诺：" + "、".join(kept_parts), BattleStyleClass.glass_text_secondary(), 12))
		var row_info: Dictionary = {"seq": int(e.get("seq", 0)), "entry": e, "toggle": toggle, "detail": detail}
		toggle.toggled.connect(func(pressed: bool) -> void:
			detail.visible = pressed)
		rows.append(row_info)


func _summary(e: Dictionary) -> String:
	var role_id: String = str(e.get("role_id", ""))
	var dir_id: String = str(e.get("directive_id", ""))
	var role_disp: String = Explainer.role_display_name(role_id)
	var dir_disp: String = Explainer.directive_display_name(dir_id)
	var role_part: String = role_disp if not role_disp.is_empty() else "未知"
	var dir_part: String = dir_disp if not dir_disp.is_empty() else "无"
	var target_id: int = int(e.get("target_unit_id", -1))
	var target_part: String = (" 目标 u%d" % target_id) if target_id >= 0 else ""
	return Explainer.sanitize_for_ui("第%d回合 u%d %s %s %s%s 评分 %.1f" % [
		int(e.get("round", 0)), int(e.get("unit_id", -1)), role_part, dir_part,
		_action_zh(str(e.get("action", ""))), target_part, float(e.get("score", 0.0))])


func _action_zh(action: String) -> String:
	match action:
		"ATTACK": return "开火"
		"COMBO": return "连击"
		"MOVE": return "移动"
		"OVERWATCH": return "监视"
		"RELOAD": return "换弹"
		"HEAL": return "治疗"
		"OPEN_DOOR": return "开门"
		"CROUCH": return "蹲伏"
		"END_TURN": return "结束回合"
		"SKILL_AIM": return "技能"
		"SKILL_DEFENSE": return "技能"
		"SKILL_BURN": return "技能"
		"SKILL_AREA": return "技能"
		"SKILL_BASH": return "技能"
		"SKILL_ROCKET": return "技能"
		"SKILL_SHIELD": return "技能"
		"SKILL_CONTROL": return "技能"
		"SKILL_STORM": return "技能"
		"SKILL_MELEE_BURST": return "技能"
		"SKILL_ALLY_BUFF": return "技能"
		"SKILL_SUMMON": return "技能"
	return action


## 测试辅助：展开第 index 行（按当前展示顺序，0 = 最新）。
func toggle_row(index: int) -> void:
	if index < 0 or index >= rows.size():
		return
	var info: Dictionary = rows[index] as Dictionary
	var toggle: Button = info.get("toggle", null) as Button
	if toggle != null:
		toggle.button_pressed = not toggle.button_pressed
