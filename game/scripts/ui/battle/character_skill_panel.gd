class_name CharacterSkillPanel
extends Panel
## 左下角角色技能面板：只显示当前单位的角色技能（名称/AP/CD/描述）。
## 点技能图标只发 skill_pressed；能不能放由 BattleIntents 用实时状态判定（A-45）。

signal skill_pressed(id: StringName)

const ROW_MIN_WIDTH: float = 360.0
const ICON_SIZE: float = 46.0

var _rows: Dictionary = {}
var _buttons: Dictionary = {}
var _entries: Array[SkillCatalog.Entry] = []
var _body: VBoxContainer = null
var _title: Label = null
var _hint: Label = null


func _ready() -> void:
	_build_shell()


func _build_shell() -> void:
	if _body != null:
		return
	add_theme_stylebox_override("panel", _panel_style())
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	_title = Label.new()
	_title.text = "角色技能"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	root.add_child(_title)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.65, 0.75))
	root.add_child(_hint)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)


func refresh(actor: UnitState, entries: Array[SkillCatalog.Entry],
		main_weapon: WeaponState, side_weapon: WeaponState,
		allies: Array = [], door_adjacent: bool = false, door_open: bool = false) -> void:
	_build_shell()
	_entries = entries.duplicate()
	_rows.clear()
	_buttons.clear()
	for child: Node in _body.get_children():
		child.queue_free()
	_title.text = "角色技能"
	if actor == null:
		_hint.text = "没有可操作单位"
		return
	_hint.text = "当前单位 · %d 个技能" % _entries.size()
	if _entries.is_empty():
		var empty: Label = Label.new()
		empty.text = "该角色没有角色技能"
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Color(0.65, 0.70, 0.78))
		_body.add_child(empty)
		return
	for entry: SkillCatalog.Entry in _entries:
		var row: PanelContainer = _build_row(entry, actor, main_weapon, side_weapon,
			allies, door_adjacent, door_open)
		_body.add_child(row)
		_rows[entry.id] = row


func _build_row(entry: SkillCatalog.Entry, actor: UnitState,
		main_weapon: WeaponState, side_weapon: WeaponState,
		allies: Array, door_adjacent: bool, door_open: bool) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.add_theme_stylebox_override("panel", _row_style())
	row.custom_minimum_size = Vector2(ROW_MIN_WIDTH, 0)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)

	var icon_button: Button = Button.new()
	icon_button.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if ResourceLoader.exists(entry.icon_path):
		icon_button.icon = load(entry.icon_path)
		icon_button.expand_icon = true
	icon_button.tooltip_text = entry.label
	icon_button.pressed.connect(func() -> void: skill_pressed.emit(entry.id))
	h.add_child(icon_button)
	_buttons[entry.id] = icon_button

	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	h.add_child(text)
	var name_label: Label = Label.new()
	name_label.text = entry.label
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0))
	text.add_child(name_label)
	var skill: CharacterSkill = entry.character_skill
	var meta: Label = Label.new()
	var meta_text: String = ""
	if skill != null:
		meta_text = "AP %d · CD %d" % [skill.ap_cost, skill.cd]
	meta.add_theme_font_size_override("font_size", 11)
	meta.add_theme_color_override("font_color", Color(0.60, 0.72, 0.85))
	text.add_child(meta)
	var is_passive: bool = entry.kind == &"passive"
	var state: Dictionary = {"enabled": false, "reason": ""}
	if is_passive:
		# 被动技能只展示、不可点击（用户 2026-12-05：帕拉萨提三个技能都是 passive，
		# 面板原来只列主动技能 -> 点开角色面板「什么都没有」）
		meta_text = "被动"
		icon_button.disabled = true
		icon_button.focus_mode = Control.FOCUS_NONE
		if skill != null:
			icon_button.tooltip_text = "%s（被动）\n%s" % [entry.label, skill.description]
	else:
		state = SkillCatalog.availability_of(
			entry, actor, main_weapon, side_weapon, allies, door_adjacent, door_open)
	var enabled: bool = bool(state.get("enabled", false))
	var reason: String = str(state.get("reason", ""))
	if not reason.is_empty():
		meta.text = "%s · %s" % [meta_text, reason]
	else:
		meta.text = meta_text
	if not enabled and not is_passive:
		icon_button.modulate = Color(1, 1, 1, 0.38)
		name_label.modulate = Color(1, 1, 1, 0.62)
	var desc: Label = Label.new()
	desc.text = skill.description if skill != null else ""
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(280.0, 0)
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
	text.add_child(desc)
	if skill != null and not skill.quote.is_empty():
		desc.tooltip_text = skill.quote
	return row


func entry_of(id: StringName) -> SkillCatalog.Entry:
	for entry: SkillCatalog.Entry in _entries:
		if entry.id == id:
			return entry
	return null


func row_of(id: StringName) -> PanelContainer:
	return _rows.get(id, null)


func button_of(id: StringName) -> Button:
	return _buttons.get(id, null)


func visible_entries() -> Array[SkillCatalog.Entry]:
	return _entries.duplicate()


func _panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.11, 0.94)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.border_color = Color(0.20, 0.42, 0.68, 0.9)
	style.set_border_width_all(1)
	return style


func _row_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.16, 0.88)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style
