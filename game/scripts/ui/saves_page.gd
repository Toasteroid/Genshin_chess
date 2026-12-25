extends Control
## 继续游戏页（主页「继续游戏」与战斗暂停菜单「读档」共用）。
##
## 版面：左侧书脊（页面标题 + 已使用存档 03 / 50）、中间 50 个槽位全量 5×10、
## 右侧检索与管理。全屏贴边结霜由共享 ScreenFrostFrame 提供，底边贴屏幕。
## 状态所有权：存档列表、改名、删除仍只走注入的 SaveStore / SaveService（页面只读展示）。
## 搜索/排序只走 SaveSearch；继续仍走 resume_slot -> BattleRequest 的唯一链路。

const CONFIG_PATH: String = "res://data/ui/saves.json"
const SaveSearchClass = preload("res://scripts/systems/save/save_search.gd")
const SavesResultRowClass = preload("res://scripts/ui/saves_result_row.gd")
const SavesSlotCardClass = preload("res://scripts/ui/saves_slot_card.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)
const STATUS_HINT: String = "选择已有存档继续游戏"

# 以下坐标均为书页内部坐标（Sheet 左上为原点），来自已审核的版面草稿。
const LEFT_X: float = 56.0
const CENTER_X: float = 396.0
const CENTER_WIDTH: float = 790.0
const RIGHT_X: float = 1218.0
const RIGHT_WIDTH: float = 454.0
const GRID_TOP: float = 90.0
const SLOT_COLUMNS: int = 5
const SLOT_GAP_X: float = 10.0
const SLOT_GAP_Y: float = 8.0
const SLOT_HEIGHT: float = 64.0
const ROW_STATUS_Y: float = 830.0
const RESULT_ROW_WIDTH: float = 426.0
const SORT_TIME_WIDTH: float = 132.0
const SORT_NAME_WIDTH: float = 114.0
const SORT_BUTTON_FONT_SIZE: int = 12
const SCROLL_BAR_WIDTH: float = 24.0

var _config: Dictionary = {}
## 关卡 id -> 中文标题（来自 campaign 流程图节点）
var _titles: Dictionary = {}
## 可注入（测试用独立目录）；为空时用 Save 服务的槽位目录
var store = null
## 真实流程：用 /root/Save 服务；测试注入 store 时保持为空
var _service: Node = null
var rows: Array[Dictionary] = []
var _serif_font: Font = null

## 当前排序口径："time" | "name"；UI 两枚按钮是唯一触发者，真正排序仍在 SaveSearch。
var _sort_mode: String = "time"
## 当前是否处于「搜不到」状态；关键词清空后把状态栏恢复为初始提示。
var _search_no_match: bool = false

var _backdrop: TextureRect = null
var _page_center: CenterContainer = null
var _sheet: Panel = null
var _sheet_body: Control = null
var _grid: GridContainer = null
var _search_edit: LineEdit = null
var _result_scroll: ScrollContainer = null
var _result_list: VBoxContainer = null
var _result_title: Label = null
var _status_label: Label = null
var _back_button: Button = null
var _sort_time_button: Button = null
var _sort_name_button: Button = null
var _count_label: Label = null
var _count_value: Label = null
var _count_suffix: Label = null
var _frost_frame: Control = null
var _page_title: Label = null
var _title_rail: Control = null


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_serif_font = load(SERIF_FONT_PATH) as Font
	if _serif_font == null:
		push_error("SavesPage: 标题衬线字体加载失败，回退默认字体：%s" % SERIF_FONT_PATH)
	_load_titles()
	if store == null:
		_service = get_node_or_null("/root/Save")
		if _service != null:
			_service.ensure()
			store = _service.store
		else:
			# 没有 Save 服务 = 装配错误：不自造 store（那就是第二份真相）
			push_error("SavesPage: 没有 /root/Save，存档页无法读列表")
	_build_layout()
	_wire_controls()
	_build_slots()
	_refresh_sort_buttons()
	apply_search()


## 关卡中文名：campaign 流程图节点的 title（找不到就退回 id）
func _load_titles() -> void:
	var graph = CampaignGraphClass.new()
	if not graph.load_from_file(CAMPAIGN_PATH):
		push_warning("SavesPage: 关卡表读不出来：%s" % "; ".join(graph.errors))
		return
	for raw: Variant in graph.nodes:
		var node: Dictionary = raw as Dictionary
		_titles[str(node.get("id", ""))] = str(node.get("title", ""))


func _level_title(level_id: String) -> String:
	var title: String = str(_titles.get(level_id, ""))
	return level_id if title.is_empty() else title


# ---------------------------------------------------------------- 版面

func _build_layout() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.texture = UiStyleClass.ui_texture("kit.background.saves")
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
	_build_slot_section()
	_build_search_section()

	# 与主页/选关页共用的贴边结霜；放在最上层，鼠标穿透。底边贴屏幕由共享实现负责。
	_frost_frame = ScreenFrostFrameClass.new()
	_frost_frame.name = "FrostFrame"
	add_child(_frost_frame)
	_frost_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_title_rail() -> void:
	_title_rail = Control.new()
	_title_rail.name = "TitleRail"
	_title_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_title_rail)
	_title_rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_place_label(_title_rail, "Kicker", "C O N T I N U E", 12, UiStyleClass.GEO_ACCENT,
		Vector2(LEFT_X, 51.0), Vector2(300.0, 18.0))

	_page_title = _place_label(_title_rail, "PageTitle", "继续游戏", 72, UiStyleClass.KIT_INK,
		Vector2(LEFT_X, 78.0), Vector2(300.0, 110.0))
	if _serif_font != null:
		_page_title.add_theme_font_override("font", _serif_font)
	var title_height: float = _serif_font.get_height(72) if _serif_font != null else 96.0
	_page_title.size = Vector2(300.0, title_height)
	var subtitle_y: float = 78.0 + title_height + 6.0
	_place_label(_title_rail, "Subtitle", "T H E   S I L E N T   S P R I N G", 11,
		UiStyleClass.KIT_INK_DIM, Vector2(LEFT_X, subtitle_y), Vector2(300.0, 16.0))

	var rule_y: float = subtitle_y + 30.0
	var rule: ColorRect = _rule(Vector2(270.0, 1.0), _ink_alpha(0.18))
	rule.position = Vector2(LEFT_X, rule_y)
	_title_rail.add_child(rule)

	var count_label_y: float = rule_y + 110.0
	_count_label = _place_label(_title_rail, "UsedCountLabel", "已使用存档", 13, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, count_label_y), Vector2(200.0, 18.0))

	_count_value = _place_label(_title_rail, "UsedCountValue", "00", 96, UiStyleClass.KIT_INK,
		Vector2(LEFT_X - 2.0, count_label_y + 18.0), Vector2(160.0, 120.0))
	if _serif_font != null:
		_count_value.add_theme_font_override("font", _serif_font)

	_count_suffix = _place_label(_title_rail, "UsedCountSuffix", "/ 50", 26, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X + 138.0, count_label_y + 76.0), Vector2(100.0, 40.0))
	if _serif_font != null:
		_count_suffix.add_theme_font_override("font", _serif_font)

	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "返回主页"
	_back_button.position = Vector2(LEFT_X, 820.0)
	_back_button.size = Vector2(176.0, 40.0)
	_back_button.custom_minimum_size = Vector2(176.0, 40.0)
	_back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiStyleClass.apply_geo_button(_back_button, "secondary")
	UiStyleClass.apply_geo_button_icon(_back_button, "kit.icon.back", 16)
	_back_button.add_theme_font_size_override("font_size", 14)
	_title_rail.add_child(_back_button)


