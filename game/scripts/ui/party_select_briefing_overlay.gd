extends Control
## 高难度敌情简报弹层（仅表现层）：浅色红霜 kit.modal_panel_danger + 数据化简报文本 + 关闭。
## 仅在高难度关卡由页面装配；文本/数据由 EnemyBriefing 生成，本组件不读数据、不改状态。
## 2026-12-27：敌人名字支持超链接（有图鉴条目的 config 渲染为 LinkButton，点击发 enemy_link_pressed；
## 无图鉴条目的单位仍是普通文字、不可点）。原整段 Label 保留为 label_node()（briefing_text() 仍读它），
## 显示由逐行 rows 承担，文本内容与 EnemyBriefing 输出一致。

signal enemy_link_pressed(unit_config: String)

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")

const BRIEFING_TITLE: String = "敌情简报"
const BRIEFING_SUBTITLE: String = "E N E M Y   B R I E F I N G"
const LINK_COLOR: Color = Color(0.62, 0.16, 0.14, 1.0)
const LINK_HOVER_COLOR: Color = Color(0.86, 0.42, 0.28, 1.0)

var _text: Label = null
var _rows_scroll: ScrollContainer = null
var _rows: VBoxContainer = null
var _close_button: Button = null
var _link_buttons: Dictionary = {}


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
	# 完整文本保留（briefing_text() 契约）；显示用逐行 rows（支持敌人名字超链接）
	_text = StyleClass.label("", 15, StyleClass.KIT_INK)
	_text.name = "BriefingText"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(764.0, 240.0)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.visible = false
	col.add_child(_text)
	_rows_scroll = ScrollContainer.new()
	_rows_scroll.name = "BriefingRowsScroll"
	_rows_scroll.custom_minimum_size = Vector2(764.0, 248.0)
	_rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(_rows_scroll)
	_rows = VBoxContainer.new()
	_rows.name = "BriefingRows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_scroll.add_child(_rows)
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


func rows_node() -> VBoxContainer:
	return _rows


func link_button(unit_config: String) -> LinkButton:
	return _link_buttons.get(unit_config, null) as LinkButton


func link_buttons() -> Dictionary:
	return _link_buttons


## 打开简报：text 为完整文本（briefing_text 契约）；entries 为 EnemyBriefing 的 entries；
## clickable_ids 是「有图鉴条目、可点击」的单位 config 集合（Dictionary 或 Array 均可）。
func open_with(text: String, entries: Array = [], clickable_ids: Variant = null) -> void:
	_text.text = text
	_rebuild_rows(text, entries, clickable_ids)
	visible = true


func _clear_rows() -> void:
	_link_buttons.clear()
	if _rows == null:
		return
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()


func _plain_label(line_text: String) -> Label:
	var label: Label = StyleClass.label(line_text, 15, StyleClass.KIT_INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _link_button(config: String, display_name: String) -> LinkButton:
	var link: LinkButton = LinkButton.new()
	link.name = "EnemyLink_" + config
	link.text = display_name
	link.focus_mode = Control.FOCUS_NONE
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.tooltip_text = "查看图鉴：%s" % display_name
	var font: Font = _text.get_theme_font("font")
	if font != null:
		link.add_theme_font_override("font", font)
	link.add_theme_font_size_override("font_size", 15)
	link.add_theme_color_override("font_color", LINK_COLOR)
	link.add_theme_color_override("font_hover_color", LINK_HOVER_COLOR)
	link.add_theme_color_override("font_pressed_color", LINK_HOVER_COLOR)
	link.add_theme_color_override("font_focus_color", LINK_COLOR)
	link.add_theme_color_override("font_hover_pressed_color", LINK_HOVER_COLOR)
	link.pressed.connect(func() -> void: enemy_link_pressed.emit(config))
	_link_buttons[config] = link
	return link


func _rebuild_rows(text: String, entries: Array, clickable_ids: Variant) -> void:
	_clear_rows()
	if _rows == null:
		return
	var clickable: Dictionary = {}
	if clickable_ids is Dictionary:
		for key: Variant in (clickable_ids as Dictionary).keys():
			clickable[str(key)] = true
	elif clickable_ids is Array:
		for key2: Variant in clickable_ids as Array:
			clickable[str(key2)] = true
	var raw_lines: PackedStringArray = text.split("\n")
	if entries.is_empty() or raw_lines.size() < entries.size() + 1:
		# 无结构化 entries（例如空/异常数据）：退回纯文本显示，不能用空面板替代
		_rows.add_child(_plain_label(text))
		return
	_rows.add_child(_plain_label(raw_lines[0]))
	for i: int in entries.size():
		var raw_entry: Variant = entries[i]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var config: String = str(entry.get("config", ""))
		var display_name: String = str(entry.get("name", ""))
		var line_text: String = raw_lines[i + 1] if i + 1 < raw_lines.size() else ""
		var name_pos: int = line_text.find(display_name) if not display_name.is_empty() else -1
		if name_pos < 0:
			_rows.add_child(_plain_label(line_text))
			continue
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "EnemyRow_" + config
		row.add_theme_constant_override("separation", 0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var prefix: String = line_text.substr(0, name_pos)
		var suffix: String = line_text.substr(name_pos + display_name.length())
		if not prefix.is_empty():
			var prefix_label: Label = StyleClass.label(prefix, 15, StyleClass.KIT_INK)
			prefix_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			prefix_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(prefix_label)
		if not config.is_empty() and clickable.has(config):
			var link: LinkButton = _link_button(config, display_name)
			link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(link)
		else:
			var name_label: Label = StyleClass.label(display_name, 15, StyleClass.KIT_INK)
			name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(name_label)
		if not suffix.is_empty():
			var suffix_label: Label = StyleClass.label(suffix, 15, StyleClass.KIT_INK)
			suffix_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			suffix_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(suffix_label)
		_rows.add_child(row)
	for extra: int in range(entries.size() + 1, raw_lines.size()):
		_rows.add_child(_plain_label(raw_lines[extra]))


func close() -> void:
	visible = false
