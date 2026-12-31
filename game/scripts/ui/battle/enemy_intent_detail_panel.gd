class_name EnemyIntentDetailPanel
extends Control
## 2026-12-31：敌人定位与意图详情浮框（表现层，只读）。
## 入口：点击敌人血条右侧的白色三角按钮展开；再次点击同一按钮收起（不再悬停自动弹出）。
## 外观：复用台词框同款半透明花边框（dialogue.chat_frame）+ BattleGlass 动态模糊；可拖动并固定在拖到的位置。
## 数据来源：EnemyIntentPresenter.intent_of(unit_id) 的大回合开始快照；全部文案不含点号与竖线。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const ACCENT: Color = Color(0.98, 0.83, 0.30, 1.0)
const PANEL_WIDTH: float = 360.0
const SCREEN_MARGIN: float = 12.0
const FRAME_MARGIN_X: float = 26.0
const FRAME_MARGIN_Y: float = 22.0
const FRAME_KEY: String = "dialogue.chat_frame"

var _host: Node = null
var _presenter: EnemyIntentPresenter = null
var _unit_id: int = -1
var _pinned: bool = false
var _score_expanded: bool = false
var _dragging: bool = false
var _user_positioned: bool = false
var _frame: NinePatchRect = null
var _margin: MarginContainer = null
var _content: VBoxContainer = null
var _glass_backdrop: ColorRect = null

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
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	size = Vector2(PANEL_WIDTH, 180.0)
	_build_ui()


func _chat_frame_texture() -> Texture2D:
	return BattleStyleClass.chat_frame_texture()


func _chat_frame_slice() -> Dictionary:
	return BattleStyleClass.chat_frame_slice()


func _build_ui() -> void:
	# 复用台词框半透明花边框（九宫格）+ BattleGlass 动态模糊；不自造新边框。
	_glass_backdrop = BattleGlassClass.attach(self,
		BattleStyleClass.dynamic_glass_border_texture(FRAME_KEY), null, "card",
		BattleStyleClass.dynamic_glass_overrides(FRAME_KEY, "card",
			{"rect_inset_px": 12.0, "rect_radius_px": 22.0}))
	if _glass_backdrop == null:
		push_warning("EnemyIntentDetailPanel: 花边框玻璃背景创建失败（保留九宫格花边与文字）")
	_frame = NinePatchRect.new()
	_frame.name = "FlowerFrame"
	_frame.texture = _chat_frame_texture()
	var slice: Dictionary = _chat_frame_slice()
	_frame.patch_margin_left = int(float(slice.get("left", 0.0)))
	_frame.patch_margin_right = int(float(slice.get("right", 0.0)))
	_frame.patch_margin_top = int(float(slice.get("top", 0.0)))
	_frame.patch_margin_bottom = int(float(slice.get("bottom", 0.0)))
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	_margin = MarginContainer.new()
	_margin.name = "Margin"
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", int(FRAME_MARGIN_X))
	_margin.add_theme_constant_override("margin_right", int(FRAME_MARGIN_X))
	_margin.add_theme_constant_override("margin_top", int(FRAME_MARGIN_Y))
	_margin.add_theme_constant_override("margin_bottom", int(FRAME_MARGIN_Y))
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("separation", 6)
	_margin.add_child(_content)
	title_label = _label("敌人定位", ACCENT, 14, true)
	_content.add_child(title_label)
	role_label = _label("", BattleStyleClass.glass_text_color(), 13, true)
	_content.add_child(role_label)
	next_label = _label("", BattleStyleClass.glass_text_color(), 13, true)
	_content.add_child(next_label)
	reason_label = _label("", BattleStyleClass.glass_text_secondary(), 12, true)
	_content.add_child(reason_label)
	collab_label = _label("", BattleStyleClass.glass_text_secondary(), 12, true)
	_content.add_child(collab_label)
	empty_label = _label("暂无意图预告", BattleStyleClass.glass_text_secondary(), 12, false)
	_content.add_child(empty_label)
	score_label = _label("", BattleStyleClass.glass_text_color(), 13, false)
	_content.add_child(score_label)
	score_toggle = Button.new()
	score_toggle.name = "ScoreToggle"
	score_toggle.text = "展开评分明细"
	score_toggle.focus_mode = Control.FOCUS_NONE
	score_toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	score_toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	score_toggle.add_theme_font_size_override("font_size", 12)
	score_toggle.add_theme_color_override("font_color", ACCENT)
	score_toggle.pressed.connect(toggle_score_expanded)
	_content.add_child(score_toggle)
	score_items_box = VBoxContainer.new()
	score_items_box.name = "ScoreItems"
	score_items_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_items_box.add_theme_constant_override("separation", 2)
	score_items_box.visible = false
	_content.add_child(score_items_box)
	commitment_label = _label("", BattleStyleClass.glass_text_secondary(), 12, true)
	_content.add_child(commitment_label)


