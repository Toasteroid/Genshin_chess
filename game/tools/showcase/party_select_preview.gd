extends SceneTree
## 选人页面重制·方案预览（预览专用，不改生产场景/资产/测试）。
## 目的：用现有晨雪玻璃/星序索引/图鉴套件素材，预演"出击准备"页重构后的最终观感；
## 版式对齐 图鉴/继续游戏/设置/选关：整页背景 + geo.sheet(1728×920) + 左标题栏 + ScreenFrostFrame。
## 运行（交互预览）：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd
## 截图：
##   godot --path game --resolution 1920x1080 -s res://tools/showcase/party_select_preview.gd -- \
##     --level=res://data/maps/fairy_village_01.json --mode=default --out=C:/tmp/preview.png [--sel=1] [--bg=level_select]
## mode: default | art | briefing | select

const PartyBuilderClass = preload("res://scripts/systems/campaign/party_builder.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const PawnPreviewClass = preload("res://scripts/ui/pawn_preview.gd")
const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const EnemyBriefingClass = preload("res://scripts/systems/campaign/enemy_briefing.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const ChamferStyleClass = preload("res://scripts/ui/chamfer_style_box.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")

const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SANS_FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"
const BG_KEYS: Dictionary = {
	"level_select": "kit.background.level_select", "saves": "kit.background.saves",
	"settings": "kit.background.settings", "codex": "kit.background.codex",
}
const HARD_WARNING_TEXT: String = "在高难度关卡中，请务必根据敌情简报选择合适的人员，并为人员配齐装备。"
const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)
const LEFT_X: float = 56.0
const CONTENT_X: float = 368.0
const CONTENT_RIGHT: float = 1692.0
const DETAIL_X: float = 1006.2857
const DETAIL_Y: float = 48.0
const DETAIL_SIZE: Vector2 = Vector2(685.7143, 750.0)
const DETAIL_CONTENT_POS: Vector2 = Vector2(62.857, 68.0)
const DETAIL_CONTENT_SIZE: Vector2 = Vector2(560.0, 620.0)
const DETAIL_BAR_POS: Vector2 = Vector2(618.0, 106.0)
const DETAIL_BAR_SIZE: Vector2 = Vector2(24.0, 562.0)
const TILE_SIZE: Vector2 = Vector2(196.0, 236.0)
const TILE_GAP: float = 12.0
const GRID_TOP: float = 98.0
const FOOTER_Y: float = 820.0
const FOOTER_BUTTON_H: float = 40.0
const ART_OVERLAY_RECT: Rect2 = Rect2(368.0, 48.0, 622.0, 750.0)

var _serif: Font = null
var _sans: Font = null
var _page: Control = null
var _sheet_body: Control = null
var _builder = null
var _loadouts: Dictionary = {}
var _selected: String = ""
var _selected_tab: String = "main"
var _cards: Dictionary = {}
var _previews: Dictionary = {}
var _card_box: Control = null
var _detail_scroll: ScrollContainer = null
var _detail_content: VBoxContainer = null
var _detail_bar: VScrollBar = null
var _detail_bar_bound: bool = false
var _syncing_scroll: bool = false
var _status_label: Label = null
var _art_overlay: PanelContainer = null
var _art_texture: TextureRect = null
var _art_title: Label = null
var _art_subtitle: Label = null
var _art_meta: Label = null
var _art_button: Button = null
var _briefing_overlay: Control = null
var _briefing_label: Label = null
var _briefing_button: Button = null
var _briefing_data: Dictionary = {}
var _briefing_title: Label = null
var _launch_button: Button = null
var _art_expanded: bool = false


var _bar_poll: float = 0.0


func _process(delta: float) -> bool:
	_bar_poll += delta
	if _bar_poll >= 0.12:
		_bar_poll = 0.0
		if _detail_bar != null and _detail_scroll != null:
			_sync_detail_bar()
	return false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_serif = load(SERIF_FONT_PATH) as Font
	_sans = load(SANS_FONT_PATH) as Font
	var level: String = ""
	var out_path: String = ""
	var mode: String = "default"
	var sel: int = -1
	var bg: String = "level_select"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			level = arg.substr(8)
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--sel="):
			sel = int(arg.substr(6))
		elif arg.begins_with("--bg="):
			bg = arg.substr(5)
	if level.is_empty():
		var graph: CampaignGraph = CampaignGraphClass.new()
		if graph.load_from_file("res://data/campaign/campaign.json"):
			level = graph.default_level_path()
	_builder = PartyBuilderClass.new()
	if level.is_empty() or not _builder.prepare_from_file(level):
		push_error("PartySelectPreview: 关卡读不出来：" + "; ".join(_builder.errors))
		quit(1)
		return
	for config: String in _builder.required_units:
		_loadouts[config] = _builder.default_loadout_of(config)
	_build()
	await process_frame
	await process_frame
	if sel >= 0 and sel < _builder.required_units.size():
		_select_unit(str(_builder.required_units[sel]))
	if mode == "art":
		_select_unit(str(_builder.required_units[sel if sel >= 0 and sel < _builder.required_units.size() else maxi(0, _first_art_index())]))
		_open_artwork()
	elif mode == "briefing":
		_open_briefing()
	elif mode == "select":
		pass
	elif mode == "selftest":
		await _selftest()
		quit(0)
		return
	for i: int in 8:
		await process_frame
	if not out_path.is_empty():
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var err: int = img.save_png(out_path)
		print("PREVIEW ", out_path, " size=", img.get_size(), " err=", err, " level=", level, " units=", _builder.required_units.size(), " high=", _is_high(), " mode=", mode)
		quit(0 if err == OK else 1)
	else:
		print("PREVIEW interactive: level=", level, " units=", _builder.required_units.size(), " high=", _is_high())


func _first_art_index() -> int:
	for i: int in _builder.required_units.size():
		var config: String = str(_builder.required_units[i])
		if _has_art(config):
			return i
	return 0


# ---------------------------------------------------------------- 页面骨架

func _bg_key(bg: String) -> String:
	return str(BG_KEYS.get(bg, "kit.background.level_select"))


var _selected_bg: String = "level_select"


func _build() -> void:
	_selected_bg = "level_select"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--bg="):
			_selected_bg = arg.substr(5)
	_page = Control.new()
	_page.name = "PartySelectPreview"
	_page.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop: TextureRect = TextureRect.new()
	backdrop.name = "Backdrop"
	backdrop.texture = UiStyleClass.ui_texture(_bg_key(_selected_bg))
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center: CenterContainer = CenterContainer.new()
	center.name = "PageCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var sheet: Panel = Panel.new()
	sheet.name = "Sheet"
	sheet.custom_minimum_size = SHEET_SIZE
	sheet.size = SHEET_SIZE
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.add_theme_stylebox_override("panel", UiStyleClass.geo_sheet_style())
	center.add_child(sheet)

	_sheet_body = Control.new()
	_sheet_body.name = "SheetBody"
	_sheet_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(_sheet_body)
	_sheet_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_title_rail()
	_build_roster()
	_build_detail()
	_build_footer()
	_build_art_overlay()

	var frost = ScreenFrostFrameClass.new()
	frost.name = "FrostFrame"
	_page.add_child(frost)
	frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if _is_high():
		_build_briefing()
	if not _builder.required_units.is_empty():
		_select_unit(str(_builder.required_units[0]))


func _is_high() -> bool:
	return _builder.level != null and _builder.level.is_high_difficulty()


func _label(text: String, size: int, color: Color, serif: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = _serif if serif else _sans
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _place(parent: Control, node: Control, pos: Vector2, sz: Vector2) -> Control:
	parent.add_child(node)
	node.position = pos
	node.size = sz
	return node


func _place_label(parent: Control, text: String, size: int, color: Color, pos: Vector2, sz: Vector2,
		serif: bool = false) -> Label:
	var label: Label = _label(text, size, color, serif)
	_place(parent, label, pos, sz)
	return label


func _rule(width: float, height: float, color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.color = color
	rect.custom_minimum_size = Vector2(width, height)
	rect.size = Vector2(width, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _spaced(text: String) -> String:
	var out: String = ""
	for i: int in text.length():
		if i > 0:
			out += " "
		out += text[i]
	return out


func _ink_alpha(a: float) -> Color:
	return Color(UiStyleClass.KIT_INK.r, UiStyleClass.KIT_INK.g, UiStyleClass.KIT_INK.b, a)


# ---------------------------------------------------------------- 左标题栏

func _build_title_rail() -> void:
	var rail: Control = Control.new()
	rail.name = "TitleRail"
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place_label(rail, "S O R T I E   P R E P A R A T I O N", 12, UiStyleClass.GEO_ACCENT,
		Vector2(LEFT_X, 51.0), Vector2(300.0, 18.0))
	var title: Label = _place_label(rail, "出击准备", 72, UiStyleClass.KIT_INK,
		Vector2(LEFT_X, 78.0), Vector2(300.0, 110.0), true)
	var title_h: float = _serif.get_height(72) if _serif != null else 96.0
	title.size = Vector2(300.0, title_h)
	var sub_y: float = 78.0 + title_h + 6.0
	_place_label(rail, "S O R T I E   R O S T E R", 11, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, sub_y), Vector2(300.0, 16.0))
	var rule_y: float = sub_y + 30.0
	_place(rail, _rule(260.0, 1.0, _ink_alpha(0.18)), Vector2(LEFT_X, rule_y), Vector2(260.0, 1.0))

	var cap_y: float = rule_y + 46.0
	_place_label(rail, "出击关卡", 13, UiStyleClass.KIT_INK_DIM, Vector2(LEFT_X, cap_y), Vector2(200.0, 18.0))
	var level_title: String = str(_builder.level.title)
	var title_size: int = 30 if level_title.length() <= 6 else 22
	var level_label: Label = _place_label(rail, level_title, title_size, UiStyleClass.KIT_INK,
		Vector2(LEFT_X, cap_y + 24.0), Vector2(270.0, 44.0), true)
	level_label.clip_text = true
	level_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var grid: Vector2i = _builder.level.grid_size
	_place_label(rail, "地形 %d × %d" % [grid.x, grid.y], 13, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, cap_y + 76.0), Vector2(270.0, 18.0))

	if _is_high():
		_build_warning_strip(rail, Vector2(LEFT_X, cap_y + 112.0), 270.0)

	var back: Button = Button.new()
	back.name = "BackToHome"
	back.text = "返回主页"
	back.position = Vector2(LEFT_X, FOOTER_Y)
	back.size = Vector2(176.0, FOOTER_BUTTON_H)
	back.custom_minimum_size = Vector2(176.0, FOOTER_BUTTON_H)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiStyleClass.apply_geo_button(back, "secondary")
	UiStyleClass.apply_geo_button_icon(back, "kit.icon.back", 16)
	back.add_theme_font_size_override("font_size", 14)
	back.pressed.connect(_preview_action.bind("返回主页"))
	rail.add_child(back)


func _build_warning_strip(parent: Control, pos: Vector2, width: float) -> void:
	var strip: PanelContainer = PanelContainer.new()
	strip.name = "DifficultyWarningStrip"
	var style: StyleBoxTexture = UiStyleClass.kit_full_style("kit.warning_strip", 18.0, 12.0, 18.0, 12.0)
	strip.add_theme_stylebox_override("panel", style)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.position = pos
	strip.custom_minimum_size = Vector2(width, 0.0)
	strip.size = Vector2(width, 112.0)
	parent.add_child(strip)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture("kit.icon.warning")
	icon.custom_minimum_size = Vector2(20.0, 20.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = UiStyleClass.KIT_INK_DANGER
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(_label("高难度提醒", 13, UiStyleClass.KIT_INK_DANGER))
	var body: Label = _label(HARD_WARNING_TEXT, 12, UiStyleClass.KIT_INK_DANGER)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(width - 2.0 * 18.0 - 28.0, 0.0)
	col.add_child(body)


# ---------------------------------------------------------------- 出战名单

func _build_roster() -> void:
	var header: Label = _place_label(_sheet_body, "出战名单", 18, UiStyleClass.KIT_INK,
		Vector2(CONTENT_X, 50.0), Vector2(180.0, 26.0))
	header.add_theme_font_override("font", _serif)
	_place(_sheet_body, _rule(612.0, 1.0, _ink_alpha(0.16)), Vector2(CONTENT_X, 82.0), Vector2(612.0, 1.0))
	_card_box = Control.new()
	_card_box.name = "Roster"
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_card_box)
	_card_box.position = Vector2(CONTENT_X, GRID_TOP)
	var count: int = _builder.required_units.size()
	for index: int in count:
		var config: String = str(_builder.required_units[index])
		_add_card(config, index)
	var remainder: int = count % 3
	if remainder != 0 and count > 0:
		for i: int in 3 - remainder:
			_add_empty_slot(count + i)


func _grid_pos(index: int) -> Vector2:
	var col: int = index % 3
	var row: int = index / 3
	return Vector2(col * (TILE_SIZE.x + TILE_GAP), row * (TILE_SIZE.y + TILE_GAP))


## 右上切角方角矩形（与 geo.sheet / 战斗次级面板同一设计语言）：替换所有预览里的圆角矩形。
func _chamfer(bg: Color, border: Color, border_width: float, cut: float, pad_x: float = 0.0,
		pad_y: float = 0.0, frost: float = 0.55, frost_width: float = 1.0) -> StyleBox:
	var style: StyleBox = ChamferStyleClass.new()
	style.set("bg_color", bg)
	style.set("border_color", border)
	style.set("border_width", border_width)
	style.set("cut_size", cut)
	style.set("frost_color", Color(1.0, 1.0, 1.0, frost))
	style.set("frost_width", frost_width)
	style.set("show_frost", frost > 0.001 and frost_width > 0.001)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


func _card_style(selected: bool, hovered: bool = false) -> StyleBox:
	if selected:
		return _chamfer(Color(0.985, 0.995, 1.0, 0.92), UiStyleClass.GEO_ACCENT, 2.0, 16.0, 0.0, 0.0, 0.70, 1.0)
	return _chamfer(Color(0.95, 0.975, 1.0, 0.74 if hovered else 0.56),
		Color(0.48, 0.66, 0.82, 0.98 if hovered else 0.66), 1.0, 16.0, 0.0, 0.0, 0.50 if hovered else 0.35, 1.0)


func _add_card(config: String, index: int) -> void:
	var summary: Dictionary = _builder.unit_summary(config)
	var card: Button = Button.new()
	card.name = "Card_" + config
	card.text = ""
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.position = _grid_pos(index)
	card.size = TILE_SIZE
	card.custom_minimum_size = TILE_SIZE
	card.add_theme_stylebox_override("normal", _card_style(false))
	card.add_theme_stylebox_override("hover", _card_style(false, true))
	card.add_theme_stylebox_override("pressed", _card_style(true))
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(_select_unit.bind(config))
	_card_box.add_child(card)
	_cards[config] = card

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body: VBoxContainer = VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 3)
	margin.add_child(body)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	body.add_child(top)
	var element: String = str(summary.get("element", ""))
	var pill: PanelContainer = UiStyleClass.kit_pill(UiStyleClass.element_name(element), Color.WHITE,
		UiStyleClass.element_icon_key(element), UiStyleClass.element_color(element))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(pill)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fill)

	var stage: Control = Control.new()
	stage.custom_minimum_size = Vector2(TILE_SIZE.x - 20.0, 112.0)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(stage)
	var pawn: Dictionary = summary.get("pawn", {}) as Dictionary
	if not pawn.is_empty():
		var preview = PawnPreviewClass.new()
		preview.setup(pawn)
		stage.add_child(preview)
		_fit_preview(preview, stage)
		_previews[config] = preview
		var rotate: Button = Button.new()
		rotate.name = "Rotate"
		rotate.text = "↻"
		rotate.tooltip_text = "旋转 前 右 后 左"
		rotate.focus_mode = Control.FOCUS_NONE
		rotate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rotate.custom_minimum_size = Vector2(24.0, 24.0)
		rotate.size = Vector2(24.0, 24.0)
		rotate.add_theme_font_size_override("font_size", 14)
		rotate.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
		rotate.add_theme_color_override("font_hover_color", UiStyleClass.GEO_ACCENT)
		rotate.add_theme_color_override("font_pressed_color", UiStyleClass.GEO_ACCENT)
		rotate.add_theme_stylebox_override("normal", _rotate_style(false))
		rotate.add_theme_stylebox_override("hover", _rotate_style(true))
		rotate.add_theme_stylebox_override("pressed", _rotate_style(true))
		rotate.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		rotate.pressed.connect(func() -> void:
			(preview as Node2D).rotate_next()
			_fit_preview(preview, stage))
		top.add_child(rotate)

	body.add_child(_card_caption(str(summary.get("name_en", "")), 9, UiStyleClass.KIT_INK_DIM))
	var cn: Label = _card_caption(_display_name_of(summary, config), 15, UiStyleClass.KIT_INK)
	cn.clip_text = true
	cn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(cn)
	var cell: Vector2i = summary.get("cell", Vector2i.ZERO)
	body.add_child(_card_caption("%s   出生 %d, %d" % [str(summary.get("role", "")), cell.x, cell.y], 10,
		UiStyleClass.KIT_INK_DIM))


