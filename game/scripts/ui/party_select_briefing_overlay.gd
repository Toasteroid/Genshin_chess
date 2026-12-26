extends Control
## 高难度敌情简报弹层（仅表现层）：浅色红霜 kit.modal_panel_danger + 数据化简报文本 + 关闭。
## 仅在高难度关卡由页面装配；文本/数据由 EnemyBriefing 生成，本组件不读数据、不改状态。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")

const BRIEFING_TITLE: String = "敌情简报"
const BRIEFING_SUBTITLE: String = "E N E M Y   B R I E F I N G"

var _text: Label = null
var _close_button: Button = null


func _init() -> void:
	name = "BriefingOverlay"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	_build()


func _build() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.05, 0.09, 0.14, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "BriefingPanel"
	panel.custom_minimum_size = Vector2(900.0, 482.0)
	panel.size = Vector2(900.0, 482.0)
	panel.add_theme_stylebox_override("panel",
		UiStyleClass.kit_full_style("kit.modal_panel_danger", 68.0, 48.0, 68.0, 40.0))
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	head.add_child(StyleClass.label(BRIEFING_TITLE, 30, StyleClass.KIT_INK_DANGER, true))
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(fill)
	var en: Label = StyleClass.label(BRIEFING_SUBTITLE, 10, Color(0.50, 0.16, 0.18, 0.9))
	en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(en)
	col.add_child(StyleClass.rule(764.0, 1.0, Color(0.43, 0.11, 0.14, 0.28)))
	_text = StyleClass.label("", 15, StyleClass.KIT_INK)
	_text.name = "BriefingText"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(764.0, 240.0)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_text)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var fill2: Control = Control.new()
	fill2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(fill2)
	_close_button = Button.new()
	_close_button.name = "BriefingClose"
	_close_button.text = "关闭"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.custom_minimum_size = Vector2(128.0, 40.0)
	_close_button.size = Vector2(128.0, 40.0)
	UiStyleClass.apply_geo_button(_close_button, "danger")
	_close_button.add_theme_font_size_override("font_size", 15)
	_close_button.pressed.connect(close)
	row.add_child(_close_button)


func label_node() -> Label:
	return _text


func open_with(text: String) -> void:
	_text.text = text
	visible = true


func close() -> void:
	visible = false