func _build_slot_section() -> void:
	_title_bar("SlotHeader", "存档槽", Vector2(CENTER_X, 51.0))

	_grid = GridContainer.new()
	_grid.name = "SlotGrid"
	_grid.columns = int(_config.get("columns", SLOT_COLUMNS))
	_grid.position = Vector2(CENTER_X, GRID_TOP)
	_grid.size = Vector2(CENTER_WIDTH, SLOT_HEIGHT * 10.0 + SLOT_GAP_Y * 9.0)
	_grid.add_theme_constant_override("h_separation", int(SLOT_GAP_X))
	_grid.add_theme_constant_override("v_separation", int(SLOT_GAP_Y))
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_grid)

	var status_dot: ColorRect = _rule(Vector2(7.0, 7.0), UiStyleClass.GEO_ACCENT)
	status_dot.name = "StatusDot"
	status_dot.position = Vector2(CENTER_X, ROW_STATUS_Y + 4.0)
	status_dot.pivot_offset = Vector2(3.5, 3.5)
	status_dot.rotation = deg_to_rad(45.0)
	_sheet_body.add_child(status_dot)

	_status_label = _place_label(_sheet_body, "Status", STATUS_HINT, 11, UiStyleClass.KIT_INK_DIM,
		Vector2(CENTER_X + 17.0, ROW_STATUS_Y), Vector2(1000.0, 16.0))
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _build_search_section() -> void:
	_title_bar("SearchHeader", "检索与管理", Vector2(RIGHT_X, 51.0))

	_search_edit = LineEdit.new()
	_search_edit.name = "SearchEdit"
	_search_edit.position = Vector2(RIGHT_X, 90.0)
	_search_edit.size = Vector2(RIGHT_WIDTH, 44.0)
	_search_edit.custom_minimum_size = Vector2(RIGHT_WIDTH, 44.0)
	_search_edit.placeholder_text = "搜索存档名、日期、关卡或章节"
	_search_edit.max_length = 48
	_search_edit.clear_button_enabled = false
	_search_edit.caret_blink = true
	UiStyleClass.apply_kit_input(_search_edit)
	_sheet_body.add_child(_search_edit)
	_add_inline_icon(_search_edit, "kit.icon.search", Vector2(12.0, 10.0), Vector2(24.0, 24.0),
		UiStyleClass.KIT_INK_DIM)

	var sort_icon: TextureRect = _texture_rect("kit.icon.sort", Vector2(18.0, 18.0),
		UiStyleClass.KIT_INK_DIM)
	sort_icon.name = "SortIcon"
	sort_icon.position = Vector2(RIGHT_X, 151.0)
	_sheet_body.add_child(sort_icon)
	_place_label(_sheet_body, "SortLabel", "排序", 11, UiStyleClass.KIT_INK_DIM,
		Vector2(RIGHT_X + 23.0, 148.0), Vector2(30.0, 20.0))

	_sort_time_button = _sort_button("SortTimeButton", "按保存时间", "time",
		Vector2(RIGHT_X + 56.0, 144.0), Vector2(SORT_TIME_WIDTH, 36.0))
	_sort_name_button = _sort_button("SortNameButton", "按存档名", "name",
		Vector2(RIGHT_X + 196.0, 144.0), Vector2(SORT_NAME_WIDTH, 36.0))

	var rule: ColorRect = _rule(Vector2(RIGHT_WIDTH, 1.0), _ink_alpha(0.16))
	rule.position = Vector2(RIGHT_X, 194.0)
	_sheet_body.add_child(rule)

	_result_title = _place_label(_sheet_body, "ResultTitle", "搜索结果：0 个", 11, UiStyleClass.KIT_INK_DIM,
		Vector2(RIGHT_X, 204.0), Vector2(RIGHT_WIDTH, 18.0))

	_result_scroll = ScrollContainer.new()
	_result_scroll.name = "ResultScroll"
	_result_scroll.position = Vector2(RIGHT_X, 232.0)
	_result_scroll.size = Vector2(RIGHT_WIDTH, 574.0)
	_result_scroll.custom_minimum_size = Vector2(RIGHT_WIDTH, 574.0)
	_result_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_result_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_result_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_sheet_body.add_child(_result_scroll)

	_result_list = VBoxContainer.new()
	_result_list.name = "ResultList"
	_result_list.add_theme_constant_override("separation", 8)
	_result_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_scroll.add_child(_result_list)

	# 结果区空态由 ResultTitle + 状态栏表达，不再叠额外的空态大标签或重复计数。
	call_deferred("_style_result_scrollbar")


