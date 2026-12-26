class_name CodexDossier
extends Control
## 图鉴右侧卷宗：正面矩形 U62 框、名字/数值、技能条与展开抽屉、框内竖向滚动条。
## 选中单位与展开状态由本组件在接收到的单位数据上维护；页面只负责选择单位。

signal skill_toggle_requested(skill_id: String)

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const CodexSkillRowClass = preload("res://scripts/ui/codex_skill_row.gd")
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SANS_FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"

const FRAME_SIZE: Vector2 = Vector2(685.7143, 750.0)
const CONTENT_POS: Vector2 = Vector2(62.857, 68.0)
const CONTENT_SIZE: Vector2 = Vector2(560.0, 620.0)
const HEADER_INSET_X: float = 48.0
const HEADER_INSET_TOP: float = 8.0
const ROW_WIDTH: float = 560.0
const SCROLLBAR_POS: Vector2 = Vector2(618.0, 106.0)
const SCROLLBAR_SIZE: Vector2 = Vector2(24.0, 562.0)

var _summary: Dictionary = {}
var _use_enemy_skill_icon: bool = false
var _expanded_skill_id: String = ""
var _serif: Font = null
var _sans: Font = null
var _frame: TextureRect = null
var _scroll: ScrollContainer = null
var _content: VBoxContainer = null
var _scroll_bar: VScrollBar = null
var _rows: Dictionary = {}
var _name_label: Label = null
var _no_skill_label: Label = null
var _syncing_scroll: bool = false


func _init() -> void:
	_serif = load(SERIF_FONT_PATH) as Font
	_sans = load(SANS_FONT_PATH) as Font
	custom_minimum_size = FRAME_SIZE
	size = FRAME_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if _frame != null:
		return
	_frame = _texture_rect(self, UiStyleClass.ui_texture("kit.codex_dossier"),
		Vector2.ZERO, FRAME_SIZE)
	_frame.name = "DossierFrame"
	_scroll = ScrollContainer.new()
	_scroll.name = "DossierScroll"
	_scroll.position = CONTENT_POS
	_scroll.size = CONTENT_SIZE
	_scroll.custom_minimum_size = CONTENT_SIZE
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "DossierContent"
	_content.custom_minimum_size.x = ROW_WIDTH
	_content.add_theme_constant_override("separation", 2)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_content)
	_scroll_bar = VScrollBar.new()
	_scroll_bar.name = "DossierScrollBar"
	_scroll_bar.position = SCROLLBAR_POS
	_scroll_bar.size = SCROLLBAR_SIZE
	_scroll_bar.custom_minimum_size = SCROLLBAR_SIZE
	_scroll_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scroll_bar)
	call_deferred("_style_scrollbar_and_connect")


func set_unit(summary: Dictionary, expanded_skill_id: String = "") -> void:
	_summary = summary
	var codex_block: Dictionary = summary.get("codex", {}) as Dictionary
	_use_enemy_skill_icon = str(codex_block.get("tab", "")) == "enemies"
	_expanded_skill_id = expanded_skill_id
	if _content == null:
		_ready()
	_rebuild()
	_scroll.scroll_vertical = 0
	call_deferred("_refresh_scroll_metrics")
	call_deferred("_ensure_expanded_visible")


func expanded_skill_id() -> String:
	return _expanded_skill_id


func frame_node() -> TextureRect:
	return _frame


func scroll_node() -> ScrollContainer:
	return _scroll


func scroll_bar_node() -> VScrollBar:
	return _scroll_bar


func content_node() -> VBoxContainer:
	return _content


func header_name_label() -> Label:
	return _name_label


func no_skill_label() -> Label:
	return _no_skill_label


func skill_rows() -> Array[Control]:
	var out: Array[Control] = []
	for child: Node in _content.get_children():
		if child is CodexSkillRowClass:
			out.append(child as Control)
	return out


func skill_row(skill_id: String) -> Control:
	return _rows.get(skill_id, null) as Control


func drawer_for(skill_id: String) -> Control:
	var row: CodexSkillRow = _rows.get(skill_id, null) as CodexSkillRow
	return row.drawer_node() if row != null else null


