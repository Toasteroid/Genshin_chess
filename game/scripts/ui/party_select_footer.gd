extends Control
## 选人/出击准备页底栏（仅表现层）：状态文案 + 自由选人模式提示 + 敌情简报/切换立绘/出击按钮。
## 布局：书页内底部 y=820、按钮高 40、右对齐 CONTENT_RIGHT；按钮动作由页面连接（本组件不改状态）。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")

const FREE_MODE_HINT_TEXT: String = "自由选人模式"

var _status: Label = null
var _free_hint: PanelContainer = null
var _free_hint_label: Label = null
var _launch: Button = null
var _art: Button = null
var _briefing: Button = null
var _preset: Button = null


func _init() -> void:
	name = "Footer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(high_difficulty: bool) -> void:
	_status = StyleClass.label("装备已就绪  可以出击", 12, StyleClass.KIT_INK_DIM)
	_status.name = "FooterStatus"
	_place(_status, Vector2(StyleClass.CONTENT_X, StyleClass.FOOTER_Y + 12.0), Vector2(700.0, 20.0))
	_free_hint = PanelContainer.new()
	_free_hint.name = "FreeModeHint"
	_free_hint.visible = false
	_free_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_free_hint.add_theme_stylebox_override("panel", StyleClass.free_mode_hint_style())
	_place(_free_hint, Vector2(StyleClass.CONTENT_X, StyleClass.FOOTER_Y + 4.0), Vector2(132.0, 32.0))
	_free_hint.custom_minimum_size = Vector2(132.0, 32.0)
	_free_hint_label = StyleClass.label(FREE_MODE_HINT_TEXT, 13, StyleClass.KIT_INK)
	_free_hint_label.name = "FreeModeHintLabel"
	_free_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_free_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_free_hint.add_child(_free_hint_label)

	_launch = _make_geo_button("Launch", "出击", Vector2(156.0, StyleClass.FOOTER_BUTTON_H), "primary", 18)
	_art = _make_geo_button("ArtToggle", "切换立绘", Vector2(120.0, StyleClass.FOOTER_BUTTON_H), "secondary", 14)
	if high_difficulty:
		_briefing = _make_geo_button("BriefingButton", "敌情简报",
			Vector2(128.0, StyleClass.FOOTER_BUTTON_H), "danger", 14)
		UiStyleClass.apply_geo_button_icon(_briefing, "kit.icon.warning", 16)
	# 每单位装备套组预设：与「切换立绘 / 敌情简报」同一排、同一类 secondary 按钮
	_preset = _make_geo_button("PresetButton", "保存预设",
		Vector2(112.0, StyleClass.FOOTER_BUTTON_H), "secondary", 14)
	_preset.tooltip_text = "保存当前选中单位的四件套配装为全局预设（再次保存会覆盖旧预设）"
	layout_buttons()
	layout_status()


func _place(node: Control, pos: Vector2, target_size: Vector2) -> void:
	add_child(node)
	node.position = pos
	node.size = target_size


func _make_geo_button(node_name: String, text: String, target_size: Vector2, kind: String,
		font_size: int) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = target_size
	button.size = target_size
	UiStyleClass.apply_geo_button(button, kind)
	button.add_theme_font_size_override("font_size", font_size)
	add_child(button)
	return button


func status_label() -> Label:
	return _status


func free_hint() -> PanelContainer:
	return _free_hint


func free_hint_label() -> Label:
	return _free_hint_label


func launch_button() -> Button:
	return _launch


func art_button() -> Button:
	return _art


func briefing_button() -> Button:
	return _briefing


func preset_button() -> Button:
	return _preset


func set_status(text: String, color: Color) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func set_art_visible(is_visible: bool) -> void:
	if _art != null:
		_art.visible = is_visible
	layout_buttons()


func set_free_mode_visible(is_visible: bool) -> void:
	if _free_hint != null:
		_free_hint.visible = is_visible
	layout_status()


func layout_buttons() -> void:
	var x: float = StyleClass.CONTENT_RIGHT
	if _launch != null:
		x -= _launch.custom_minimum_size.x
		_launch.position = Vector2(x, StyleClass.FOOTER_Y)
		x -= 12.0
	if _art != null and _art.visible:
		x -= _art.custom_minimum_size.x
		_art.position = Vector2(x, StyleClass.FOOTER_Y)
		x -= 12.0
	if _briefing != null:
		x -= _briefing.custom_minimum_size.x
		_briefing.position = Vector2(x, StyleClass.FOOTER_Y)
		x -= 12.0
	if _preset != null:
		x -= _preset.custom_minimum_size.x
		_preset.position = Vector2(x, StyleClass.FOOTER_Y)
		x -= 12.0


func layout_status() -> void:
	if _status == null:
		return
	var show_hint: bool = _free_hint != null and _free_hint.visible
	_status.position.x = StyleClass.CONTENT_X + (_free_hint.size.x + 12.0 if show_hint else 0.0)