func _style_result_scrollbar() -> void:
	if _result_scroll == null:
		return
	var bar: VScrollBar = _result_scroll.get_v_scroll_bar()
	if bar == null:
		return
	bar.name = "ResultScrollBar"
	bar.custom_minimum_size = Vector2(SCROLL_BAR_WIDTH, 0.0)
	bar.add_theme_stylebox_override("scroll", UiStyleClass.kit_scroll_track_style())
	bar.add_theme_stylebox_override("scroll_focus", UiStyleClass.kit_scroll_track_style())
	bar.add_theme_stylebox_override("grabber", UiStyleClass.kit_scroll_grabber_style("normal"))
	bar.add_theme_stylebox_override("grabber_highlight", UiStyleClass.kit_scroll_grabber_style("hover"))
	bar.add_theme_stylebox_override("grabber_pressed", UiStyleClass.kit_scroll_grabber_style("pressed"))


func _wire_controls() -> void:
	_search_edit.text_changed.connect(func(_text: String) -> void: apply_search())
	_search_edit.text_submitted.connect(func(_text: String) -> void: apply_search())
	_sort_time_button.pressed.connect(func() -> void: _set_sort_mode("time"))
	_sort_name_button.pressed.connect(func() -> void: _set_sort_mode("name"))
	_back_button.pressed.connect(_on_back_pressed)


