extends VBoxContainer
## 右侧角色档案卷宗内容（仅表现层）：与图鉴卷宗同语言（kit.codex_dossier 框内 560×620 滚动区）。
## 头部名字/元素、数值图标、装备切角选择器 + 浅玻璃 PopupMenu、技能白框图标、浅玻璃分段页签 + 信息片。
## 状态仍在页面：loadout 由页面持有；本组件只在选择时回调 on_loadout_changed，页签只在内部切换视图。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")
const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")

const SPECS: Array = [
	["main", "主武器"],
	["side", "副武器"],
	["armor", "护甲"],
	["gear", "小道具"],
]

var _summary: Dictionary = {}
var _builder = null
var _config: String = ""
var _loadout: Dictionary = {}
var _selected_ids: Dictionary = {}
var _active_tab: String = "main"
var _on_loadout_changed: Callable = Callable()
var _tab_buttons: Dictionary = {}
var _tab_lines: Dictionary = {}
var _info_label: Label = null


func _init() -> void:
	custom_minimum_size.x = StyleClass.DETAIL_CONTENT_SIZE.x
	add_theme_constant_override("separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "DetailContent"


## 页面在切换单位/变更配装后调用：重建本组件内容（只清自己的子节点）。
func setup(summary: Dictionary, builder, config: String, loadout: Dictionary, active_tab: String,
		on_loadout_changed: Callable) -> void:
	_summary = summary
	_builder = builder
	_config = config
	_loadout = loadout
	_on_loadout_changed = on_loadout_changed
	if active_tab.is_empty():
		active_tab = "main"
	_active_tab = active_tab
	_rebuild()


func active_tab() -> String:
	return _active_tab


## 不重建内容、只切换页签视图（切换页签时不重置滚动条）。
func set_active_tab(slot: String) -> void:
	if not _is_known_slot(slot):
		return
	_active_tab = slot
	_refresh_tab_ui()


func _is_known_slot(slot: String) -> bool:
	for spec: Array in SPECS:
		if str(spec[0]) == slot:
			return true
	return false


func _rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_tab_buttons.clear()
	_tab_lines.clear()
	_info_label = null
	if _summary.is_empty():
		return
	_compute_selected_ids()

	var header_margin: MarginContainer = _margin(24, 24, 4, 0)
	add_child(header_margin)
	var header_col: VBoxContainer = VBoxContainer.new()
	header_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_col.add_theme_constant_override("separation", 2)
	header_margin.add_child(header_col)
	_build_header(header_col)
	_build_stats(header_col)
	var divider: TextureRect = TextureRect.new()
	divider.texture = UiStyleClass.ui_texture("kit.divider")
	divider.custom_minimum_size = Vector2(512.0, 14.0)
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_col.add_child(divider)

	var equip_margin: MarginContainer = _margin(24, 24, 4, 0)
	add_child(equip_margin)
	var equip_col: VBoxContainer = VBoxContainer.new()
	equip_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	equip_col.add_theme_constant_override("separation", 5)
	equip_margin.add_child(equip_col)
	equip_col.add_child(_section_caption("装备"))
	_build_loadout_rows(equip_col)

	var skill_margin: MarginContainer = _margin(24, 24, 10, 0)
	add_child(skill_margin)
	var skill_col: VBoxContainer = VBoxContainer.new()
	skill_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_col.add_theme_constant_override("separation", 8)
	skill_margin.add_child(skill_col)
	skill_col.add_child(_section_caption("技能"))
	var skills: Array = _summary.get("skills", []) as Array
	if skills.is_empty():
		skill_col.add_child(StyleClass.label("（暂无技能）", 12, StyleClass.KIT_INK_DIM))
	else:
		for raw_skill: Variant in skills:
			var skill: Dictionary = WidgetsClass._normalize_skill(raw_skill)
			if skill.is_empty():
				continue
			skill_col.add_child(_make_skill_row(skill))

	var tab_margin: MarginContainer = _margin(24, 24, 10, 8)
	add_child(tab_margin)
	var tab_col: VBoxContainer = VBoxContainer.new()
	tab_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_col.add_theme_constant_override("separation", 6)
	tab_margin.add_child(tab_col)
	_build_tabs(tab_col)

	var foot_margin: MarginContainer = _margin(24, 24, 0, 10)
	add_child(foot_margin)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 8)
	foot_margin.add_child(foot)
	var cell: Vector2i = _cell_of()
	foot.add_child(StyleClass.label("出生位置 %d, %d" % [cell.x, cell.y], 12, StyleClass.KIT_INK_DIM))
	if _builder != null and _builder.auto_units.has(_config):
		foot.add_child(UiStyleClass.kit_pill("系统自动加入", Color(0.90, 0.96, 1.0), "kit.icon.lock",
			StyleClass.GEO_ACCENT))
	else:
		foot.add_child(UiStyleClass.kit_pill("可配装", Color.WHITE))


