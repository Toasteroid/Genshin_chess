extends Control
## 选人/出击准备页左标题栏（仅表现层）：Kicker + 衬线大标题 + 英文副题 + 关卡/地形 + 高难度警告条 + 返回主页。
## 版式对齐图鉴/继续游戏/设置/选关：LEFT_X=56、y=51/78/…；只读关卡数据，不接业务状态。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")

const KICKER: String = "S O R T I E   P R E P A R A T I O N"
const TITLE: String = "出击准备"
const SUBTITLE: String = "S O R T I E   R O S T E R"
const LEVEL_CAPTION: String = "出击关卡"
const WARNING_TITLE: String = "高难度提醒"
const EPIC_WARNING_TITLE: String = "史诗级提醒"
const EPIC_INK: Color = Color("8a6210")

var _warning_label: Label = null
var _warning_strip: PanelContainer = null
var _back_button: Button = null


func _init() -> void:
	name = "TitleRail"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(level, high_difficulty: bool, warning_text: String) -> void:
	var kicker: Label = StyleClass.label(KICKER, 12, StyleClass.GEO_ACCENT)
	_place(kicker, Vector2(StyleClass.LEFT_X, 51.0), Vector2(300.0, 18.0))
	var title: Label = StyleClass.label(TITLE, 72, StyleClass.KIT_INK, true)
	_place(title, Vector2(StyleClass.LEFT_X, 78.0), Vector2(300.0, 110.0))
	var title_h: float = StyleClass.font(true).get_height(72)
	title.size = Vector2(300.0, title_h)
	var sub_y: float = 78.0 + title_h + 6.0
	_place(StyleClass.label(SUBTITLE, 11, StyleClass.KIT_INK_DIM), Vector2(StyleClass.LEFT_X, sub_y),
		Vector2(300.0, 16.0))
	var rule_y: float = sub_y + 30.0
	_place(StyleClass.rule(260.0, 1.0, StyleClass.ink_alpha(0.18)),
		Vector2(StyleClass.LEFT_X, rule_y), Vector2(260.0, 1.0))
	var cap_y: float = rule_y + 46.0
	_place(StyleClass.label(LEVEL_CAPTION, 13, StyleClass.KIT_INK_DIM),
		Vector2(StyleClass.LEFT_X, cap_y), Vector2(200.0, 18.0))
	var level_title: String = str(level.title)
	var title_size: int = 30 if level_title.length() <= 6 else 22
	var level_label: Label = StyleClass.label(level_title, title_size, StyleClass.KIT_INK, true)
	_place(level_label, Vector2(StyleClass.LEFT_X, cap_y + 24.0), Vector2(270.0, 44.0))
	level_label.clip_text = true
	level_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var grid: Vector2i = level.grid_size
	_place(StyleClass.label("地形 %d × %d" % [grid.x, grid.y], 13, StyleClass.KIT_INK_DIM),
		Vector2(StyleClass.LEFT_X, cap_y + 76.0), Vector2(270.0, 18.0))
	if high_difficulty:
		var epic: bool = level != null and level.has_method("is_epic") and level.is_epic()
		_build_warning_strip(Vector2(StyleClass.LEFT_X, cap_y + 112.0), 270.0, warning_text, epic)
	_back_button = Button.new()
	_back_button.name = "BackToHome"
	_back_button.text = "返回主页"
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_back_button.position = Vector2(StyleClass.LEFT_X, StyleClass.FOOTER_Y)
	_back_button.size = Vector2(176.0, StyleClass.FOOTER_BUTTON_H)
	_back_button.custom_minimum_size = Vector2(176.0, StyleClass.FOOTER_BUTTON_H)
	UiStyleClass.apply_geo_button(_back_button, "secondary")
	UiStyleClass.apply_geo_button_icon(_back_button, "kit.icon.back", 16)
	_back_button.add_theme_font_size_override("font_size", 14)
	add_child(_back_button)


func _place(node: Control, pos: Vector2, target_size: Vector2) -> void:
	add_child(node)
	node.position = pos
	node.size = target_size


func _build_warning_strip(pos: Vector2, width: float, warning_text: String, epic: bool = false) -> void:
	_warning_strip = PanelContainer.new()
	_warning_strip.name = "DifficultyWarningStrip"
	_warning_strip.add_theme_stylebox_override("panel",
		UiStyleClass.kit_full_style("kit.warning_strip", 18.0, 12.0, 18.0, 12.0))
	_warning_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning_strip.position = pos
	_warning_strip.custom_minimum_size = Vector2(width, 0.0)
	_warning_strip.size = Vector2(width, 112.0)
	add_child(_warning_strip)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning_strip.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture("kit.icon.warning")
	icon.custom_minimum_size = Vector2(20.0, 20.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = EPIC_INK if epic else StyleClass.KIT_INK_DANGER
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var warning_ink: Color = EPIC_INK if epic else StyleClass.KIT_INK_DANGER
	col.add_child(StyleClass.label(EPIC_WARNING_TITLE if epic else WARNING_TITLE, 13, warning_ink))
	_warning_label = StyleClass.label(warning_text, 12, warning_ink)
	_warning_label.name = "DifficultyWarning"
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_label.custom_minimum_size = Vector2(width - 36.0 - 28.0, 0.0)
	col.add_child(_warning_label)


func warning_label() -> Label:
	return _warning_label


func back_button() -> Button:
	return _back_button
