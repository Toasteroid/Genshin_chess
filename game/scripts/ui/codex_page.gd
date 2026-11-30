extends Control
## 图鉴页：角色 / NPC 两页签；版式复用出战选择（左侧小人卡 4 列，右侧详情），
## 但去掉出击、武器选择、出生位置等出战相关控件。

const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")

const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const PAGE_BG_TOP: Color = Color("0b1219")
const PAGE_BG_BOTTOM: Color = Color("102028")
const CARD_BG: Color = Color("141d27")
const DETAIL_WIDTH: float = 560.0

var _tabs: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _grid: GridContainer = null
var _detail: VBoxContainer = null
var _status: Label = null
var _current_tab: String = "characters"
var _selected: String = ""
var _by_id: Dictionary = {}


func _ready() -> void:
	_tabs = CodexCatalogClass.load_tabs()
	_by_id.clear()
	for tab: String in ["characters", "npcs", "enemies"]:
		for summary: Dictionary in (_tabs.get(tab, []) as Array):
			_by_id[str(summary.get("id", ""))] = summary
	_build_background()
	_build_layout()
	_switch_tab("characters")


func _build_background() -> void:
	var backdrop: GradientTexture2D = GradientTexture2D.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, PAGE_BG_TOP)
	gradient.set_color(1, PAGE_BG_BOTTOM)
	backdrop.gradient = gradient
	var rect: TextureRect = TextureRect.new()
	rect.texture = backdrop
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(rect)


func _build_layout() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(_make_header())
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	column.add_child(body)
	var scroller: ScrollContainer = ScrollContainer.new()
	scroller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroller)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 16)
	scroller.add_child(_grid)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	panel.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, Color("2a3a4a"), 18, 20))
	body.add_child(panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 10)
	panel.add_child(_detail)
	column.add_child(_make_footer())


func _make_header() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var text_column: VBoxContainer = VBoxContainer.new()
	text_column.add_theme_constant_override("separation", 4)
	text_column.add_child(UiStyleClass.label("图鉴", 34, UiStyleClass.TEXT_MAIN, true))
	text_column.add_child(UiStyleClass.label("查看角色与 NPC 的属性、技能与说明", 14, UiStyleClass.TEXT_DIM))
	row.add_child(text_column)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	_add_tab_button(tabs, "characters", "角色")
	_add_tab_button(tabs, "npcs", "NPC")
	_add_tab_button(tabs, "enemies", "敌人")
	row.add_child(tabs)
	return row


func _add_tab_button(parent: HBoxContainer, id: String, text: String) -> void:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(132, 46)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(_switch_tab.bind(id))
	parent.add_child(button)
	_tab_buttons[id] = button


func _switch_tab(tab: String) -> void:
	_current_tab = tab
	_style_tab_buttons()
	_rebuild_grid()
	var entries: Array = _tabs.get(tab, []) as Array
	if not entries.is_empty():
		_select_unit(str((entries[0] as Dictionary).get("id", "")))
	else:
		_clear_detail()
	_refresh_status()


func _style_tab_buttons() -> void:
	for id: String in _tab_buttons.keys():
		var button: Button = _tab_buttons[id] as Button
		var active: bool = id == _current_tab
		button.add_theme_stylebox_override("normal", UiStyleClass.panel_style(
			UiStyleClass.ACCENT if active else Color("14202b"),
			UiStyleClass.ACCENT if active else Color("33475c"), 10, 14))
		button.add_theme_stylebox_override("hover", UiStyleClass.panel_style(
			Color("4a90ff") if active else Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
		button.add_theme_stylebox_override("pressed", UiStyleClass.panel_style(
			Color("4a90ff") if active else Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
		button.add_theme_color_override("font_color", Color.WHITE if active else UiStyleClass.TEXT_DIM)


func _rebuild_grid() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var entries: Array = _tabs.get(_current_tab, []) as Array
	for summary: Dictionary in entries:
		var id: String = str(summary.get("id", ""))
		var parts: Dictionary = WidgetsClass.build_tile(summary, id, _select_unit, false, _current_tab != "characters")
		_grid.add_child(parts["tile"])
		var rotate: Button = parts.get("rotate", null) as Button
		var preview = parts.get("preview", null)
		if rotate != null and preview != null:
			rotate.pressed.connect(func() -> void:
				preview.rotate_next()
				WidgetsClass.fit_preview(preview, preview.get_parent()))
	var remainder: int = entries.size() % _grid.columns
	if remainder != 0:
		for slot_index: int in _grid.columns - remainder:
			_grid.add_child(WidgetsClass.build_empty_slot())


func _select_unit(id: String) -> void:
	if id.is_empty() or not _by_id.has(id):
		return
	_selected = id
	var summary: Dictionary = _by_id[id] as Dictionary
	WidgetsClass.fill_detail(_detail, summary, null, id, Callable(), false)
	_refresh_borders()
	_refresh_status()


func _refresh_borders() -> void:
	for node: Node in _grid.get_children():
		if not (node is PanelContainer):
			continue
		var tile: PanelContainer = node
		var id: String = str(tile.get_meta("unit_config", ""))
		var summary: Dictionary = _by_id.get(id, {}) as Dictionary
		var accent: Color = UiStyleClass.element_color(str(summary.get("element", "")))
		var border: Color = accent if id == _selected else Color("2a3a4a")
		tile.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, border, 16, 12))


func _clear_detail() -> void:
	for child: Node in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	_detail.add_child(UiStyleClass.label("暂无条目", 16, UiStyleClass.TEXT_DIM))


func _refresh_status() -> void:
	var characters: int = (_tabs.get("characters", []) as Array).size()
	var npcs: int = (_tabs.get("npcs", []) as Array).size()
	var enemies: int = (_tabs.get("enemies", []) as Array).size()
	var total: int = characters + npcs + enemies
	if _status != null:
		_status.text = "角色 %d 名    NPC %d 名    敌人 %d 名    共 %d 条" % [characters, npcs, enemies, total]


func _make_footer() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_status = UiStyleClass.label("", 13, UiStyleClass.TEXT_DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	var back: Button = Button.new()
	back.text = "返回"
	back.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	back.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
	back.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	row.add_child(back)
	_refresh_status()
	return row