func _label(text: String, color: Color, font_size: int = 13, wrap: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = Explainer.sanitize_for_ui(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func setup(host: Node, presenter: EnemyIntentPresenter) -> void:
	_host = host
	_presenter = presenter


func current_unit_id() -> int:
	return _unit_id if visible else -1


func is_pinned() -> bool:
	return _pinned


func is_score_expanded() -> bool:
	return _score_expanded


func is_dragging() -> bool:
	return _dragging


func is_user_positioned() -> bool:
	return _user_positioned


func reset_position_memory() -> void:
	_user_positioned = false


func _unit_name(uid: int) -> String:
	if uid < 0:
		return "无"
	var nm: String = ""
	if _host != null and _host.get("scenario") != null and _host.scenario.has_method("name_of"):
		nm = str(_host.scenario.name_of(uid))
	if nm.is_empty():
		return "单位 u%d" % uid
	return Explainer.sanitize_for_ui(nm)


func _unit_label(uid: int) -> String:
	if uid < 0:
		return "无"
	return "%s (u%d)" % [_unit_name(uid), uid]


func _locate_text(uid: int) -> String:
	var name_text: String = _unit_name(uid)
	var cell: Vector2i = Vector2i(-1, -1)
	if _host != null and _host.get("grid") != null:
		var g: GridState = _host.grid as GridState
		if g != null and g.has_unit(uid):
			cell = g.get_cell_of(uid)
	var pos_text: String = "位置 (%d,%d)" % [cell.x, cell.y] if cell.x >= 0 else "位置未知"
	return "敌人定位：%s（u%d）  %s" % [name_text, uid, pos_text]


func show_for_unit(unit_id: int, pinned: bool = true, anchor_rect: Rect2 = Rect2()) -> void:
	if _presenter == null:
		return
	var same_unit: bool = visible and _unit_id == unit_id
	_unit_id = unit_id
	_pinned = pinned
	if not same_unit:
		_score_expanded = false
	title_label.text = Explainer.sanitize_for_ui(_locate_text(unit_id))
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
		_clear_score_items()
		visible = true
		_fit_size()
		if anchor_rect.size.x > 0.0 and anchor_rect.size.y > 0.0:
			place_near(anchor_rect)
		else:
			_clamp_to_screen()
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
	_clear_score_items()
	for raw_item: Variant in items:
		var it: Dictionary = raw_item as Dictionary
		var line: String = "%s %s" % [str(it.get("label", "")), str(it.get("value_text", ""))]
		score_items_box.add_child(_label(line, BattleStyleClass.glass_text_secondary(), 12, false))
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
	_fit_size()
	if anchor_rect.size.x > 0.0 and anchor_rect.size.y > 0.0:
		place_near(anchor_rect)
	else:
		_clamp_to_screen()


func refresh_current() -> void:
	if not visible or _unit_id < 0:
		return
	show_for_unit(_unit_id, true)


func _clear_score_items() -> void:
	for child: Node in score_items_box.get_children():
		score_items_box.remove_child(child)
		child.queue_free()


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
	_fit_size()


## 首次展开时放在三角按钮右侧；用户拖动过以后位置固定（只做屏幕内夹取）。
func place_near(button_rect: Rect2) -> void:
	if _user_positioned:
		_clamp_to_screen()
		return
	var vp: Vector2 = _viewport_size()
	var x: float = button_rect.end.x + 10.0
	var y: float = button_rect.get_center().y - size.y * 0.30
	position = Vector2(
		clampf(x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp.x - size.x - SCREEN_MARGIN)),
		clampf(y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp.y - size.y - SCREEN_MARGIN)))


func apply_drag_delta(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	position += delta
	_user_positioned = true
	_clamp_to_screen()


func _viewport_size() -> Vector2:
	if is_inside_tree():
		var vp: Vector2 = get_viewport_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			return vp
	return Vector2(1920.0, 1080.0)


func _clamp_to_screen() -> void:
	var vp: Vector2 = _viewport_size()
	position.x = clampf(position.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp.x - size.x - SCREEN_MARGIN))
	position.y = clampf(position.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, vp.y - size.y - SCREEN_MARGIN))


func _fit_size() -> void:
	size.x = PANEL_WIDTH
	_apply_fit_size.call_deferred()


func _apply_fit_size() -> void:
	if not visible:
		return
	var need_h: float = 0.0
	if _margin != null:
		need_h = _margin.get_combined_minimum_size().y
	size.y = maxf(120.0, ceilf(need_h))
	_clamp_to_screen()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_dragging = true
			accept_event()


func _input(event: InputEvent) -> void:
	if not _dragging:
		return
	if event is InputEventMouseMotion:
		apply_drag_delta((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_dragging = false


func hide_panel() -> void:
	if not visible and _unit_id < 0:
		return
	visible = false
	_unit_id = -1
	_pinned = false
	_score_expanded = false
	_dragging = false
