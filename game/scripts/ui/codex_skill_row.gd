class_name CodexSkillRow
extends VBoxContainer
## 图鉴技能条：U63 正面矩形条框 + 左侧图标 + 中部名称/标签/描述 + 右侧展开按钮。
## 展开后的完整描述与长简介/台词在同宽详情抽屉里；箭头位于条框垂直中心。

signal toggle_requested(skill_id: String)

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SANS_FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"

const ROW_WIDTH: float = 560.0
const ROW_HEIGHT: float = 140.0
const ICON_FRAME_POS: Vector2 = Vector2(50.0, 44.0)
const ICON_FRAME_SIZE: Vector2 = Vector2(52.0, 52.0)
const TEXT_POS: Vector2 = Vector2(110.0, 34.0)
const TEXT_SIZE: Vector2 = Vector2(365.0, 92.0)
const ARROW_SIZE: float = 26.0
const ARROW_POS: Vector2 = Vector2(ROW_WIDTH - 70.0, (ROW_HEIGHT - ARROW_SIZE) * 0.5)
## 敌人技能统一默认图标（2026-12-27 用户要求：所有敌人的所有技能都用这一个图标）。
const ENEMY_SKILL_ICON_KEY: String = "kit.icon.enemy_skill_default"

var _skill: Dictionary = {}
var _expanded: bool = false
var _enemy_default_icon: bool = false
var _serif: Font = null
var _sans: Font = null
var _strip: Control = null
var _background: TextureRect = null
var _icon_frame: TextureRect = null
var _icon: TextureRect = null
var _content: VBoxContainer = null
var _title_row: HBoxContainer = null
var _name_label: Label = null
var _description: Label = null
var _arrow: Button = null
var _arrow_glyph: Label = null
var _drawer: PanelContainer = null


func _init() -> void:
	_serif = load(SERIF_FONT_PATH) as Font
	_sans = load(SANS_FONT_PATH) as Font
	custom_minimum_size.x = ROW_WIDTH
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(skill: Dictionary, expanded: bool, enemy_default_icon: bool = false) -> void:
	_skill = skill
	_expanded = expanded
	_enemy_default_icon = enemy_default_icon
	name = "SkillRow_" + str(skill.get("id", ""))
	_build_strip()
	if expanded:
		_drawer = _build_drawer()
		add_child(_drawer)


func skill_id() -> String:
	return str(_skill.get("id", ""))


func arrow_button() -> Button:
	return _arrow


func arrow_label() -> Label:
	return _arrow_glyph


func row_background() -> TextureRect:
	return _background


func icon_frame() -> TextureRect:
	return _icon_frame


func content_box() -> VBoxContainer:
	return _content


func description_label() -> Label:
	return _description


func icon_texture() -> Texture2D:
	return _icon.texture if _icon != null else null


func uses_enemy_default_icon() -> bool:
	return _enemy_default_icon


func drawer_node() -> PanelContainer:
	return _drawer


func is_expanded() -> bool:
	return _expanded


func _build_strip() -> void:
	_strip = Control.new()
	_strip.name = "SkillRowStrip"
	_strip.custom_minimum_size = Vector2(ROW_WIDTH, ROW_HEIGHT)
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_strip)
	_background = _texture_rect(_strip, UiStyleClass.ui_texture("kit.codex_skill_row"),
		Vector2.ZERO, Vector2(ROW_WIDTH, ROW_HEIGHT))
	_background.name = "SkillRowBackground"
	_build_icon()
	_build_text()
	_build_arrow()


func _build_icon() -> void:
	_icon_frame = TextureRect.new()
	_icon_frame.name = "SkillIconFrame"
	_icon_frame.texture = UiStyleClass.ui_texture("kit.skill_icon_frame")
	_icon_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_icon_frame)
	_icon_frame.position = ICON_FRAME_POS
	_icon_frame.size = ICON_FRAME_SIZE
	var icon_tex: Texture2D = null
	if _enemy_default_icon:
		# 所有敌人所有技能统一默认图标（即使技能 JSON 里带旧 icon 也覆盖）。
		icon_tex = UiStyleClass.ui_texture(ENEMY_SKILL_ICON_KEY)
	else:
		var icon_path: String = str(_skill.get("icon", ""))
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			icon_tex = load(icon_path) as Texture2D
	if icon_tex != null:
		_icon = TextureRect.new()
		_icon.name = "SkillIcon"
		_icon.texture = icon_tex
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon_frame.add_child(_icon)
		_icon.position = Vector2(7.0, 7.0)
		_icon.size = Vector2(38.0, 38.0)