func _margin(left: int, right: int, top: int, bottom: int) -> MarginContainer:
	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func _compute_selected_ids() -> void:
	_selected_ids.clear()
	for spec: Array in SPECS:
		var slot: String = str(spec[0])
		var ids: Array = _ids_for(slot)
		var raw: Variant = _loadout.get(slot, "")
		var current: String = "" if raw == null else str(raw)
		if not ids.has(current):
			current = ""
		_selected_ids[slot] = current


func _ids_for(slot: String) -> Array:
	match slot:
		"main":
			return WidgetsClass.weapon_ids()
		"side":
			return [""] + WidgetsClass.weapon_ids()
		"armor":
			return [""] + WidgetsClass.equipment_ids("armor")
		"gear":
			return [""] + WidgetsClass.equipment_ids("gear")
	return [""]


func _build_header(parent: VBoxContainer) -> void:
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(header_row)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(names)
	var display_name: String = WidgetsClass.unit_display_name(_summary, _config)
	var name_size: int = 30 if display_name.length() <= 10 else 24
	var title: Label = StyleClass.label(display_name, name_size, StyleClass.KIT_INK, true)
	title.name = "DossierName"
	names.add_child(title)
	names.add_child(StyleClass.label(StyleClass.spaced(str(_summary.get("name_en", ""))), 9,
		StyleClass.KIT_INK_DIM))
	var element: String = str(_summary.get("element", ""))
	if not element.is_empty():
		var pill: PanelContainer = UiStyleClass.kit_pill(UiStyleClass.element_name(element), Color.WHITE,
			UiStyleClass.element_icon_key(element), UiStyleClass.element_color(element))
		pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		header_row.add_child(pill)


func _build_stats(parent: VBoxContainer) -> void:
	var stats: GridContainer = GridContainer.new()
	stats.name = "DetailStats"
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_theme_constant_override("v_separation", 4)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stats)
	var level1: Dictionary = _summary.get("level1", {}) as Dictionary
	var level2: Dictionary = _summary.get("level2", {}) as Dictionary
	var entries: Array = [
		["kit.icon.stat_hp", "HP", level1.get("HP", 0)],
		["kit.icon.stat_speed", "SPEED", level1.get("SPEED", 0)],
		["kit.icon.stat_shoot", "SHOOT", level1.get("SHOOT", 0)],
		["kit.icon.stat_strike", "STRIKE", level1.get("STRIKE", 0)],
		["kit.icon.stat_will", "WILL", level1.get("WILL", 0)],
		["kit.icon.stat_motive", "MOTIVE", level1.get("MOTIVE", 0)],
		["kit.icon.stat_def", "DEF", level2.get("DEF", 0)],
	]
	for entry: Array in entries:
		stats.add_child(_stat_cell(str(entry[0]), str(entry[1]), _number_text(entry[2])))