func _rebuild() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_rows.clear()
	_name_label = null
	_no_skill_label = null
	_build_header_group()
	_build_skills()


func _build_header_group() -> void:
	var header_margin: MarginContainer = MarginContainer.new()
	header_margin.name = "DossierHeaderMargin"
	header_margin.add_theme_constant_override("margin_left", int(HEADER_INSET_X))
	header_margin.add_theme_constant_override("margin_right", int(HEADER_INSET_X))
	header_margin.add_theme_constant_override("margin_top", int(HEADER_INSET_TOP))
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(header_margin)
	var header_group: VBoxContainer = VBoxContainer.new()
	header_group.name = "DossierHeaderGroup"
	header_group.add_theme_constant_override("separation", 4)
	header_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_child(header_group)
	_build_header(header_group)
	_build_stats(header_group)
	var divider: TextureRect = TextureRect.new()
	divider.name = "DossierDivider"
	divider.texture = UiStyleClass.ui_texture("kit.divider")
	divider.custom_minimum_size = Vector2(ROW_WIDTH - HEADER_INSET_X * 2.0, 12.0)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_group.add_child(divider)


func _build_header(parent: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "DossierHeader"
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(header)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(names)
	_name_label = _label_in_container(names, str(_summary.get("display_name", _summary.get("name", ""))),
		34, UiStyleClass.KIT_INK, true)
	_name_label.name = "DossierName"
	_name_label.custom_minimum_size.y = 44.0
	_label_in_container(names, _spaced(str(_summary.get("name_en", ""))), 9, UiStyleClass.KIT_INK_DIM)
	_label_in_container(names, str(_summary.get("pressure", "")), 12, UiStyleClass.GEO_ACCENT)
	var element: String = str(_summary.get("element", ""))
	if not element.is_empty():
		var pill: PanelContainer = UiStyleClass.kit_pill(
			UiStyleClass.element_name(element), Color.WHITE, UiStyleClass.element_icon_key(element),
			UiStyleClass.element_color(element))
		pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		header.add_child(pill)


func _build_stats(parent: VBoxContainer) -> void:
	var stats: GridContainer = GridContainer.new()
	stats.name = "DossierStats"
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 12)
	stats.add_theme_constant_override("v_separation", 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stats)
	var level1: Dictionary = _summary.get("level1", {}) as Dictionary
	var level2: Dictionary = _summary.get("level2", {}) as Dictionary
	var entries: Array = [
		["kit.icon.stat_hp", "HP", _number_text(level1.get("HP", ""))],
		["kit.icon.stat_speed", "SPEED", _number_text(level1.get("SPEED", ""))],
		["kit.icon.stat_shoot", "SHOOT", _number_text(level1.get("SHOOT", ""))],
		["kit.icon.stat_strike", "STRIKE", _number_text(level1.get("STRIKE", ""))],
		["kit.icon.stat_will", "WILL", _number_text(level1.get("WILL", ""))],
		["kit.icon.stat_motive", "MOTIVE", _number_text(level1.get("MOTIVE", ""))],
		["kit.icon.stat_def", "DEF", _number_text(level2.get("DEF", ""))],
	]
	for entry: Array in entries:
		stats.add_child(_stat_cell(str(entry[0]), str(entry[1]), str(entry[2])))


func _build_skills() -> void:
	var skills: Array = _summary.get("skills", []) as Array
	if skills.is_empty():
		var empty_holder: Control = Control.new()
		empty_holder.name = "NoSkillHolder"
		empty_holder.custom_minimum_size = Vector2(ROW_WIDTH, 300.0)
		empty_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(empty_holder)
		_no_skill_label = _label_in_container(empty_holder, "NO SKILL", 18,
			UiStyleClass.KIT_INK_DIM, true)
		_no_skill_label.name = "NoSkillLabel"
		_no_skill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_no_skill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_no_skill_label.position = Vector2(0.0, 124.0)
		_no_skill_label.size = Vector2(ROW_WIDTH, 40.0)
		return
	for raw_skill: Variant in skills:
		if not (raw_skill is Dictionary):
			continue
		var skill: Dictionary = raw_skill as Dictionary
		var skill_id: String = str(skill.get("id", ""))
		var row: CodexSkillRow = CodexSkillRowClass.new()
		row.setup(skill, skill_id == _expanded_skill_id, _use_enemy_skill_icon)
		row.toggle_requested.connect(_on_row_toggle_requested)
		_content.add_child(row)
		_rows[skill_id] = row