# ---------------------------------------------------------------- 槽位列表

func _build_slots() -> void:
	if _grid == null:
		return
	_clear_children(_grid)
	var source = _store()
	if source == null:
		rows = []
	else:
		rows = source.list_slots()
	var by_slot: Dictionary = {}
	for row: Dictionary in rows:
		by_slot[int(row.get("slot", 0))] = row
	var slot_count: int = int(_config.get("slot_count", 50))
	_grid.columns = int(_config.get("columns", SLOT_COLUMNS))
	for index: int in slot_count:
		var slot: int = index + 1
		var row: Dictionary = by_slot.get(slot, {}) as Dictionary
		var card: SavesSlotCard = SavesSlotCardClass.new()
		card.setup(slot, row, _level_title(str(row.get("level_id", ""))), _serif_font)
		if card.is_filled:
			card.pressed.connect(_on_slot_pressed.bind(slot))
		_grid.add_child(card)
	_update_count()


func _update_count() -> void:
	if _count_value == null:
		return
	var used: int = rows.size()
	var slot_count: int = int(_config.get("slot_count", 50))
	_count_value.text = "%02d" % used
	_count_suffix.text = "/ %d" % slot_count
	var value_width: float = 138.0
	if _serif_font != null:
		value_width = _serif_font.get_string_size(_count_value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
	_count_suffix.position.x = LEFT_X + value_width + 14.0


## 槽位数（测试用）
func slot_button_count() -> int:
	return _grid.get_child_count() if _grid != null else 0


func slot_card(slot: int) -> SavesSlotCard:
	if _grid == null or slot < 1 or slot > _grid.get_child_count():
		return null
	return _grid.get_child(slot - 1) as SavesSlotCard


func enabled_slots() -> Array[int]:
	var out: Array[int] = []
	for slot: int in range(1, slot_button_count() + 1):
		var button: Button = slot_card(slot)
		if button != null and not button.disabled:
			out.append(slot)
	return out


## 读取某个槽位并准备继续（不改场景，方便测试断言）。
## 返回 {ok, scene, reason}；scene 是接下来可以跳的页面。
func resume_slot(slot: int) -> Dictionary:
	# 用服务读档：把「当前槽位」切到这一格，之后的自动存档写回同一个槽位，
	# 不会出现「从 3 号档继续，自动存档却覆盖 1 号档」。
	if _service != null:
		_service.boot(slot)
		store = _service.store
	if store == null:
		var no_store: String = "没有存档来源"
		push_error("SavesPage: " + no_store)
		return {"ok": false, "scene": "", "reason": no_store}
	var data = store.load_slot(slot)
	if data == null:
		var reason: String = "槽位 %d 读不出来：%s" % [slot, store.last_error()]
		push_error("SavesPage: " + reason)
		return {"ok": false, "scene": "", "reason": reason}
	if data.level_id.is_empty():
		var reason2: String = "槽位 %d 没有关卡 id" % slot
		push_error("SavesPage: " + reason2)
		return {"ok": false, "scene": "", "reason": reason2}
	BattleRequestClass.set_pending(data.level_id, data.map_path, data.party, data.battle)
	var target: String = BATTLE_SCENE if not (data.battle as Dictionary).is_empty() else LEVEL_SELECT
	return {"ok": true, "scene": target, "reason": ""}


func _on_slot_pressed(slot: int) -> void:
	var result: Dictionary = resume_slot(slot)
	if not bool(result.get("ok", false)):
		_set_status(str(result.get("reason", "读取存档失败")))
		return
	var scene_path: String = str(result.get("scene", ""))
	var change_error: int = get_tree().change_scene_to_file(scene_path)
	if change_error != OK:
		var reason: String = "切换场景失败：%s" % scene_path
		push_error("SavesPage: " + reason)
		_set_status("进入失败，请重试")


func _on_back_pressed() -> void:
	var target: String = String(_config.get("home_scene", ""))
	if target.is_empty():
		push_error("SavesPage: slots 配置里没有 home_scene，无法返回主页")
		_set_status("无法返回主页")
		return
	var change_error: int = get_tree().change_scene_to_file(target)
	if change_error != OK:
		var reason: String = "返回主页失败：%s" % target
		push_error("SavesPage: " + reason)
		_set_status("返回主页失败，请重试")


# ---------------------------------------------------------------- 搜索 / 排序 / 改名 / 删除

## 当前排序口径："time" | "name"
func sort_mode() -> String:
	return _sort_mode


func _set_sort_mode(mode: String) -> void:
	var next: String = "name" if mode == "name" else "time"
	if next == _sort_mode:
		return
	_sort_mode = next
	_refresh_sort_buttons()
	apply_search()


func _refresh_sort_buttons() -> void:
	_style_sort_button(_sort_time_button, _sort_mode == "time")
	_style_sort_button(_sort_name_button, _sort_mode == "name")


func _style_sort_button(button: Button, active: bool) -> void:
	if button == null:
		return
	UiStyleClass.apply_geo_button(button, "primary" if active else "secondary")
	button.add_theme_font_size_override("font_size", SORT_BUTTON_FONT_SIZE)


## 搜索 + 排序（唯一口径在 SaveSearch；注入 store 时也能用，不依赖 /root/Save）
func search_rows(query: String, sort_by: String = "time") -> Array[Dictionary]:
	var source = _store()
	if source == null:
		push_error("SavesPage: 没有存档槽位来源，无法搜索")
		return []
	return SaveSearchClass.apply(source.list_slots(), query, sort_by)


## 按搜索框 + 排序按钮刷新「搜索结果」列表（每行：继续 / 改名 / 删除）
func apply_search() -> void:
	if _result_list == null:
		return
	_clear_children(_result_list)
	var query: String = _search_edit.text.strip_edges()
	var found: Array[Dictionary] = search_rows(query, _sort_mode)
	_result_title.text = "搜索结果：%d 个" % found.size()
	for row: Dictionary in found:
		_result_list.add_child(_make_result_row(row))
	var no_match: bool = found.is_empty() and not query.is_empty()
	if found.is_empty():
		_set_status("还没有存档" if query.is_empty() else "没有匹配「%s」的存档" % query)
	elif _search_no_match:
		_set_status(STATUS_HINT)
	_search_no_match = no_match
	if _result_scroll != null:
		_result_scroll.scroll_vertical = 0


func result_count() -> int:
	return _result_list.get_child_count() if _result_list != null else 0


func result_slot_at(index: int) -> int:
	var row: Node = _row_at(index)
	return int(row.get_meta("slot", -1)) if row != null else -1


func result_name_edit(index: int) -> LineEdit:
	var row: SavesResultRow = _row_view_at(index)
	return row.name_edit() if row != null else null


func result_resume_button(index: int) -> Button:
	var row: SavesResultRow = _row_view_at(index)
	return row.resume_button() if row != null else null


func result_rename_button(index: int) -> Button:
	var row: SavesResultRow = _row_view_at(index)
	return row.rename_button() if row != null else null


func result_delete_button(index: int) -> Button:
	var row: SavesResultRow = _row_view_at(index)
	return row.delete_button() if row != null else null


func result_confirm_button(index: int) -> Button:
	var row: SavesResultRow = _row_view_at(index)
	return row.confirm_button() if row != null else null


func result_cancel_button(index: int) -> Button:
	var row: SavesResultRow = _row_view_at(index)
	return row.cancel_button() if row != null else null


func result_rename_row(index: int) -> void:
	var row: SavesResultRow = _row_view_at(index)
	if row != null:
		row.begin_rename()


func status_text() -> String:
	return _status_label.text if _status_label != null else ""


func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


## 改名（页面入口）：成功后刷新槽位网格 + 搜索结果；失败双通道报错（状态栏 + 控制台）。
func rename_slot(slot: int, new_name: String) -> Dictionary:
	var trimmed: String = new_name.strip_edges()
	if trimmed.is_empty():
		var empty_reason: String = "存档名不能为空"
		push_warning("SavesPage: 改名被拒（槽位 %d）：%s" % [slot, empty_reason])
		_set_status(empty_reason)
		return {"ok": false, "reason": empty_reason}
	var result: Dictionary = {"ok": false, "reason": "没有存档来源"}
	if _service != null:
		result = _service.rename_slot(slot, trimmed)
	elif store != null:
		result = store.rename_slot(slot, trimmed)
	if not bool(result.get("ok", false)):
		var reason: String = "改名失败：%s" % str(result.get("reason", ""))
		push_warning("SavesPage: " + reason)
		_set_status(reason)
		return result
	_set_status("存档 %02d 已改名为「%s」" % [slot, trimmed])
	_rebuild_all()
	return result


## 删除（页面入口）：删掉槽位文件并刷新两个列表；不存在/写入失败同样双通道报错。
func delete_slot(slot: int) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": "没有存档来源"}
	if _service != null:
		result = _service.delete_slot(slot)
	elif store != null:
		if store.delete_slot(slot):
			result = {"ok": true, "reason": ""}
		else:
			result = {"ok": false, "reason": store.last_error()}
	if not bool(result.get("ok", false)):
		var reason: String = "删除存档 %02d 失败：%s" % [slot, str(result.get("reason", ""))]
		push_warning("SavesPage: " + reason)
		_set_status(reason)
		return result
	_set_status("已删除存档 %02d" % slot)
	_rebuild_all()
	return result


func _rebuild_all() -> void:
	_build_slots()
	apply_search()


func _store():
	if _service != null:
		return _service.store
	return store


func _row_at(index: int) -> Node:
	if _result_list == null or index < 0 or index >= _result_list.get_child_count():
		return null
	return _result_list.get_child(index)


func _row_view_at(index: int) -> SavesResultRow:
	return _row_at(index) as SavesResultRow


func _make_result_row(row: Dictionary) -> SavesResultRow:
	var slot: int = int(row.get("slot", 0))
	var row_view: SavesResultRow = SavesResultRowClass.new()
	row_view.setup(row, slot, _level_title(str(row.get("level_id", ""))), _serif_font,
		Callable(self, "_on_slot_pressed"), Callable(self, "rename_slot"),
		Callable(self, "delete_slot"))
	return row_view


# ---------------------------------------------------------------- 小件

func _title_bar(node_name: String, text: String, pos: Vector2) -> void:
	var bar: ColorRect = _rule(Vector2(18.0, 2.0), UiStyleClass.GEO_ACCENT)
	bar.name = node_name + "Accent"
	bar.position = pos + Vector2(0.0, 6.0)
	_sheet_body.add_child(bar)
	_place_label(_sheet_body, node_name, text, 13, UiStyleClass.KIT_INK, pos + Vector2(28.0, 0.0),
		Vector2(260.0, 18.0))


func _sort_button(node_name: String, text: String, mode: String, pos: Vector2, button_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.position = pos
	button.size = button_size
	button.custom_minimum_size = button_size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("sort_mode", mode)
	_sheet_body.add_child(button)
	return button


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


func _add_inline_icon(parent: Control, asset_key: String, pos: Vector2, rect_size: Vector2, tint: Color) -> TextureRect:
	var icon: TextureRect = _texture_rect(asset_key, rect_size, tint)
	icon.position = pos
	parent.add_child(icon)
	return icon


func _texture_rect(asset_key: String, rect_size: Vector2, tint: Color) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = UiStyleClass.ui_texture(asset_key)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = rect_size
	rect.size = rect_size
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _ink_alpha(alpha: float) -> Color:
	return Color(UiStyleClass.KIT_INK.r, UiStyleClass.KIT_INK.g, UiStyleClass.KIT_INK.b, alpha)


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


# ---------------------------------------------------------------- 测试/可访问性入口

func page_title_text() -> String:
	return _page_title.text if _page_title != null else ""


func count_text() -> String:
	return (_count_value.text + " " + _count_suffix.text) if _count_value != null and _count_suffix != null else ""


func search_edit_node() -> LineEdit:
	return _search_edit


func slot_grid_node() -> GridContainer:
	return _grid


func sheet_node() -> Panel:
	return _sheet


func sheet_size() -> Vector2:
	return _sheet.size if _sheet != null else Vector2.ZERO


func sort_time_button() -> Button:
	return _sort_time_button


func sort_name_button() -> Button:
	return _sort_name_button


func back_button() -> Button:
	return _back_button


func frost_frame_node() -> Control:
	return _frost_frame


func result_title_text() -> String:
	return _result_title.text if _result_title != null else ""


func result_scroll_node() -> ScrollContainer:
	return _result_scroll


func result_scroll_bar() -> VScrollBar:
	return _result_scroll.get_v_scroll_bar() if _result_scroll != null else null