func _build_text() -> void:
	_content = VBoxContainer.new()
	_content.name = "SkillContent"
	_content.position = TEXT_POS
	_content.size = TEXT_SIZE
	_content.add_theme_constant_override("separation", 0)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_content)
	_title_row = HBoxContainer.new()
	_title_row.name = "SkillTitleRow"
	_title_row.add_theme_constant_override("separation", 4)
	_title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_title_row)
	_name_label = _label_in_container(_title_row, str(_skill.get("name", "")), 17,
		UiStyleClass.KIT_INK, true)
	_name_label.custom_minimum_size.y = 24.0
	_name_label.name = "SkillName"
	_title_row.add_child(_pill(_kind_label(_skill)))
	# 被动行（含反应）：不显示 CD / AP 胶囊（用户 2026-12-30：被动技能没有 CD/AP 概念）
	if not _skill_is_passive(_skill):
		_title_row.add_child(_pill("CD " + _number_text(_skill.get("cd", "0"))))
		_title_row.add_child(_pill(_ap_text(_skill.get("ap", 0))))
	_description = _label_in_container(_content, str(_skill.get("description", "")), 12,
		UiStyleClass.KIT_INK_DIM)
	_description.name = "SkillDescription"
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 3
	_description.clip_text = true
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_description.custom_minimum_size = Vector2(TEXT_SIZE.x, 48.0)
	_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_arrow() -> void:
	_arrow = Button.new()
	_arrow.name = "SkillExpandButton"
	_arrow.tooltip_text = "收起技能详情" if _expanded else "展开技能详情"
	_arrow.focus_mode = Control.FOCUS_NONE
	_arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_arrow.mouse_filter = Control.MOUSE_FILTER_STOP
	_arrow.add_theme_stylebox_override("normal", _arrow_style(Color(0.97, 0.99, 1.0, 0.86)))
	_arrow.add_theme_stylebox_override("hover", _arrow_style(Color(0.90, 0.97, 1.0, 0.96)))
	_arrow.add_theme_stylebox_override("pressed", _arrow_style(Color(0.82, 0.93, 0.99, 1.0)))
	_arrow.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_arrow.pressed.connect(func() -> void: toggle_requested.emit(skill_id()))
	_strip.add_child(_arrow)
	_arrow.position = ARROW_POS
	_arrow.size = Vector2(ARROW_SIZE, ARROW_SIZE)
	_arrow_glyph = Label.new()
	_arrow_glyph.name = "ArrowGlyph"
	_arrow_glyph.text = "▲" if _expanded else "▼"
	_arrow_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_glyph.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
	if _sans != null:
		_arrow_glyph.add_theme_font_override("font", _sans)
	_arrow_glyph.add_theme_font_size_override("font_size", 12)
	_arrow.add_child(_arrow_glyph)
	_arrow_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _arrow_style(background: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = Color(0.12, 0.44, 0.61, 0.72)
	style.set_border_width_all(1)
	style.set_corner_radius_all(13)
	return style


func _build_drawer() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "SkillDetailDrawer"
	panel.custom_minimum_size.x = ROW_WIDTH
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.955, 0.985, 1.0, 0.42)
	style.border_color = Color(0.36, 0.55, 0.70, 0.38)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "SkillDetailColumn"
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	var text_width: float = ROW_WIDTH - 40.0
	_add_section_text(column, "技能描述", str(_skill.get("description", "")), text_width,
		UiStyleClass.KIT_INK_DIM)
	var long_description: String = str(_skill.get("long_description", ""))
	if not long_description.is_empty():
		_add_section_text(column, "长简介", long_description, text_width,
			UiStyleClass.KIT_INK_DIM)
	var lines: Array = _skill.get("lines", []) as Array
	if not lines.is_empty():
		_label_in_container(column, "台词", 11, UiStyleClass.GEO_ACCENT)
		for line: Variant in lines:
			var line_label: Label = _label_in_container(column, str(line), 11, UiStyleClass.KIT_INK)
			line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line_label.custom_minimum_size.x = text_width
			line_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


func _add_section_text(parent: VBoxContainer, title: String, text: String, text_width: float,
		color: Color) -> void:
	_label_in_container(parent, title, 11, UiStyleClass.GEO_ACCENT)
	var label: Label = _label_in_container(parent, text, 11, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = text_width
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _pill(text: String) -> PanelContainer:
	return UiStyleClass.kit_pill(text, Color.WHITE)


func _kind_label(skill: Dictionary) -> String:
	return "被动" if _skill_is_passive(skill) else "主动"


func _skill_is_passive(skill: Dictionary) -> bool:
	return str(skill.get("kind", "active")) == "passive"


func _ap_text(ap: Variant) -> String:
	if ap is Array:
		var parts: Array[String] = []
		for value: Variant in ap:
			parts.append(_number_text(value))
		return "AP " + " 或 ".join(parts)
	return "AP " + _number_text(ap)


func _number_text(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		var number: float = value as float
		if is_equal_approx(number, roundf(number)):
			return str(int(roundf(number)))
		return str(number)
	return str(value)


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
