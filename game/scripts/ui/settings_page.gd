extends Control
## 设置页表现层（2026-12-25 三栏文献风改版）。
##
## 职责保持不变：读取 settings.json 的分辨率档位，显示当前档位，点击即通过
## DisplaySettings.save_choice + apply 应用并写入 user:// 偏好；返回主页。
## 本页不持有第二份设置状态：当前档位始终读 DisplaySettings.get_saved_id()。
##
## 版面：左书脊（标题与当前分辨率）+ 右侧 4 行 × 2 列斜向瀑布按钮；7 个分辨率档位
## 与「返回主页」都使用已审核通过的 geo.route_button 整图，按钮从左到右、从上到下
## 每行左移 38px；四边结霜复用 ScreenFrostFrame，底边贴屏幕。

const CONFIG_PATH: String = "res://data/ui/settings.json"
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)

# 版式常量（书页内部坐标）；与已审核预览保持一致。
const LEFT_X: float = 56.0
const CONTENT_X: float = 420.0
const CELL_SIZE: Vector2 = Vector2(600.0, 150.0)
const CELL_GAP_X: float = 24.0
const CELL_GAP_Y: float = 18.0
const ROW_SHIFT: float = 38.0
const GRID_TOP: float = 150.0
const OPTION_FONT_SIZE: int = 28
const MARKER_SIZE: float = 26.0

var _config: Dictionary = {}
var _serif_font: Font = null

var _backdrop: TextureRect = null
var _page_center: CenterContainer = null
var _sheet: Panel = null
var _sheet_body: Control = null
var _title_rail: Control = null
var _hint_label: Label = null
var _current_value: Label = null
var _current_aspect: Label = null
var _back_button: Button = null
var _frost_frame: Control = null

var _option_buttons: Array[Button] = []
var _option_markers: Array[TextureRect] = []
var _option_ids: Array[String] = []
var _option_entries: Array[Dictionary] = []
var _current_id: String = ""


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_serif_font = load(SERIF_FONT_PATH) as Font
	if _serif_font == null:
		push_error("SettingsPage: 标题衬线字体加载失败，回退默认字体：%s" % SERIF_FONT_PATH)
	_build_layout()
	_build_options()
	_refresh_current()
	_back_button.pressed.connect(_on_back_pressed)
	_add_frost_frame()


# ---------------------------------------------------------------- 版面

func _build_layout() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.texture = UiStyleClass.ui_texture("kit.background.settings")
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_page_center = CenterContainer.new()
	_page_center.name = "PageCenter"
	_page_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page_center)
	_page_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_sheet = Panel.new()
	_sheet.name = "Sheet"
	_sheet.custom_minimum_size = SHEET_SIZE
	_sheet.size = SHEET_SIZE
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.add_theme_stylebox_override("panel", UiStyleClass.geo_sheet_style())
	_page_center.add_child(_sheet)

	_sheet_body = Control.new()
	_sheet_body.name = "SheetBody"
	_sheet_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_sheet_body)
	_sheet_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_title_rail()
	_build_content_header()


func _build_title_rail() -> void:
	_title_rail = Control.new()
	_title_rail.name = "TitleRail"
	_title_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_title_rail)
	_title_rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_place_label(_title_rail, "Kicker", "S E T T I N G S", 12, UiStyleClass.GEO_ACCENT,
		Vector2(LEFT_X, 51.0), Vector2(300.0, 18.0))
	var title: Label = _place_label(_title_rail, "PageTitle", "设置", 72, UiStyleClass.KIT_INK,
		Vector2(LEFT_X, 78.0), Vector2(300.0, 110.0))
	if _serif_font != null:
		title.add_theme_font_override("font", _serif_font)
	var title_height: float = _serif_font.get_height(72) if _serif_font != null else 96.0
	title.size = Vector2(300.0, title_height)
	var subtitle_y: float = 78.0 + title_height + 6.0
	_place_label(_title_rail, "Subtitle", "D I S P L A Y   &   W I N D O W", 11,
		UiStyleClass.KIT_INK_DIM, Vector2(LEFT_X, subtitle_y), Vector2(300.0, 16.0))

	var rule_y: float = subtitle_y + 30.0
	var rule: ColorRect = _rule(Vector2(270.0, 1.0), _ink_alpha(0.18))
	rule.position = Vector2(LEFT_X, rule_y)
	_title_rail.add_child(rule)

	_place_label(_title_rail, "CurrentCaption", "当前分辨率", 13, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, rule_y + 110.0), Vector2(250.0, 18.0))

	_current_value = _place_label(_title_rail, "CurrentValue", "", 38, UiStyleClass.KIT_INK,
		Vector2(LEFT_X - 2.0, rule_y + 132.0), Vector2(300.0, 54.0))
	if _serif_font != null:
		_current_value.add_theme_font_override("font", _serif_font)
	_current_aspect = _place_label(_title_rail, "CurrentAspect", "", 14, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, rule_y + 190.0), Vector2(300.0, 20.0))
	_current_aspect.visible = false