func _on_row_toggle_requested(skill_id: String) -> void:
	if _expanded_skill_id == skill_id:
		_expanded_skill_id = ""
	else:
		_expanded_skill_id = skill_id
	_rebuild()
	call_deferred("_refresh_scroll_metrics")
	call_deferred("_ensure_expanded_visible")
	skill_toggle_requested.emit(_expanded_skill_id)


func _style_scrollbar_and_connect() -> void:
	if _scroll_bar == null:
		return
	_scroll_bar.custom_minimum_size = SCROLLBAR_SIZE
	_scroll_bar.add_theme_stylebox_override("scroll", UiStyleClass.kit_scroll_track_style())
	_scroll_bar.add_theme_stylebox_override("scroll_focus", UiStyleClass.kit_scroll_track_style())
	_scroll_bar.add_theme_stylebox_override("grabber", UiStyleClass.kit_scroll_grabber_style("normal"))
	_scroll_bar.add_theme_stylebox_override("grabber_highlight", UiStyleClass.kit_scroll_grabber_style("hover"))
	_scroll_bar.add_theme_stylebox_override("grabber_pressed", UiStyleClass.kit_scroll_grabber_style("pressed"))
	_scroll_bar.value_changed.connect(_on_scrollbar_value_changed)
	var inner: VScrollBar = _scroll.get_v_scroll_bar()
	if inner != null:
		inner.value_changed.connect(_on_inner_scroll_value_changed)


func _refresh_scroll_metrics() -> void:
	if _scroll_bar == null or _scroll == null or _content == null:
		return
	var content_height: float = maxf(_content.get_combined_minimum_size().y, _scroll.size.y)
	_syncing_scroll = true
	_scroll_bar.min_value = 0.0
	_scroll_bar.max_value = content_height
	_scroll_bar.page = _scroll.size.y
	_scroll_bar.value = clampf(float(_scroll.scroll_vertical), 0.0, maxf(0.0, content_height - _scroll.size.y))
	_syncing_scroll = false


func _on_scrollbar_value_changed(value: float) -> void:
	if _syncing_scroll:
		return
	_syncing_scroll = true
	_scroll.scroll_vertical = int(value)
	_syncing_scroll = false


func _on_inner_scroll_value_changed(value: float) -> void:
	if _syncing_scroll:
		return
	_syncing_scroll = true
	_scroll_bar.value = value
	_syncing_scroll = false


func _ensure_expanded_visible() -> void:
	if _expanded_skill_id.is_empty() or _scroll == null:
		return
	var row: Control = _rows.get(_expanded_skill_id, null) as Control
	if row != null:
		_scroll.ensure_control_visible(row)


func _stat_cell(icon_key: String, caption: String, value: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture(icon_key)
	icon.custom_minimum_size = Vector2(15.0, 15.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = UiStyleClass.KIT_INK_DIM
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", -4)
	row.add_child(texts)
	_label_in_container(texts, caption, 9, UiStyleClass.KIT_INK_DIM)
	_label_in_container(texts, value, 16, UiStyleClass.KIT_INK)
	return row


func _number_text(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		var number: float = value as float
		if is_equal_approx(number, roundf(number)):
			return str(int(roundf(number)))
		return str(number)
	return str(value)


func _spaced(text: String) -> String:
	var out: String = ""
	for index: int in text.length():
		if index > 0:
			out += " "
		out += text[index]
	return out


func _texture_rect(parent: Control, texture: Texture2D, pos: Vector2, target_size: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.position = pos
	rect.size = target_size
	return rect


func _label_in_container(parent: Control, text: String, font_size: int, color: Color,
		serif: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = _serif if serif else _sans
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
