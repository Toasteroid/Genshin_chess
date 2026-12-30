class_name EnemyIntentDetailPanel
extends PanelContainer
## P4.2：敌人定位与意图详情面板（表现层，只读；悬停或查看选中敌人时显示）。
## 数据来源：EnemyIntentPresenter.intent_of(unit_id) 的大回合开始快照；
## 玩家回合内不重算。评分明细默认收起，点击按钮展开。全部文案不含点号与竖线。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const ACCENT: Color = Color(0.98, 0.83, 0.30, 1.0)

var _host: Node = null
var _presenter: EnemyIntentPresenter = null
var _unit_id: int = -1
var _pinned: bool = false
var _score_expanded: bool = false

var title_label: Label = null
var role_label: Label = null
var next_label: Label = null
var reason_label: Label = null
var collab_label: Label = null
var score_label: Label = null
var score_toggle: Button = null
var score_items_box: VBoxContainer = null
var commitment_label: Label = null
var empty_label: Label = null


func _init() -> void:
	name = "EnemyIntentDetail"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _make_style())
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -424.0
	offset_right = -24.0
	offset_top = 96.0
	offset_bottom = 200.0
	_build_ui()


func _make_style() -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.13, 0.20, 0.94)
	sb.border_color = Color(0.76, 0.87, 0.95, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _label(text: String, color: Color, size: int = 13) -> Label:
	var label: Label = Label.new()
	label.text = Explainer.sanitize_for_ui(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Content"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	title_label = _label("敌方意图", ACCENT, 15)
	box.add_child(title_label)
	role_label = _label("", BattleStyleClass.glass_text_color())
	box.add_child(role_label)
	next_label = _label("", BattleStyleClass.glass_text_color())
	box.add_child(next_label)
	reason_label = _label("", BattleStyleClass.glass_text_secondary(), 12)
	box.add_child(reason_label)
	collab_label = _label("", BattleStyleClass.glass_text_secondary(), 12)
	box.add_child(collab_label)
	empty_label = _label("暂无意图预告", BattleStyleClass.glass_text_secondary(), 12)
	box.add_child(empty_label)
	score_label = _label("", BattleStyleClass.glass_text_color())
	box.add_child(score_label)
	score_toggle = Button.new()
	score_toggle.name = "ScoreToggle"
	score_toggle.text = "展开评分明细"
	score_toggle.focus_mode = Control.FOCUS_NONE
	score_toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	score_toggle.add_theme_font_size_override("font_size", 12)
	score_toggle.add_theme_color_override("font_color", ACCENT)
	score_toggle.pressed.connect(toggle_score_expanded)
	box.add_child(score_toggle)
	score_items_box = VBoxContainer.new()
	score_items_box.name = "ScoreItems"
	score_items_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_items_box.add_theme_constant_override("separation", 2)
	score_items_box.visible = false
	box.add_child(score_items_box)
	commitment_label = _label("", BattleStyleClass.glass_text_secondary(), 12)
	box.add_child(commitment_label)


func setup(host: Node, presenter: EnemyIntentPresenter) -> void:
	_host = host
	_presenter = presenter


func current_unit_id() -> int:
	return _unit_id if visible else -1


func is_pinned() -> bool:
	return _pinned


func is_score_expanded() -> bool:
	return _score_expanded


func _unit_label(uid: int) -> String:
	if uid < 0:
		return "无"
	var nm: String = ""
	if _host != null and _host.get("scenario") != null and _host.scenario.has_method("name_of"):
		nm = str(_host.scenario.name_of(uid))
	if nm.is_empty():
		return "单位 u%d" % uid
	return "%s (u%d)" % [Explainer.sanitize_for_ui(nm), uid]


func show_for_unit(unit_id: int, pinned: bool = false) -> void:
	if _presenter == null:
		return
	var same_unit: bool = visible and _unit_id == unit_id
	_unit_id = unit_id
	_pinned = pinned
	if not same_unit:
		_score_expanded = false
	var snap: Dictionary = _presenter.intent_of(unit_id)
	if snap.is_empty():
		role_label.text = ""
		next_label.text = ""
		reason_label.text = ""
		collab_label.text = ""
		score_label.text = ""
		commitment_label.text = ""
		empty_label.visible = true
		score_toggle.visible = false
		score_items_box.visible = false
		for ch: Node in score_items_box.get_children():
			score_items_box.remove_child(ch)
			ch.queue_free()
		visible = true
		_fit_height()
		return
	empty_label.visible = false
	score_toggle.visible = true
	var role_disp: String = str(snap.get("role_display", ""))
	var dir_disp: String = str(snap.get("directive_display", ""))
	role_label.text = Explainer.sanitize_for_ui("角色：%s  指令：%s" % [role_disp if not role_disp.is_empty() else "未知", dir_disp if not dir_disp.is_empty() else "无"])
	var next_text: String = "下一步：" + str(snap.get("action_text", ""))
	var target_id: int = int(snap.get("target_unit_id", -1))
	if target_id >= 0:
		next_text += "  目标：" + _unit_label(target_id)
	next_label.text = Explainer.sanitize_for_ui(next_text)
	var reason_text: String = str(snap.get("reason_text", ""))
	reason_label.text = Explainer.sanitize_for_ui(("原因：" + reason_text) if not reason_text.is_empty() else "")
	reason_label.visible = not reason_text.is_empty()
	var collab_parts: PackedStringArray = PackedStringArray()
	var protect_ids: Array = snap.get("protect_target_ids", []) as Array
	if bool(snap.get("is_protector", false)):
		var names: PackedStringArray = PackedStringArray()
		for raw_id: Variant in protect_ids:
			names.append(_unit_label(int(raw_id)))
		if not names.is_empty():
			collab_parts.append("护卫对象：" + "、".join(names))
	elif bool(snap.get("is_protected_hvt", false)):
		collab_parts.append("状态：正被护卫")
	var focus_id: int = int(snap.get("focus_target_id", -1))
	if focus_id >= 0:
		var focus_text: String = "集火目标：" + _unit_label(focus_id)
		if bool(snap.get("is_focus_target", false)):
			focus_text += "（本次集中攻击）"
		if bool(snap.get("is_focus_attacker", false)):
			focus_text += "（参与集火）"
		collab_parts.append(focus_text)
	collab_label.text = Explainer.sanitize_for_ui("  ".join(collab_parts))
	collab_label.visible = not collab_parts.is_empty()
	score_label.text = "评分：%.1f" % float(snap.get("score", 0.0))
	var items: Array = snap.get("score_items", []) as Array
	score_toggle.visible = not items.is_empty()
	for child: Node in score_items_box.get_children():
		score_items_box.remove_child(child)
		child.queue_free()
	for raw_item: Variant in items:
		var it: Dictionary = raw_item as Dictionary
		var line: String = "%s %s" % [str(it.get("label", "")), str(it.get("value_text", ""))]
		score_items_box.add_child(_label(line, BattleStyleClass.glass_text_secondary(), 12))
	score_items_box.visible = _score_expanded and not items.is_empty()
	score_toggle.text = "收起评分明细" if _score_expanded else "展开评分明细"
	var kept: Dictionary = snap.get("commitment_kept", {}) as Dictionary
	var kept_parts: PackedStringArray = PackedStringArray()
	if bool(kept.get("target", false)):
		kept_parts.append("保持目标")
	if bool(kept.get("position", false)):
		kept_parts.append("保持站位")
	if bool(kept.get("plan", false)):
		kept_parts.append("保持计划")
	commitment_label.text = Explainer.sanitize_for_ui(("承诺：" + "、".join(kept_parts)) if not kept_parts.is_empty() else "")
	commitment_label.visible = not kept_parts.is_empty()
	visible = true
	_fit_height()


func toggle_score_expanded() -> void:
	if _presenter == null or _unit_id < 0:
		return
	var snap: Dictionary = _presenter.intent_of(_unit_id)
	var items: Array = snap.get("score_items", []) as Array
	if items.is_empty():
		return
	_score_expanded = not _score_expanded
	score_items_box.visible = _score_expanded
	score_toggle.text = "收起评分明细" if _score_expanded else "展开评分明细"
	_fit_height()


func _fit_height() -> void:
	_apply_fit_height.call_deferred()


func _apply_fit_height() -> void:
	if not visible:
		return
	offset_bottom = offset_top + maxf(60.0, get_combined_minimum_size().y)


func hide_panel() -> void:
	if not visible and _unit_id < 0:
		return
	visible = false
	_unit_id = -1
	_pinned = false
	_score_expanded = false