func _build_content_header() -> void:
	var accent: ColorRect = _rule(Vector2(18.0, 2.0), UiStyleClass.GEO_ACCENT)
	accent.position = Vector2(CONTENT_X, 57.0)
	_sheet_body.add_child(accent)
	_place_label(_sheet_body, "ContentHeader", "窗口分辨率", 13, UiStyleClass.KIT_INK,
		Vector2(CONTENT_X + 28.0, 51.0), Vector2(320.0, 18.0))

	_hint_label = _place_label(_sheet_body, "HintLabel", _initial_hint(), 12, UiStyleClass.KIT_INK_DIM,
		Vector2(CONTENT_X, 96.0), Vector2(1200.0, 18.0))
	_hint_label.clip_text = true
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _build_options() -> void:
	_clear_options()
	for raw_entry: Variant in _config.get("resolutions", []):
		var entry: Dictionary = raw_entry
		var resolution_id: String = String(entry.get("id", ""))
		var label: String = String(entry.get("label", resolution_id))
		if label.is_empty():
			label = resolution_id
		var button: Button = _make_route_button(label, _cell_pos(_option_buttons.size()), false)
		button.name = "Option%02d" % (_option_buttons.size() + 1)
		button.set_meta("resolution_id", resolution_id)
		button.pressed.connect(_on_resolution_pressed.bind(resolution_id))
		var marker: TextureRect = _add_route_marker(button, "kit.icon.check",
			Vector2(CELL_SIZE.x * 0.155, CELL_SIZE.y * 0.37), UiStyleClass.GEO_ACCENT)
		marker.name = "CurrentMark"
		marker.visible = false
		_option_buttons.append(button)
		_option_markers.append(marker)
		_option_ids.append(resolution_id)
		_option_entries.append(entry)

	var back: Button = _make_route_button("返回主页", _cell_pos(_option_buttons.size()), true)
	back.name = "BackButton"
	_back_button = back


func _clear_options() -> void:
	for child: Node in _option_buttons:
		if child != null and is_instance_valid(child):
			_sheet_body.remove_child(child)
			child.queue_free()
	if _back_button != null and is_instance_valid(_back_button):
		_sheet_body.remove_child(_back_button)
		_back_button.queue_free()
	_option_buttons.clear()
	_option_markers.clear()
	_option_ids.clear()
	_option_entries.clear()
	_back_button = null


func _make_route_button(text: String, pos: Vector2, is_back: bool) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = pos
	button.size = CELL_SIZE
	button.custom_minimum_size = CELL_SIZE
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _serif_font != null:
		button.add_theme_font_override("font", _serif_font)
	button.add_theme_font_size_override("font_size", OPTION_FONT_SIZE)
	button.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_hover_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_pressed_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_hover_pressed_color", UiStyleClass.KIT_INK)
	button.add_theme_color_override("font_focus_color", UiStyleClass.KIT_INK)
	_sheet_body.add_child(button)
	if is_back:
		_add_route_marker(button, "kit.icon.back", Vector2(CELL_SIZE.x * 0.17, CELL_SIZE.y * 0.36),
			UiStyleClass.KIT_INK)
	else:
		_apply_route_button_styles(button, false)
	return button


func _add_frost_frame() -> void:
	_frost_frame = ScreenFrostFrameClass.new()
	_frost_frame.name = "FrostFrame"
	add_child(_frost_frame)
	_frost_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _cell_pos(index: int) -> Vector2:
	var col: int = index % 2
	var row: int = index / 2
	var x: float = CONTENT_X + float(col) * (CELL_SIZE.x + CELL_GAP_X) - float(row) * ROW_SHIFT
	return Vector2(x, GRID_TOP + float(row) * (CELL_SIZE.y + CELL_GAP_Y))


# ---------------------------------------------------------------- 当前档位 / 交互

func _refresh_current() -> void:
	_current_id = DisplaySettings.get_saved_id()
	var current_label: String = _label_for_id(_current_id)
	var parts: Array[String] = _split_label(current_label)
	_current_value.text = parts[0]
	_current_aspect.text = parts[1]
	_current_aspect.visible = not parts[1].is_empty()

	for index: int in _option_buttons.size():
		var is_current: bool = _option_ids[index] == _current_id
		_option_markers[index].visible = is_current
		_apply_route_button_styles(_option_buttons[index], is_current)
	_apply_route_button_styles(_back_button, false)


func _on_resolution_pressed(resolution_id: String) -> void:
	DisplaySettings.save_choice(resolution_id)
	var applied: bool = DisplaySettings.apply(get_window(), resolution_id)
	_report_display_result(resolution_id, applied, DisplaySettings.last_error)
	_refresh_current()