func _stat_cell(icon_key: String, caption: String, value: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture(icon_key)
	icon.custom_minimum_size = Vector2(15.0, 15.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = StyleClass.KIT_INK_DIM
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", -4)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	texts.add_child(StyleClass.label(caption, 9, StyleClass.KIT_INK_DIM))
	texts.add_child(StyleClass.label(value, 16, StyleClass.KIT_INK))
	return row


func _section_caption(text: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.add_child(StyleClass.label(text, 12, StyleClass.KIT_INK_DIM))
	var line: ColorRect = StyleClass.rule(1.0, 1.0, StyleClass.ink_alpha(0.16))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


func _build_loadout_rows(parent: VBoxContainer) -> void:
	for spec: Array in SPECS:
		var slot: String = str(spec[0])
		var ids: Array = _ids_for(slot)
		var current: String = str(_selected_ids.get(slot, ""))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(row)
		var caption: Label = StyleClass.label(str(spec[1]), 12, StyleClass.KIT_INK_DIM)
		caption.custom_minimum_size = Vector2(52.0, 0.0)
		row.add_child(caption)
		var selector: Button = _make_selector(slot, ids, current)
		row.add_child(selector)


func _make_selector(slot: String, ids: Array, current: String) -> Button:
	var selector: Button = Button.new()
	selector.name = "Selector_" + slot
	selector.set_meta("loadout_slot", slot)
	selector.set_meta("selected_id", current)
	selector.text = ("无" if current.is_empty() else WidgetsClass.display_name_of(slot, current)) + "    ▾"
	selector.alignment = HORIZONTAL_ALIGNMENT_LEFT
	selector.focus_mode = Control.FOCUS_NONE
	selector.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	selector.custom_minimum_size = Vector2(0.0, 32.0)
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.add_theme_font_override("font", StyleClass.font(false))
	selector.add_theme_font_size_override("font_size", 13)
	selector.add_theme_color_override("font_color", StyleClass.KIT_INK)
	selector.add_theme_color_override("font_hover_color", StyleClass.KIT_INK)
	selector.add_theme_color_override("font_pressed_color", StyleClass.KIT_INK)
	selector.add_theme_color_override("font_focus_color", StyleClass.KIT_INK)
	selector.add_theme_stylebox_override("normal", StyleClass.selector_style(false, false))
	selector.add_theme_stylebox_override("hover", StyleClass.selector_style(true, false))
	selector.add_theme_stylebox_override("pressed", StyleClass.selector_style(true, true))
	selector.add_theme_stylebox_override("focus", StyleClass.selector_style(true, false))
	selector.add_theme_stylebox_override("disabled", StyleClass.selector_style(false, false))
	var popup: PopupMenu = PopupMenu.new()
	popup.name = "PickerMenu"
	popup.theme = StyleClass.popup_theme()
	for index: int in ids.size():
		var id: String = str(ids[index])
		popup.add_item("无" if id.is_empty() else WidgetsClass.display_name_of(slot, id), index)
		popup.set_item_metadata(index, id)
	popup.id_pressed.connect(_on_picker_id_pressed.bind(slot, ids))
	selector.add_child(popup)
	selector.pressed.connect(_open_picker.bind(selector, popup))
	return selector


func _open_picker(selector: Button, popup: PopupMenu) -> void:
	var width: int = maxi(220, int(selector.size.x))
	var height: int = maxi(120, int(popup.get_contents_minimum_size().y))
	popup.size = Vector2i(width, height)
	popup.popup(Rect2i(Vector2i(int(selector.global_position.x),
		int(selector.global_position.y + selector.size.y + 2.0)), Vector2i(width, height)))


func _on_picker_id_pressed(id: int, slot: String, ids: Array) -> void:
	if id < 0 or id >= ids.size():
		return
	if not _on_loadout_changed.is_valid():
		return
	_on_loadout_changed.call(_config, slot, str(ids[id]))


func _make_skill_row(skill: Dictionary) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "SkillRow_" + str(skill.get("id", ""))
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_holder: Control = Control.new()
	icon_holder.custom_minimum_size = Vector2(48.0, 48.0)
	icon_holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon_holder)
	var frame: TextureRect = TextureRect.new()
	frame.texture = UiStyleClass.ui_texture("kit.skill_icon_frame")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_holder.add_child(frame)
	frame.position = Vector2.ZERO
	frame.size = Vector2(48.0, 48.0)
	var icon_path: String = str(skill.get("icon", ""))
	if icon_path.begins_with("res://") and ResourceLoader.exists(icon_path):
		var icon: TextureRect = TextureRect.new()
		icon.texture = load(icon_path) as Texture2D
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_holder.add_child(icon)
		icon.position = Vector2(6.0, 6.0)
		icon.size = Vector2(36.0, 36.0)
	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 1)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_col)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 4)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(title_row)
	title_row.add_child(StyleClass.label(str(skill.get("name", "")), 16, StyleClass.KIT_INK, true))
	# 主/被动唯一真相 = 技能 JSON 的 kind（用户 2026-12-30 报障：被动技能被错判成主动）。
	# 旧代码用 cd == "PASSIVE" 猜 —— 但 16 个 kind=passive 的技能 cd 是 0 或缺失
	# （anisya_chainsaw / jeremia_slip / maxim_opportunist / prasatige_* / semion_vicissitude 等）→ 全被显示成「主动 CD 0」。
	var passive: bool = str(skill.get("kind", "active")) == "passive"
	var cd_value: String = str(skill.get("cd", ""))
	title_row.add_child(UiStyleClass.kit_pill("被动" if passive else "主动", Color.WHITE))
	if not passive:
		title_row.add_child(UiStyleClass.kit_pill("CD " + cd_value, Color(0.90, 0.95, 1.0)))
		title_row.add_child(UiStyleClass.kit_pill(WidgetsClass.ap_text(skill.get("ap", 0)), Color.WHITE))
	var desc: Label = StyleClass.label(str(skill.get("description", "")), 12, StyleClass.KIT_INK_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(430.0, 0.0)
	text_col.add_child(desc)
	return row


func _build_tabs(parent: VBoxContainer) -> void:
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "LoadoutTabs"
	tabs.add_theme_constant_override("separation", 16)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tabs)
	for spec: Array in SPECS:
		var slot: String = str(spec[0])
		var tab: VBoxContainer = VBoxContainer.new()
		tab.add_theme_constant_override("separation", 2)
		tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tabs.add_child(tab)
		var button: Button = Button.new()
		button.name = "Tab_" + slot
		button.text = str(spec[1])
		button.set_meta("loadout_tab", slot)
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_font_override("font", StyleClass.font(false))
		button.add_theme_font_size_override("font_size", 13)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(_on_tab_button_pressed.bind(slot))
		tab.add_child(button)
		var line: ColorRect = StyleClass.rule(24.0, 2.0, StyleClass.GEO_ACCENT)
		tab.add_child(line)
		_tab_buttons[slot] = button
		_tab_lines[slot] = line
	var info_panel: PanelContainer = PanelContainer.new()
	info_panel.name = "TabInfoPanel"
	info_panel.add_theme_stylebox_override("panel", StyleClass.info_style())
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(info_panel)
	_info_label = StyleClass.label("", 12, StyleClass.KIT_INK_DIM)
	_info_label.name = "TabInfo"
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(_info_label)
	_refresh_tab_ui()