func _rotate_style(hovered: bool) -> StyleBox:
	return _chamfer(Color(1.0, 1.0, 1.0, 0.86 if hovered else 0.62),
		UiStyleClass.GEO_ACCENT if hovered else Color(0.50, 0.66, 0.80, 0.85), 1.0, 6.0, 2.0, 1.0, 0.35, 1.0)


func _display_name_of(summary: Dictionary, config: String) -> String:
	var codex_v: Variant = summary.get("codex", null)
	if codex_v is Dictionary:
		var dn: String = str((codex_v as Dictionary).get("display_name", ""))
		if not dn.is_empty():
			return dn
	return str(summary.get("name", config))


func _card_caption(text: String, size: int, color: Color) -> Label:
	var label: Label = _label(text, size, color)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size = Vector2(1.0, 0.0)
	return label


func _fit_preview(preview: Node2D, stage: Control) -> void:
	var rect: Rect2 = preview.pawn.canvas_rect() if preview.pawn != null else Rect2()
	var scale_factor: float = 100.0 / maxf(rect.size.y, 1.0)
	preview.scale = Vector2(scale_factor, scale_factor)
	preview.position = Vector2(stage.custom_minimum_size.x * 0.5, stage.custom_minimum_size.y - 4.0)


func _add_empty_slot(index: int) -> void:
	var slot: Control = Control.new()
	slot.name = "EmptySlot"
	slot.position = _grid_pos(index)
	slot.size = TILE_SIZE
	slot.custom_minimum_size = TILE_SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.draw.connect(func() -> void: _draw_empty_slot(slot))
	_card_box.add_child(slot)
	var label: Label = _label("空位", 12, UiStyleClass.KIT_INK_FAINT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(slot, label, Vector2.ZERO, TILE_SIZE)


func _draw_empty_slot(slot: Control) -> void:
	var rect: Rect2 = Rect2(Vector2(6.0, 6.0), slot.size - Vector2(12.0, 12.0))
	var pts: PackedVector2Array = _chamfer_rect_points(rect, 16.0)
	var col: Color = Color(0.06, 0.17, 0.27, 0.32)
	for i: int in range(0, pts.size() - 1, 2):
		slot.draw_line(pts[i], pts[i + 1], col, 1.2, true)


func _chamfer_rect_points(rect: Rect2, cut: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	_append_edge(pts, Vector2(x0, y0), Vector2(x1 - cut, y0))
	_append_edge(pts, Vector2(x1 - cut, y0), Vector2(x1, y0 + cut))
	_append_edge(pts, Vector2(x1, y0 + cut), Vector2(x1, y1))
	_append_edge(pts, Vector2(x1, y1), Vector2(x0, y1))
	_append_edge(pts, Vector2(x0, y1), Vector2(x0, y0))
	pts.append(pts[0])
	return pts


func _round_rect_points(rect: Rect2, r: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	var corners: Array = [
		[Vector2(x0 + r, y0 + r), PI, PI * 1.5],
		[Vector2(x1 - r, y0 + r), PI * 1.5, TAU],
		[Vector2(x1 - r, y1 - r), 0.0, PI * 0.5],
		[Vector2(x0 + r, y1 - r), PI * 0.5, PI],
	]
	_append_edge(pts, Vector2(x0 + r, y0), Vector2(x1 - r, y0))
	_append_arc(pts, corners[1], r)
	_append_edge(pts, Vector2(x1, y0 + r), Vector2(x1, y1 - r))
	_append_arc(pts, corners[2], r)
	_append_edge(pts, Vector2(x1 - r, y1), Vector2(x0 + r, y1))
	_append_arc(pts, corners[3], r)
	_append_edge(pts, Vector2(x0, y1 - r), Vector2(x0, y0 + r))
	_append_arc(pts, corners[0], r)
	pts.append(pts[0])
	return pts


func _append_edge(pts: PackedVector2Array, a: Vector2, b: Vector2) -> void:
	var steps: int = maxi(2, int(a.distance_to(b) / 7.0))
	for i: int in steps:
		pts.append(a.lerp(b, float(i) / float(steps)))


func _append_arc(pts: PackedVector2Array, spec: Array, r: float) -> void:
	var center: Vector2 = spec[0] as Vector2
	var a0: float = float(spec[1])
	var a1: float = float(spec[2])
	for i: int in 5:
		var a: float = lerpf(a0, a1, float(i) / 4.0)
		pts.append(center + Vector2(cos(a), sin(a)) * r)


# ---------------------------------------------------------------- 右侧档案卷宗

func _build_detail() -> void:
	var panel: Control = Control.new()
	panel.name = "DetailPanel"
	panel.position = Vector2(DETAIL_X, DETAIL_Y)
	panel.size = DETAIL_SIZE
	panel.custom_minimum_size = DETAIL_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(panel)
	var frame: TextureRect = TextureRect.new()
	frame.name = "DossierFrame"
	frame.texture = UiStyleClass.ui_texture("kit.codex_dossier")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(frame)
	frame.position = Vector2.ZERO
	frame.size = DETAIL_SIZE

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.name = "DetailScroll"
	_detail_scroll.position = DETAIL_CONTENT_POS
	_detail_scroll.size = DETAIL_CONTENT_SIZE
	_detail_scroll.custom_minimum_size = DETAIL_CONTENT_SIZE
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_detail_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.add_child(_detail_scroll)
	_detail_content = VBoxContainer.new()
	_detail_content.name = "DetailContent"
	_detail_content.custom_minimum_size.x = DETAIL_CONTENT_SIZE.x
	_detail_content.add_theme_constant_override("separation", 0)
	_detail_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_scroll.add_child(_detail_content)

	_detail_bar = VScrollBar.new()
	_detail_bar.name = "DetailScrollBar"
	_detail_bar.position = DETAIL_BAR_POS
	_detail_bar.size = DETAIL_BAR_SIZE
	_detail_bar.custom_minimum_size = DETAIL_BAR_SIZE
	_detail_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_bar.add_theme_stylebox_override("scroll", UiStyleClass.kit_scroll_track_style())
	_detail_bar.add_theme_stylebox_override("scroll_focus", UiStyleClass.kit_scroll_track_style())
	_detail_bar.add_theme_stylebox_override("grabber", UiStyleClass.kit_scroll_grabber_style("normal"))
	_detail_bar.add_theme_stylebox_override("grabber_highlight", UiStyleClass.kit_scroll_grabber_style("hover"))
	_detail_bar.add_theme_stylebox_override("grabber_pressed", UiStyleClass.kit_scroll_grabber_style("pressed"))
	_detail_bar.modulate = Color(0.55, 0.67, 0.80, 0.95)
	_detail_bar.value_changed.connect(_on_detail_bar_changed)
	panel.add_child(_detail_bar)
	call_deferred("_bind_detail_scroll")


func _bind_detail_scroll() -> void:
	if _detail_scroll == null or _detail_bar == null:
		return
	if not _detail_bar_bound:
		var vbar: VScrollBar = _detail_scroll.get_v_scroll_bar()
		vbar.value_changed.connect(_on_builtin_scroll_changed)
		_detail_bar_bound = true
	_sync_detail_bar()
	call_deferred("_sync_detail_bar")


func _on_builtin_scroll_changed(_value: float) -> void:
	_sync_detail_bar()


func _on_detail_bar_changed(value: float) -> void:
	if _syncing_scroll or _detail_scroll == null:
		return
	_syncing_scroll = true
	_detail_scroll.scroll_vertical = int(round(value))
	_syncing_scroll = false


func _sync_detail_bar() -> void:
	if _detail_scroll == null or _detail_bar == null:
		return
	var vbar: VScrollBar = _detail_scroll.get_v_scroll_bar()
	_syncing_scroll = true
	_detail_bar.max_value = maxf(vbar.max_value, 1.0)
	_detail_bar.page = maxf(vbar.page, 1.0)
	_detail_bar.value = vbar.value
	_detail_bar.visible = vbar.max_value > vbar.page + 0.5
	_syncing_scroll = false


func _section_caption(text: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var label: Label = _label(text, 12, UiStyleClass.KIT_INK_DIM)
	row.add_child(label)
	var line: ColorRect = _rule(1.0, 1.0, _ink_alpha(0.16))
	line.custom_minimum_size.x = 1.0
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


func _fill_detail(config: String) -> void:
	for child: Node in _detail_content.get_children():
		_detail_content.remove_child(child)
		child.queue_free()
	if config.is_empty() or not _builder.required_units.has(config):
		return
	var summary: Dictionary = _builder.unit_summary(config)
	var loadout: Dictionary = _loadouts.get(config, {}) as Dictionary
	var accent: Color = UiStyleClass.element_color(str(summary.get("element", "")))

	# 头部：名字 / 英文 / 元素胶囊
	var header_margin: MarginContainer = MarginContainer.new()
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_theme_constant_override("margin_left", 24)
	header_margin.add_theme_constant_override("margin_right", 24)
	header_margin.add_theme_constant_override("margin_top", 4)
	_detail_content.add_child(header_margin)
	var header_col: VBoxContainer = VBoxContainer.new()
	header_col.add_theme_constant_override("separation", 2)
	header_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_child(header_col)
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_col.add_child(header_row)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(names)
	var disp_name: String = _display_name_of(summary, config)
	var name_size: int = 30 if disp_name.length() <= 10 else 24
	names.add_child(_label(disp_name, name_size, UiStyleClass.KIT_INK, true))
	names.add_child(_label(_spaced(str(summary.get("name_en", ""))), 9, UiStyleClass.KIT_INK_DIM))
	var element: String = str(summary.get("element", ""))
	if not element.is_empty():
		var pill: PanelContainer = UiStyleClass.kit_pill(UiStyleClass.element_name(element), Color.WHITE,
			UiStyleClass.element_icon_key(element), accent)
		pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		header_row.add_child(pill)

	# 数值（与图鉴卷宗同款：图标 + 标签 + 数值）
	var stats: GridContainer = GridContainer.new()
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_theme_constant_override("v_separation", 4)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_col.add_child(stats)
	var level1: Dictionary = summary.get("level1", {}) as Dictionary
	var level2: Dictionary = summary.get("level2", {}) as Dictionary
	var entries: Array = [
		["kit.icon.stat_hp", "HP", level1.get("HP", 0)], ["kit.icon.stat_speed", "SPEED", level1.get("SPEED", 0)],
		["kit.icon.stat_shoot", "SHOOT", level1.get("SHOOT", 0)], ["kit.icon.stat_strike", "STRIKE", level1.get("STRIKE", 0)],
		["kit.icon.stat_will", "WILL", level1.get("WILL", 0)], ["kit.icon.stat_motive", "MOTIVE", level1.get("MOTIVE", 0)],
		["kit.icon.stat_def", "DEF", level2.get("DEF", 0)],
	]
	for entry: Array in entries:
		stats.add_child(_stat_cell(str(entry[0]), str(entry[1]), _number_text(entry[2])))
	var divider: TextureRect = TextureRect.new()
	divider.texture = UiStyleClass.ui_texture("kit.divider")
	divider.custom_minimum_size = Vector2(560.0 - 48.0, 14.0)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	divider.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_col.add_child(divider)

	# 装备（浅玻璃选择器；点击弹出浅玻璃列表）
	var loadout_margin: MarginContainer = MarginContainer.new()
	loadout_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loadout_margin.add_theme_constant_override("margin_left", 24)
	loadout_margin.add_theme_constant_override("margin_right", 24)
	loadout_margin.add_theme_constant_override("margin_top", 4)
	_detail_content.add_child(loadout_margin)
	var loadout_col: VBoxContainer = VBoxContainer.new()
	loadout_col.add_theme_constant_override("separation", 5)
	loadout_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loadout_margin.add_child(loadout_col)
	loadout_col.add_child(_section_caption("装备"))
	var specs: Array = [["main", "主武器", WidgetsClass.weapon_ids()], ["side", "副武器", [""] + WidgetsClass.weapon_ids()],
		["armor", "护甲", [""] + WidgetsClass.equipment_ids("armor")], ["gear", "小道具", [""] + WidgetsClass.equipment_ids("gear")]]
	for spec: Array in specs:
		var slot: String = str(spec[0])
		var ids: Array = spec[2] as Array
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		loadout_col.add_child(row)
		var caption: Label = _label(str(spec[1]), 12, UiStyleClass.KIT_INK_DIM)
		caption.custom_minimum_size = Vector2(52.0, 0.0)
		row.add_child(caption)
		var current_v: Variant = loadout.get(slot, "")
		var current: String = "" if current_v == null else str(current_v)
		if not ids.has(current):
			current = ""
		var display: String = "无" if current.is_empty() else WidgetsClass.display_name_of(slot, current)
		var selector: Button = _selector_button(display)
		selector.name = "Selector_" + slot
		selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(selector)
		var popup: PopupMenu = _picker_popup(ids, slot, current)
		selector.add_child(popup)
		selector.pressed.connect(func() -> void:
			popup.size = Vector2i(maxi(int(selector.size.x), 220), 0)
			popup.popup(Rect2i(Vector2i(int(selector.global_position.x), int(selector.global_position.y + selector.size.y + 2.0)), Vector2i(maxi(int(selector.size.x), 220), 0)))
			)
		popup.id_pressed.connect(_on_picker_picked.bind(config, slot, ids))

	# 技能（浅玻璃 + 白框技能图标，与图鉴技能条同语言；保留完整描述）
	var skill_margin: MarginContainer = MarginContainer.new()
	skill_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_margin.add_theme_constant_override("margin_left", 24)
	skill_margin.add_theme_constant_override("margin_right", 24)
	skill_margin.add_theme_constant_override("margin_top", 10)
	_detail_content.add_child(skill_margin)
	var skill_col: VBoxContainer = VBoxContainer.new()
	skill_col.add_theme_constant_override("separation", 8)
	skill_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_margin.add_child(skill_col)
	skill_col.add_child(_section_caption("技能"))
	var skills: Array = summary.get("skills", []) as Array
	if skills.is_empty():
		skill_col.add_child(_label("（暂无技能）", 12, UiStyleClass.KIT_INK_DIM))
	else:
		for raw_skill: Variant in skills:
			if raw_skill is Dictionary:
				skill_col.add_child(_skill_row(raw_skill as Dictionary, accent))

	# 配装详情（替代默认 TabContainer：浅玻璃分段 + 信息片）
	var tab_margin: MarginContainer = MarginContainer.new()
	tab_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_margin.add_theme_constant_override("margin_left", 24)
	tab_margin.add_theme_constant_override("margin_right", 24)
	tab_margin.add_theme_constant_override("margin_top", 10)
	tab_margin.add_theme_constant_override("margin_bottom", 8)
	_detail_content.add_child(tab_margin)
	var tab_col: VBoxContainer = VBoxContainer.new()
	tab_col.add_theme_constant_override("separation", 6)
	tab_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_margin.add_child(tab_col)
	tab_col.add_child(_build_loadout_tabs(config, loadout))

	var foot_margin: MarginContainer = MarginContainer.new()
	foot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot_margin.add_theme_constant_override("margin_left", 24)
	foot_margin.add_theme_constant_override("margin_right", 24)
	foot_margin.add_theme_constant_override("margin_bottom", 10)
	_detail_content.add_child(foot_margin)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot_margin.add_child(foot)
	var cell: Vector2i = summary.get("cell", Vector2i.ZERO)
	foot.add_child(_label("出生位置 %d, %d" % [cell.x, cell.y], 12, UiStyleClass.KIT_INK_DIM))
	if not _builder.auto_units.has(config):
		foot.add_child(UiStyleClass.kit_pill("可配装", Color.WHITE))
	else:
		foot.add_child(UiStyleClass.kit_pill("系统自动加入", Color(0.90, 0.96, 1.0), "kit.icon.lock", UiStyleClass.GEO_ACCENT))
	detail_scroll_reset()


func detail_scroll_reset() -> void:
	if _detail_scroll != null:
		_detail_scroll.scroll_vertical = 0
	call_deferred("_bind_detail_scroll")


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
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", -4)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	texts.add_child(_label(caption, 9, UiStyleClass.KIT_INK_DIM))
	texts.add_child(_label(value, 16, UiStyleClass.KIT_INK))
	return row


func _selector_button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text + "    ▾"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 32.0)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_hover_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_pressed_color", UiStyleClass.KIT_INK)
	button.add_theme_stylebox_override("normal", _selector_style(false, false))
	button.add_theme_stylebox_override("hover", _selector_style(true, false))
	button.add_theme_stylebox_override("pressed", _selector_style(true, true))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", _selector_style(false, false))
	return button


func _selector_style(hovered: bool, pressed: bool) -> StyleBox:
	var bg: Color = Color(0.97, 0.99, 1.0, 0.84 if hovered else 0.60)
	if pressed:
		bg = Color(0.90, 0.95, 0.99, 0.88)
	return _chamfer(bg, UiStyleClass.GEO_ACCENT if hovered else Color(0.50, 0.66, 0.80, 0.78),
		1.0, 7.0, 12.0, 5.0, 0.40 if hovered else 0.22, 1.0)


func _picker_popup(ids: Array, slot: String, current: String) -> PopupMenu:
	var popup: PopupMenu = PopupMenu.new()
	popup.name = "PickerPopup"
	popup.add_theme_stylebox_override("panel", _popup_panel_style())
	popup.add_theme_stylebox_override("hover", _popup_hover_style())
	popup.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
	popup.add_theme_color_override("font_hover_color", UiStyleClass.KIT_INK)
	popup.add_theme_color_override("font_disabled_color", UiStyleClass.KIT_INK_FAINT)
	popup.add_theme_font_size_override("font_size", 13)
	popup.add_theme_constant_override("v_separation", 4)
	for index: int in ids.size():
		var id: String = str(ids[index])
		popup.add_item("无" if id.is_empty() else WidgetsClass.display_name_of(slot, id), index)
		popup.set_item_metadata(index, id)
	return popup


func _popup_panel_style() -> StyleBox:
	return _chamfer(Color(0.965, 0.985, 1.0, 0.985), Color(0.48, 0.66, 0.82, 0.88), 1.0, 10.0, 8.0, 6.0, 0.55, 1.0)


func _popup_hover_style() -> StyleBox:
	return _chamfer(Color(0.86, 0.94, 0.99, 0.96), Color(0, 0, 0, 0), 0.0, 6.0, 8.0, 3.0, 0.0, 0.0)


func _on_picker_picked(id: int, config: String, slot: String, ids: Array) -> void:
	if id < 0 or id >= ids.size():
		return
	var loadout: Dictionary = _loadouts.get(config, {}) as Dictionary
	loadout[slot] = str(ids[id])
	_loadouts[config] = loadout
	_fill_detail(config)
	_set_status("装备已就绪  可以出击", UiStyleClass.KIT_INK_DIM)


func _skill_row(skill: Dictionary, accent: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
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
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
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
	title_row.add_child(_label(str(skill.get("name", "")), 16, UiStyleClass.KIT_INK, true))
	var cd_value: String = str(skill.get("cd", "PASSIVE"))
	var passive: bool = cd_value.to_upper() == "PASSIVE"
	title_row.add_child(UiStyleClass.kit_pill("被动" if passive else "主动", Color.WHITE))
	if not passive:
		title_row.add_child(UiStyleClass.kit_pill("CD " + cd_value, Color(0.90, 0.95, 1.0)))
	title_row.add_child(UiStyleClass.kit_pill(WidgetsClass.ap_text(skill.get("ap", 0)), Color.WHITE))
	var desc: Label = _label(str(skill.get("description", "")), 12, UiStyleClass.KIT_INK_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(430.0, 0.0)
	text_col.add_child(desc)
	return row


func _build_loadout_tabs(config: String, loadout: Dictionary) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 16)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tabs)
	var specs: Array = [["main", "主武器"], ["side", "副武器"], ["armor", "护甲"], ["gear", "小道具"]]
	var active_slot: String = _selected_tab
	for spec: Array in specs:
		var slot: String = str(spec[0])
		var tab: VBoxContainer = VBoxContainer.new()
		tab.add_theme_constant_override("separation", 2)
		tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tabs.add_child(tab)
		var active: bool = slot == active_slot
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_font_override("font", _sans)
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_color_override("font_color", UiStyleClass.KIT_INK if active else UiStyleClass.KIT_INK_DIM)
		button.add_theme_color_override("font_hover_color", UiStyleClass.GEO_ACCENT)
		button.add_theme_color_override("font_pressed_color", UiStyleClass.GEO_ACCENT)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(_on_tab_pressed.bind(slot))
		tab.add_child(button)
		var line: ColorRect = _rule(24.0, 2.0, UiStyleClass.GEO_ACCENT if active else Color(0, 0, 0, 0))
		tab.add_child(line)
	var info_panel: PanelContainer = PanelContainer.new()
	info_panel.name = "TabInfoPanel"
	info_panel.add_theme_stylebox_override("panel", _info_style())
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(info_panel)
	var id: String = str(loadout.get(active_slot, ""))
	var text: String = "无" if id.is_empty() else (
		WidgetsClass.weapon_info_text(id) if active_slot in ["main", "side"] else WidgetsClass.equipment_info_text(id))
	var info: Label = _label(text, 12, UiStyleClass.KIT_INK_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(info)
	return box


func _info_style() -> StyleBox:
	return _chamfer(Color(0.97, 0.99, 1.0, 0.46), Color(0.55, 0.70, 0.83, 0.62), 1.0, 10.0, 12.0, 8.0, 0.30, 1.0)


func _on_tab_pressed(slot: String) -> void:
	_selected_tab = slot
	_fill_detail(_selected)


# ---------------------------------------------------------------- 底栏

func _build_footer() -> void:
	_status_label = _place_label(_sheet_body, "装备已就绪  可以出击", 12, UiStyleClass.KIT_INK_DIM,
		Vector2(CONTENT_X, FOOTER_Y + 12.0), Vector2(700.0, 20.0))
	_launch_button = Button.new()
	_launch_button.name = "Launch"
	_launch_button.text = "出击"
	_launch_button.focus_mode = Control.FOCUS_NONE
	_launch_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_launch_button.custom_minimum_size = Vector2(156.0, FOOTER_BUTTON_H)
	_launch_button.size = Vector2(156.0, FOOTER_BUTTON_H)
	UiStyleClass.apply_geo_button(_launch_button, "primary")
	_launch_button.add_theme_font_size_override("font_size", 18)
	_launch_button.pressed.connect(_preview_action.bind("出击"))
	_sheet_body.add_child(_launch_button)

	_art_button = Button.new()
	_art_button.name = "ArtToggle"
	_art_button.text = "切换立绘"
	_art_button.focus_mode = Control.FOCUS_NONE
	_art_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_art_button.custom_minimum_size = Vector2(120.0, FOOTER_BUTTON_H)
	_art_button.size = Vector2(120.0, FOOTER_BUTTON_H)
	UiStyleClass.apply_geo_button(_art_button, "secondary")
	_art_button.add_theme_font_size_override("font_size", 14)
	_art_button.pressed.connect(_toggle_artwork)
	_sheet_body.add_child(_art_button)

	if _is_high():
		_briefing_button = Button.new()
		_briefing_button.name = "BriefingButton"
		_briefing_button.text = "敌情简报"
		_briefing_button.focus_mode = Control.FOCUS_NONE
		_briefing_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_briefing_button.custom_minimum_size = Vector2(128.0, FOOTER_BUTTON_H)
		_briefing_button.size = Vector2(128.0, FOOTER_BUTTON_H)
		UiStyleClass.apply_geo_button(_briefing_button, "danger")
		UiStyleClass.apply_geo_button_icon(_briefing_button, "kit.icon.warning", 16)
		_briefing_button.add_theme_font_size_override("font_size", 14)
		_briefing_button.pressed.connect(_open_briefing)
		_sheet_body.add_child(_briefing_button)
	_layout_footer_buttons()


func _layout_footer_buttons() -> void:
	var x: float = CONTENT_RIGHT
	if _launch_button != null:
		x -= _launch_button.custom_minimum_size.x
		_launch_button.position = Vector2(x, FOOTER_Y)
		x -= 12.0
	if _art_button != null and _art_button.visible:
		x -= _art_button.custom_minimum_size.x
		_art_button.position = Vector2(x, FOOTER_Y)
		x -= 12.0
	if _briefing_button != null:
		x -= _briefing_button.custom_minimum_size.x
		_briefing_button.position = Vector2(x, FOOTER_Y)
		x -= 12.0


func _set_status(text: String, color: Color) -> void:
	if _status_label != null:
		_status_label.text = text
		_status_label.add_theme_color_override("font_color", color)


func _preview_action(action: String) -> void:
	_set_status("预览模式：%s（未接生产流程）" % action, UiStyleClass.KIT_INK)


# ---------------------------------------------------------------- 立绘预览

func _build_art_overlay() -> void:
	_art_overlay = PanelContainer.new()
	_art_overlay.name = "ArtOverlay"
	_art_overlay.visible = false
	_art_overlay.position = ART_OVERLAY_RECT.position
	_art_overlay.size = ART_OVERLAY_RECT.size
	_art_overlay.custom_minimum_size = ART_OVERLAY_RECT.size
	_art_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_art_overlay.add_theme_stylebox_override("panel",
		_chamfer(Color(0.955, 0.98, 1.0, 0.975), Color(0.80, 0.89, 0.96, 0.98), 1.0, 24.0, 0.0, 0.0, 0.55, 1.0))
	_sheet_body.add_child(_art_overlay)
	var body: Control = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_overlay.add_child(body)
	_place_label(body, "A R T   G A L L E R Y", 11, UiStyleClass.GEO_ACCENT,
		Vector2(28.0, 24.0), Vector2(300.0, 16.0))
	_art_title = _place_label(body, "", 30, UiStyleClass.KIT_INK, Vector2(28.0, 44.0), Vector2(566.0, 44.0), true)
	_art_subtitle = _place_label(body, "", 10, UiStyleClass.KIT_INK_DIM, Vector2(30.0, 90.0), Vector2(560.0, 16.0))
	# 立绘展示板：浅玻璃托板 + 大尺寸立绘（透明边裁切后 contain），不再套横版画框压缩立绘
	var plate: PanelContainer = PanelContainer.new()
	plate.name = "ArtPlate"
	plate.position = Vector2(24.0, 122.0)
	plate.size = Vector2(574.0, 518.0)
	plate.custom_minimum_size = Vector2(574.0, 518.0)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel",
		_chamfer(Color(0.985, 0.995, 1.0, 0.64), Color(0.66, 0.79, 0.90, 0.80), 1.0, 16.0, 14.0, 14.0, 0.45, 1.0))
	body.add_child(plate)
	_art_texture = TextureRect.new()
	_art_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(_art_texture)
	_art_meta = _place_label(body, "", 13, UiStyleClass.KIT_INK_DIM, Vector2(30.0, 660.0), Vector2(560.0, 24.0))


func _has_art(config: String) -> bool:
	var summary: Dictionary = _builder.unit_summary(config)
	var avatar: String = str(summary.get("avatar", ""))
	var path: String = "res://assets/ui/avatar/full_pic_in_scenerio/%s.png" % avatar
	return not avatar.is_empty() and ResourceLoader.exists(path) and not _builder.auto_units.has(config)


func _update_artwork(config: String) -> void:
	var has_art: bool = _has_art(config)
	if _art_button != null:
		_art_button.visible = has_art
	_layout_footer_buttons()
	if has_art:
		var summary: Dictionary = _builder.unit_summary(config)
		var avatar: String = str(summary.get("avatar", ""))
		var path: String = "res://assets/ui/avatar/full_pic_in_scenerio/%s.png" % avatar
		_art_texture.texture = _cropped_art(path)
		var disp_art: String = _display_name_of(summary, config)
		_art_title.text = disp_art
		var _en: String = str(summary.get("name_en", ""))
		_art_subtitle.text = _spaced(_en)
		_art_meta.text = "元素  %s    定位  %s    出生位置  %d, %d" % [
			UiStyleClass.element_name(str(summary.get("element", ""))), str(summary.get("role", "")),
			(int((summary.get("cell", Vector2i.ZERO) as Vector2i).x)), int((summary.get("cell", Vector2i.ZERO) as Vector2i).y)]
	else:
		_art_texture.texture = null
		if _art_expanded:
			_close_artwork()


func _cropped_art(path: String) -> Texture2D:
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image == null:
		return texture
	var used: Rect2i = image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0 or used.size == image.get_size():
		return texture
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(used)
	return atlas


func _toggle_artwork() -> void:
	if _art_button != null and not _art_button.visible:
		return
	if _art_expanded:
		_close_artwork()
	else:
		_open_artwork()


func _open_artwork() -> void:
	if not _has_art(_selected):
		return
	_art_expanded = true
	_art_overlay.visible = true
	_art_overlay.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(_art_overlay, "modulate:a", 1.0, 0.18)
	if _art_button != null:
		_art_button.text = "收起立绘"
	_layout_footer_buttons()


func _close_artwork() -> void:
	_art_expanded = false
	_art_overlay.visible = false
	_art_overlay.modulate.a = 1.0
	if _art_button != null:
		_art_button.text = "切换立绘"
	_layout_footer_buttons()


# ---------------------------------------------------------------- 敌情简报（高难度）

func _build_briefing() -> void:
	_briefing_overlay = Control.new()
	_briefing_overlay.name = "BriefingOverlay"
	_briefing_overlay.visible = false
	_page.add_child(_briefing_overlay)
	_briefing_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_briefing_overlay.z_index = 60
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.05, 0.09, 0.14, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_briefing_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_briefing_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "BriefingPanel"
	panel.custom_minimum_size = Vector2(900.0, 482.0)
	panel.size = Vector2(900.0, 482.0)
	var style: StyleBoxTexture = UiStyleClass.kit_full_style("kit.modal_panel_danger", 68.0, 48.0, 68.0, 40.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_briefing_title = _label("敌情简报", 30, UiStyleClass.KIT_INK_DANGER, true)
	head.add_child(_briefing_title)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(fill)
	var en: Label = _label("E N E M Y   B R I E F I N G", 10, Color(0.50, 0.16, 0.18, 0.9))
	en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(en)
	var rule: ColorRect = _rule(764.0, 1.0, Color(0.43, 0.11, 0.14, 0.28))
	col.add_child(rule)
	_briefing_label = _label("", 15, UiStyleClass.KIT_INK)
	_briefing_label.name = "BriefingText"
	_briefing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_briefing_label.custom_minimum_size = Vector2(764.0, 240.0)
	_briefing_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_briefing_label)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var fill2: Control = Control.new()
	fill2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(fill2)
	var close: Button = Button.new()
	close.name = "BriefingClose"
	close.text = "关闭"
	close.focus_mode = Control.FOCUS_NONE
	close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close.custom_minimum_size = Vector2(128.0, 40.0)
	close.size = Vector2(128.0, 40.0)
	UiStyleClass.apply_geo_button(close, "danger")
	close.add_theme_font_size_override("font_size", 15)
	close.pressed.connect(_close_briefing)
	row.add_child(close)


func _open_briefing() -> void:
	if _briefing_overlay == null:
		return
	if _briefing_data.is_empty():
		_briefing_data = EnemyBriefingClass.build(_builder.level)
	if bool(_briefing_data.get("ok", false)):
		_briefing_label.text = str(_briefing_data.get("text", ""))
	else:
		_briefing_label.text = "敌情简报生成失败：" + str(_briefing_data.get("error", ""))
	_briefing_overlay.visible = true


func _close_briefing() -> void:
	if _briefing_overlay != null:
		_briefing_overlay.visible = false


# ---------------------------------------------------------------- 选择与刷新

func _select_unit(config: String) -> void:
	if config.is_empty() or not _builder.required_units.has(config):
		return
	if config == _selected:
		return
	_selected = config
	_refresh_card_styles()
	_fill_detail(config)
	_update_artwork(config)
	if _status_label != null:
		_set_status("装备已就绪  可以出击", UiStyleClass.KIT_INK_DIM)


func _refresh_card_styles() -> void:
	for config: String in _cards.keys():
		var card: Button = _cards[config] as Button
		var selected: bool = config == _selected
		card.add_theme_stylebox_override("normal", _card_style(selected))
		card.add_theme_stylebox_override("hover", _card_style(selected, not selected))
		card.add_theme_stylebox_override("pressed", _card_style(true))


func _number_text(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		var number: float = value as float
		if is_equal_approx(number, roundf(number)):
			return str(int(roundf(number)))
		return str(snappedf(number, 0.01))
	return str(value)


func _selftest() -> void:
	if _builder.required_units.is_empty():
		print("SELFTEST skip: no units")
		return
	var cfg: String = str(_builder.required_units[0])
	_select_unit(cfg)
	_on_tab_pressed("armor")
	_on_tab_pressed("gear")
	var ids: Array = [""] + WidgetsClass.weapon_ids()
	var old_side: String = str((_loadouts.get(cfg, {}) as Dictionary).get("side", ""))
	_on_picker_picked(1 if ids.size() > 1 else 0, cfg, "side", ids)
	_fill_detail(cfg)
	if _is_high():
		_open_briefing()
		_close_briefing()
	if _has_art(cfg):
		_open_artwork()
		_close_artwork()
	print("SELFTEST ok units=", _builder.required_units.size(), " high=", _is_high(), " selected=", _selected)