## 把一次 DisplaySettings.apply 的结果写成玩家可见文案；失败时同时走 Reject 双通道。
func _report_display_result(resolution_id: String, applied: bool, note: String) -> void:
	if applied:
		_hint_label.text = "已切换到 %s%s" % [resolution_id, "" if note.is_empty() else "（%s）" % note]
	else:
		# 不静默：控制台（DisplaySettings 里已 push_warning）+ 界面两处都要写
		_hint_label.text = "切换失败：%s" % note
		Reject.warn("设置:分辨率", note)


func _on_back_pressed() -> void:
	var target: String = String(_config.get("home_scene", ""))
	if target.is_empty():
		push_error("SettingsPage: settings.json 没有 home_scene，无法返回主页")
		_hint_label.text = "无法返回主页"
		return
	var change_error: int = get_tree().change_scene_to_file(target)
	if change_error != OK:
		var reason: String = "返回主页失败：%s" % target
		push_error("SettingsPage: " + reason)
		_hint_label.text = "返回主页失败，请重试"


func _apply_route_button_styles(button: Button, is_current: bool) -> void:
	if button == null:
		return
	var normal_state: String = "hover" if is_current else "normal"
	button.add_theme_stylebox_override("normal", UiStyleClass.geo_route_button_style(normal_state))
	button.add_theme_stylebox_override("hover", UiStyleClass.geo_route_button_style("hover"))
	button.add_theme_stylebox_override("pressed", UiStyleClass.geo_route_button_style("hover"))
	button.add_theme_stylebox_override("disabled", UiStyleClass.geo_route_button_style("normal"))
	button.add_theme_stylebox_override("focus", UiStyleClass.geo_focus_style())


func _label_for_id(resolution_id: String) -> String:
	for raw_entry: Variant in _config.get("resolutions", []):
		var entry: Dictionary = raw_entry
		if String(entry.get("id", "")) == resolution_id:
			var label: String = String(entry.get("label", ""))
			return resolution_id if label.is_empty() else label
	return resolution_id


static func _split_label(label: String) -> Array[String]:
	var open_index: int = label.find("（")
	if open_index >= 0 and label.ends_with("）"):
		return [label.substr(0, open_index), label.substr(open_index)]
	return [label, ""]


func _initial_hint() -> String:
	var design_width: int = int(_config.get("design_width", 1920))
	var design_height: int = int(_config.get("design_height", 1080))
	return "设计分辨率 %d × %d，界面按比例缩放" % [design_width, design_height]


# ---------------------------------------------------------------- 小件

func _place_label(
	parent: Control,
	node_name: String,
	text: String,
	font_size: int,
	color: Color,
	pos: Vector2,
	rect_size: Vector2
) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.text = text
	label.position = pos
	label.size = rect_size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _rule(rect_size: Vector2, color: Color) -> ColorRect:
	var rule: ColorRect = ColorRect.new()
	rule.size = rect_size
	rule.custom_minimum_size = rect_size
	rule.color = color
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _add_route_marker(parent: Control, asset_key: String, pos: Vector2, tint: Color) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture(asset_key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = pos
	icon.size = Vector2(MARKER_SIZE, MARKER_SIZE)
	icon.custom_minimum_size = Vector2(MARKER_SIZE, MARKER_SIZE)
	icon.modulate = tint
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


func _ink_alpha(alpha: float) -> Color:
	return Color(UiStyleClass.KIT_INK.r, UiStyleClass.KIT_INK.g, UiStyleClass.KIT_INK.b, alpha)


# ---------------------------------------------------------------- 测试/可访问性入口

func option_count() -> int:
	return _option_buttons.size()


func option_button(index: int) -> Button:
	if index < 0 or index >= _option_buttons.size():
		return null
	return _option_buttons[index]


func option_marker(index: int) -> TextureRect:
	if index < 0 or index >= _option_markers.size():
		return null
	return _option_markers[index]


func option_id(index: int) -> String:
	if index < 0 or index >= _option_ids.size():
		return ""
	return _option_ids[index]


func option_label(index: int) -> String:
	if index < 0 or index >= _option_entries.size():
		return ""
	return str(_option_entries[index].get("label", _option_ids[index]))


func back_button() -> Button:
	return _back_button


func current_id() -> String:
	return _current_id


func current_summary_text() -> String:
	if _current_value == null:
		return ""
	return _current_value.text + (_current_aspect.text if _current_aspect.visible else "")


func hint_text() -> String:
	return _hint_label.text if _hint_label != null else ""


func sheet_node() -> Panel:
	return _sheet


func sheet_size() -> Vector2:
	return _sheet.size if _sheet != null else Vector2.ZERO


func background_node() -> TextureRect:
	return _backdrop


func frost_frame_node() -> Control:
	return _frost_frame