func _on_tab_button_pressed(slot: String) -> void:
	set_active_tab(slot)


func _refresh_tab_ui() -> void:
	for slot: String in _tab_buttons.keys():
		var active: bool = slot == _active_tab
		var button: Button = _tab_buttons[slot] as Button
		button.add_theme_color_override("font_color", StyleClass.KIT_INK if active else StyleClass.KIT_INK_DIM)
		button.add_theme_color_override("font_hover_color", StyleClass.GEO_ACCENT)
		button.add_theme_color_override("font_pressed_color", StyleClass.GEO_ACCENT)
		var line: ColorRect = _tab_lines[slot] as ColorRect
		line.color = StyleClass.GEO_ACCENT if active else Color(0, 0, 0, 0)
	if _info_label != null:
		_info_label.text = _info_text(_active_tab)


func _info_text(slot: String) -> String:
	var id: String = str(_selected_ids.get(slot, ""))
	if id.is_empty():
		return "无"
	if slot in ["main", "side"]:
		return WidgetsClass.weapon_info_text(id)
	return WidgetsClass.equipment_info_text(id)


func _cell_of() -> Vector2i:
	return WidgetsClass._cell_of(_summary)


func _number_text(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		var number: float = value as float
		if is_equal_approx(number, roundf(number)):
			return str(int(roundf(number)))
		return str(snappedf(number, 0.01))
	return str(value)
