extends Control
## 选关页（2026-12-25 二次重排 + 路线切换补完）：星序索引 + 斜向几何切割。
## 左侧宋体书脊 = 标题/三条路线平行四边形切换 Tab/返回；右侧 01/02/03 是三个独立平行四边形玻璃面板，
## 整列沿斜轨滚动（dx = slope * dy），侧面是斜向滚动条；滚到底可继续超滚，停止后回弹。
## 左侧栏与章节栏之间不再用竖线：一根与面板同斜率、从 CHAPTER INDEX 下方贯穿章节区的斜线，
## 斜穿左侧书脊的右侧空白（不压标题/Tab/返回）；当前路线没有关卡时保留页眉、内容区空白。
## 书页/标题/文字保持水平以保障可读性；面板、路线 Tab、滚动条、斜分隔线、外框与结霜画框做斜切。

const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const LevelContractClass = preload("res://scripts/systems/campaign/level_contract.gd")
const LevelSelectScrollerClass = preload("res://scripts/ui/level_select_scroller.gd")
const LevelSelectScrollbarClass = preload("res://scripts/ui/level_select_diagonal_scrollbar.gd")
const LevelSelectSlantPanelClass = preload("res://scripts/ui/level_select_slant_panel.gd")
const LevelSelectRouteTabClass = preload("res://scripts/ui/level_select_route_tab.gd")
const LevelSelectSlantDividerClass = preload("res://scripts/ui/level_select_slant_divider.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const StoryVideoLookupClass = preload("res://scripts/systems/campaign/story_video_lookup.gd")
const StoryVideoPlayerClass = preload("res://scripts/ui/battle/story_video_player.gd")

const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
## 通关后若该关卡的剧本含 video 步骤（如第四章结局 MV），在关卡卡上显示小按钮「重放CG」；
## 不在代码里写死关卡 id（ARCH_GUARD：共享层无章/关卡字面量），完全由关卡数据与存档进度决定。
const REPLAY_CG_BUTTON_SIZE: Vector2 = Vector2(92.0, 30.0)
const PARTY_SCENE: String = "res://scenes/ui/party_select.tscn"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"

## 版面：1728×920 固定书页，在任意宽高比里居中；4:3/5:4 多出的上下空间留给背景。
const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)
const SHEET_PAD_X: float = 56.0
const SHEET_PAD_Y: float = 44.0
const TITLE_RAIL_WIDTH: float = 392.0
## 书脊与右侧章节区的留白（不再画竖线）；斜分隔线的起点也在右侧章节区左缘。
const RAIL_DIVIDER_GAP: float = 49.0
const SCROLLBAR_COLUMN_WIDTH: float = 112.0
## 章节索引页眉高度组成：页眉 40 + 间隔 14 + 细线 1；斜分隔线从细线下方（CHAPTER INDEX 下方）开始。
const INDEX_HEADER_HEIGHT: float = 40.0
const INDEX_HEADER_GAP: float = 14.0
const INDEX_TOP_RULE_HEIGHT: float = 1.0
const INDEX_BODY_TOP: float = INDEX_HEADER_HEIGHT + INDEX_HEADER_GAP + INDEX_TOP_RULE_HEIGHT
## 路线按钮间距（用户要求拉大；整图按钮的雪花/曲线已烘在 AI 美术里，不再有独立装饰层）。
const ROUTE_BUTTON_GAP: float = 20.0
const PANEL_WIDTH: float = 900.0
const PANEL_HEIGHT: float = 268.0
## 面板顶边相对底边右移的剪切量；它也决定整列滚动轨道的斜率（同一斜轴）。
const PANEL_SHEAR: float = 60.0
## 关卡描述改为多行后，第三块面板的 meta 行在初始视口里会被切掉；把面板间距从 18 收到 10，
## 让初始画面完整显示三块面板的内容（仍保留少量竖向滚动量）。
const PANEL_GAP: float = 10.0
const PANEL_BASE_X: float = 140.0
const SCROLL_TOP_PAD: float = 6.0
const SCROLL_BOTTOM_PAD: float = 6.0
const OVERSCROLL_LIMIT: float = 260.0
const RAIL_SLOPE: float = PANEL_SHEAR / PANEL_HEIGHT
const PANEL_STEP_Y: float = PANEL_HEIGHT + PANEL_GAP
const RAIL_STEP_X: float = RAIL_SLOPE * PANEL_STEP_Y
const INDEX_WIDTH: float = 72.0
const ENTER_BUTTON_SIZE: Vector2 = Vector2(132.0, 40.0)
const BACK_BUTTON_SIZE: Vector2 = Vector2(176.0, 40.0)
const CONTINUE_BUTTON_SIZE: Vector2 = Vector2(300.0, 40.0)
## 语义色：几何强调色（比路线亮蓝更深，浅玻璃上可读）；绿=完成；深红=高难度。
const GEO_INK: Color = Color("102b45")
const GEO_INK_DIM: Color = Color("38536b")
const GEO_INK_FAINT: Color = Color("526a7d")
const GEO_INK_DANGER: Color = Color("6e1b24")
## 史诗级（epic）：金色序号/标题/标记（用户 2026-12-31；无新增美术，只用既有字体色）
const GEO_INK_EPIC: Color = Color("8a6210")
const GEO_DONE: Color = Color("296f57")

var _graph = CampaignGraphClass.new()
var _levels: Array = []
var _active_line_id: String = ""
var _progress: CampaignProgress = null
## 关卡 id → 「进入关卡 / 再次挑战」按钮（只读查询用：测试断言玩家看得到的状态）
var card_buttons: Dictionary = {}
## vol4 通关后第四章卡上的「重放CG」小按钮（未通关/其他线路时为 null；测试只读）
var replay_cg_button: Button = null
## 最近一次点击「重放CG」送入播放器的数据（path/skippable/subtitles/ending；诊断与测试读回）
var last_replay_cg_step: Dictionary = {}
## MV 播放结束/跳过后回到本页的计数（测试断言「播完回到原页面」）
var replay_cg_finished_count: int = 0
var _replay_cg_player: StoryVideoPlayer = null
var _serif_font: Font = null
var _header_actions: HBoxContainer = null
var _progress_value_label: Label = null
var _chapter_body_host: VBoxContainer = null
var _route_tabs: Dictionary = {}
var _slant_divider: LevelSelectSlantDivider = null
## 公开给测试与后续页面接线读取的斜向滚动节点（只读用途；状态所有者仍是本页）。
var scroll_area: LevelSelectScroller = null
var scrollbar: LevelSelectDiagonalScrollbar = null
var scroll_content: Control = null


func _ready() -> void:
	# 本页没有自己的 BGM：进页先静音，否则上一关的战斗曲会一直响到选关界面
	# （和「首页音乐带进关卡」是同一类串场问题，用户 2026-12-06 报障）。
	_stop_music()
	_serif_font = load(SERIF_FONT_PATH) as Font
	if _serif_font == null:
		push_error("LevelSelect: 标题衬线字体加载失败，回退默认字体：%s" % SERIF_FONT_PATH)
	var service: Node = get_node_or_null("/root/Save")
	if service != null:
		# 进度只有一份（Save 服务持有）；本页只读 service.progress，不自己 new store/进度
		service.ensure()
		_progress = service.progress
	else:
		# 没有 Save 服务 = 装配错误（测试请把 /root/Save boot 到测试目录）
		push_error("LevelSelect: 没有 /root/Save，进度不可读（徽标将按未通关显示）")
	_build_background()
	_load_campaign()
	_build_layout()
	_build_continue_button()


## 「继续战斗」：存档里有战斗快照时出现（战斗中退出过），点一下直接回到那一手。
## 没有快照就不显示 —— 不留一个点了没反应的按钮。按钮挂在右侧索引页眉的右端。
func _build_continue_button() -> void:
	var service: Node = get_node_or_null("/root/Save")
	if service == null or not bool(service.has_battle()):
		return
	if _header_actions == null:
		push_error("LevelSelect: 页眉动作区未创建，无法放置继续战斗按钮")
		return
	var button: Button = Button.new()
	button.name = "ContinueBattle"
	button.text = "继续战斗（%s）" % str(service.battle_level_id())
	button.custom_minimum_size = CONTINUE_BUTTON_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiStyleClass.apply_geo_button(button, "secondary")
	button.pressed.connect(_on_continue_battle)
	_header_actions.add_child(button)


func _on_continue_battle() -> void:
	var service: Node = get_node_or_null("/root/Save")
	if service == null or not bool(service.has_battle()):
		push_error("LevelSelect: 没有可继续的战斗存档")
		return
	BattleRequestClass.set_pending(str(service.battle_level_id()), str(service.battle_map_path()),
		service.battle_party(), service.pending_battle())
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _stop_music() -> void:
	var player: BgmPlayer = BgmPlayerClass.acquire(get_tree())
	if player != null:
		player.stop()


func _build_background() -> void:
	# 背景保持定制 16:9 冬夜插画；cover 铺满 4:3/5:4/超宽窗口，不露黑边。
	var rect: TextureRect = TextureRect.new()
	rect.name = "Backdrop"
	rect.texture = UiStyleClass.ui_texture("kit.background.level_select")
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)


func _load_campaign() -> void:
	if not _graph.load_from_file(CAMPAIGN_PATH):
		push_error("LevelSelect: 流程图数据有误：%s" % "; ".join(_graph.errors))
	_levels = _graph.nodes
	_active_line_id = _pick_default_line()


## 默认路线：流程图里第一条有关卡的路线；全为空时退回第一条路线。
func _pick_default_line() -> String:
	for line: Dictionary in _graph.lines:
		var line_id: String = str(line.get("id", ""))
		if not _levels_in_line(line_id).is_empty():
			return line_id
	if not _graph.lines.is_empty():
		return str((_graph.lines[0] as Dictionary).get("id", ""))
	return ""


func _levels_in_line(line_id: String) -> Array:
	var result: Array = []
	for node: Dictionary in _levels:
		if str(node.get("line", "")) == line_id:
			result.append(node)
	return result


func _line_exists(line_id: String) -> bool:
	for line: Dictionary in _graph.lines:
		if str(line.get("id", "")) == line_id:
			return true
	return false


# ---------------------------------------------------------------- 版面骨架

func _build_layout() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.name = "PageCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var sheet: PanelContainer = PanelContainer.new()
	sheet.name = "IndexSheet"
	sheet.custom_minimum_size = SHEET_SIZE
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet.add_theme_stylebox_override("panel", UiStyleClass.geo_sheet_style())
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(sheet)

	var pad: MarginContainer = MarginContainer.new()
	pad.name = "SheetPadding"
	pad.add_theme_constant_override("margin_left", int(SHEET_PAD_X))
	pad.add_theme_constant_override("margin_right", int(SHEET_PAD_X))
	pad.add_theme_constant_override("margin_top", int(SHEET_PAD_Y))
	pad.add_theme_constant_override("margin_bottom", int(SHEET_PAD_Y))
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(pad)

	var columns: HBoxContainer = HBoxContainer.new()
	columns.name = "IndexColumns"
	columns.add_theme_constant_override("separation", 0)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(columns)
	columns.add_child(_make_title_rail())
	columns.add_child(_make_rail_spacer())
	columns.add_child(_make_chapter_index())

	# 与平行四边形同斜率的栏间分隔线：从 CHAPTER INDEX 下方开始，贯穿章节区，
	# 向下左斜穿左侧书脊右侧空白。全屏覆盖、排在书页之上/霜花之下，鼠标穿透。
	_slant_divider = LevelSelectSlantDividerClass.new()
	_slant_divider.name = "SlantDivider"
	_slant_divider.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slant_divider.sheet_size = SHEET_SIZE
	_slant_divider.sheet_pad = Vector2(SHEET_PAD_X, SHEET_PAD_Y)
	_slant_divider.line_inner_x = TITLE_RAIL_WIDTH + RAIL_DIVIDER_GAP
	_slant_divider.body_top = INDEX_BODY_TOP
	_slant_divider.body_height = SHEET_SIZE.y - 2.0 * SHEET_PAD_Y - INDEX_BODY_TOP
	_slant_divider.slope = RAIL_SLOPE
	_slant_divider.line_color = Color(GEO_INK.r, GEO_INK.g, GEO_INK.b, 0.16)
	_slant_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slant_divider)
	_slant_divider.queue_redraw()

	# 与主页共用的贴边结霜画框；放在最上层，鼠标穿透。
	var frost = ScreenFrostFrameClass.new()
	frost.name = "FrostFrame"
	frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frost)


## 左栏书脊：小标 + 宋体大标题 + 英文小题 + 细线 + 选择提示 + 路线切换 Tab + 底部返回。
func _make_title_rail() -> Control:
	var rail: VBoxContainer = VBoxContainer.new()
	rail.name = "TitleRail"
	rail.custom_minimum_size.x = TITLE_RAIL_WIDTH
	rail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_theme_constant_override("separation", 0)
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE

	rail.add_child(_make_kicker("C H A P T E R   S E L E C T", UiStyleClass.GEO_ACCENT))
	rail.add_child(_gap_y(26.0))
	var title: Label = _serif_label("寂静的春天", 72, GEO_INK)
	title.name = "PageTitle"
	rail.add_child(title)
	rail.add_child(_gap_y(12.0))
	rail.add_child(_sans_label("S I L E N T   S P R I N G", 13, GEO_INK_DIM))
	rail.add_child(_gap_y(28.0))
	var rule: ColorRect = _rule(Vector2(352.0, 1.0), Color(GEO_INK.r, GEO_INK.g, GEO_INK.b, 0.22))
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rail.add_child(rule)
	rail.add_child(_gap_y(18.0))
	var prompt: Label = _sans_label("选择关卡", 18, GEO_INK)
	prompt.name = "PagePrompt"
	rail.add_child(prompt)
	rail.add_child(_gap_y(54.0))
	rail.add_child(_sans_label("R O U T E   /   路线", 11, GEO_INK_FAINT))
	rail.add_child(_gap_y(14.0))
	rail.add_child(_make_route_tabs())

	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(fill)

	var back: Button = Button.new()
	back.name = "BackHome"
	back.text = "返回主页"
	back.custom_minimum_size = BACK_BUTTON_SIZE
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiStyleClass.apply_geo_button(back, "secondary")
	UiStyleClass.apply_geo_button_icon(back, "kit.icon.back")
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	rail.add_child(back)
	return rail


func _make_kicker(text: String, bar_color: Color) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_rule(Vector2(18.0, 2.0), bar_color))
	row.add_child(_sans_label(text, 12, GEO_INK_DIM))
	return row


func _make_route_tabs() -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "RouteTabs"
	box.add_theme_constant_override("separation", ROUTE_BUTTON_GAP)
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_tabs.clear()
	for line: Dictionary in _graph.lines:
		var line_id: String = str(line.get("id", ""))
		var tab: LevelSelectRouteTab = LevelSelectRouteTabClass.new()
		tab.name = "RouteTab_%s" % line_id
		tab.text = str(line.get("name", ""))
		tab.custom_minimum_size = UiStyleClass.ROUTE_BUTTON_SIZE
		tab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tab.focus_mode = Control.FOCUS_ALL
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.pressed.connect(_select_route.bind(line_id))
		box.add_child(tab)
		_route_tabs[line_id] = tab
	_refresh_route_tabs()
	return box


func _refresh_route_tabs() -> void:
	for line_id: String in _route_tabs.keys():
		var tab: LevelSelectRouteTab = _route_tabs[line_id] as LevelSelectRouteTab
		if tab == null:
			continue
		_apply_route_button_style(tab, _graph.line_color(line_id), line_id == _active_line_id)


## 三条路线共用同一套 AI 整图生成的玻璃按钮美术；路线差别只放在字体颜色上
## （原路线色加深约 60% 以保证对比）。AI 的 active 态尚未生成：选中态暂用已通过的 hover 整图，
## 待新会话生成并审核 active 后再替换；焦点态暂用现有通用矩形焦点环（精确几何件）。
func _apply_route_button_style(tab: LevelSelectRouteTab, line_color: Color, active: bool) -> void:
	tab.add_theme_stylebox_override("normal", UiStyleClass.geo_route_button_style("hover" if active else "normal"))
	tab.add_theme_stylebox_override("hover", UiStyleClass.geo_route_button_style("hover"))
	tab.add_theme_stylebox_override("pressed", UiStyleClass.geo_route_button_style("hover"))
	tab.add_theme_stylebox_override("focus", UiStyleClass.geo_focus_style())
	tab.add_theme_font_size_override("font_size", 16)
	var active_ink: Color = line_color.darkened(0.60)
	var inactive_ink: Color = active_ink.lerp(Color.WHITE, 0.08)
	tab.add_theme_color_override("font_color", active_ink if active else inactive_ink)
	tab.add_theme_color_override("font_hover_color", active_ink)
	tab.add_theme_color_override("font_pressed_color", active_ink.darkened(0.08))
	tab.add_theme_color_override("font_hover_pressed_color", active_ink.darkened(0.08))
	tab.add_theme_color_override("font_focus_color", active_ink)


## 路线切换入口（Tab.pressed 与测试都走这里）：同线早退；未知路线明确报错，不静默；
## 当前路线没有关卡时，正文重建为空，但 CHAPTER INDEX 页眉与 PROGRESS 00 / 00 保留。
func _select_route(line_id: String) -> void:
	if line_id == _active_line_id:
		return
	if not _line_exists(line_id):
		push_error("LevelSelect: 未知路线：%s" % line_id)
		return
	_active_line_id = line_id
	_refresh_route_tabs()
	_update_progress_label()
	_rebuild_chapter_body()


func _make_rail_spacer() -> Control:
	var spacer: Control = Control.new()
	spacer.name = "RailSpacer"
	spacer.custom_minimum_size.x = RAIL_DIVIDER_GAP
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


## 右侧章节索引：页眉（进度 + 可选的继续战斗按钮）+ 细线 + 当前路线的斜向正文宿主。
func _make_chapter_index() -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "ChapterIndex"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_make_index_header())
	box.add_child(_gap_y(INDEX_HEADER_GAP))
	var top_rule: ColorRect = _rule(Vector2(0.0, INDEX_TOP_RULE_HEIGHT), Color(GEO_INK.r, GEO_INK.g, GEO_INK.b, 0.13))
	box.add_child(top_rule)

	_chapter_body_host = VBoxContainer.new()
	_chapter_body_host.name = "ChapterBodyHost"
	_chapter_body_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chapter_body_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chapter_body_host.add_theme_constant_override("separation", 0)
	_chapter_body_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_chapter_body_host)
	_rebuild_chapter_body()
	return box


## 按当前路线重建正文（只清自己创建的正文宿主子节点）：
## 有章节 → 斜向滚动视口 + 斜滚动条 + 平行四边形面板；空路线 → 正文区空白（页眉与页眉线仍在）。
func _rebuild_chapter_body() -> void:
	if _chapter_body_host == null:
		return
	for child: Node in _chapter_body_host.get_children():
		_chapter_body_host.remove_child(child)
		child.queue_free()
	scroll_area = null
	scrollbar = null
	scroll_content = null
	card_buttons.clear()
	replay_cg_button = null

	var active_levels: Array = _levels_in_line(_active_line_id)
	if active_levels.is_empty():
		return

	var body: HBoxContainer = HBoxContainer.new()
	body.name = "ChapterBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_body_host.add_child(body)

	scroll_area = LevelSelectScrollerClass.new()
	scroll_area.name = "ChapterScroller"
	scroll_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll_area)

	scrollbar = LevelSelectScrollbarClass.new()
	scrollbar.name = "DiagonalScrollbar"
	scrollbar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scrollbar)

	var content_height: float = _scroll_content_height(active_levels.size())
	scroll_content = Control.new()
	scroll_content.name = "ScrollContent"
	scroll_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll_content.size = Vector2(1600.0, content_height)
	scroll_area.add_child(scroll_content)

	for i: int in active_levels.size():
		var row: Control = _make_level_row(active_levels[i], i)
		# 先定尺寸再入树：带自动换行描述的 PanelContainer 若以 0 宽入树，会把“0 宽换行”的
		# 巨高最小尺寸缓存下来；重新切回本路线时行高会撑成数千像素（真实复现）。
		row.position = Vector2(
			PANEL_BASE_X - RAIL_STEP_X * float(i),
			SCROLL_TOP_PAD + PANEL_STEP_Y * float(i))
		row.size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
		scroll_content.add_child(row)

	scroll_area.setup(scroll_content, content_height, RAIL_SLOPE, OVERSCROLL_LIMIT)
	scrollbar.bind_scroller(scroll_area)


func _scroll_content_height(level_count: int) -> float:
	return SCROLL_TOP_PAD + PANEL_STEP_Y * float(level_count) - PANEL_GAP + SCROLL_BOTTOM_PAD


func _make_index_header() -> HBoxContainer:
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "IndexHeader"
	header.custom_minimum_size.y = INDEX_HEADER_HEIGHT
	header.add_theme_constant_override("separation", 18)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_sans_label("C H A P T E R   I N D E X", 12, GEO_INK_DIM))

	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(fill)

	var progress: HBoxContainer = HBoxContainer.new()
	progress.name = "Progress"
	progress.add_theme_constant_override("separation", 10)
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(_sans_label("P R O G R E S S", 11, GEO_INK_FAINT))
	var progress_value: Label = _serif_label(_progress_text(), 20, GEO_INK)
	progress_value.name = "ProgressValue"
	_progress_value_label = progress_value
	progress.add_child(progress_value)
	header.add_child(progress)

	_header_actions = HBoxContainer.new()
	_header_actions.name = "HeaderActions"
	_header_actions.add_theme_constant_override("separation", 14)
	_header_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_header_actions)
	return header


## 进度只统计当前路线：有章节时是“已通关 / 当前路线关卡数”，空路线显示 00 / 00。
func _progress_text() -> String:
	var active_levels: Array = _levels_in_line(_active_line_id)
	var cleared: int = 0
	if _progress != null:
		for node: Dictionary in active_levels:
			if _progress.is_cleared(str(node.get("id", ""))):
				cleared += 1
	return "%02d / %02d" % [cleared, active_levels.size()]


func _update_progress_label() -> void:
	if _progress_value_label != null:
		_progress_value_label.text = _progress_text()


# ---------------------------------------------------------------- 斜向章节面板

func _make_level_row(node: Dictionary, display_index: int) -> Control:
	var line_id: String = str(node.get("line", ""))
	var line_color: Color = _graph.line_color(line_id)
	var level_path: String = str(node.get("level_path", ""))
	var difficulty: String = LevelContractClass.difficulty_file(level_path)
	var epic: bool = difficulty == "epic"
	var high: bool = difficulty == "hard" or difficulty == "epic"
	var level_id: String = str(node.get("id", ""))
	var cleared: bool = _progress != null and _progress.is_cleared(level_id)
	# 解锁判据只有一份：战役图（campaign.json 的 requires + 已通关集合）。
	# 整行点击与进入按钮共用这份判据；存档 unlocked 只做展示/兼容。
	var unlocked: bool = _graph.is_unlocked(node, _progress.cleared if _progress != null else [])

	var row: LevelSelectSlantPanel = LevelSelectSlantPanelClass.new()
	row.name = "LevelRow_%s" % level_id
	row.shear = PANEL_SHEAR
	row.panel_height = PANEL_HEIGHT
	row.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	row.add_theme_stylebox_override("panel", UiStyleClass.slant_panel_style(false))
	row.set_meta("hovered", false)
	row.set_meta("level_id", level_id)
	row.set_meta("line_id", line_id)
	row.set_meta("high_difficulty", high)
	row.set_meta("epic", epic)
	row.set_meta("difficulty", difficulty)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	if unlocked:
		row.mouse_entered.connect(func() -> void: _set_row_hovered(row, true))
		row.mouse_exited.connect(func() -> void: _set_row_hovered(row, false))
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			# 整行点击与进入按钮同语义：未解锁时不得绕过（按钮禁用但行背景不吞锁）。
			if unlocked:
				enter_level(node))

	var line: HBoxContainer = HBoxContainer.new()
	line.name = "RowContent"
	line.add_theme_constant_override("separation", 0)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)

	var index_color: Color = _index_color(high, cleared, unlocked, epic)
	var index_label: Label = _serif_label("%02d" % [display_index + 1], 54, index_color)
	index_label.name = "IndexLabel"
	index_label.custom_minimum_size.x = INDEX_WIDTH
	index_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	index_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(index_label)
	line.add_child(_gap_x(12.0))

	var content: VBoxContainer = VBoxContainer.new()
	content.name = "RowText"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 4)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(content)

	var title: Label = _serif_label(
		str(node.get("title", "未命名关卡")), 32, GEO_INK_EPIC if epic else (GEO_INK_DANGER if high else GEO_INK))
	title.name = "LevelTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(title)

	var description: Label = _sans_label(str(node.get("description", "")), 16, GEO_INK_DIM)
	description.name = "LevelDescription"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(description)

	var meta: HBoxContainer = HBoxContainer.new()
	meta.name = "LevelMeta"
	meta.add_theme_constant_override("separation", 16)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(meta)
	meta.add_child(_make_route_tag(line_id, line_color))
	if epic:
		meta.add_child(_make_inline_status("kit.icon.warning", "史诗级", GEO_INK_EPIC))
	elif high:
		meta.add_child(_make_inline_status("kit.icon.warning", "高难度", GEO_INK_DANGER))
	if cleared:
		meta.add_child(_make_inline_status("kit.icon.check", "已通关", GEO_DONE))
	elif not unlocked:
		meta.add_child(_make_inline_status("kit.icon.lock", "未解锁", GEO_INK_FAINT))
	meta.add_child(_sans_label(
		"后续 %d 个节点" % _graph.successor_count(level_id), 14, GEO_INK_FAINT))

	line.add_child(_gap_x(16.0))

	var enter: Button = Button.new()
	enter.name = "EnterLevel"
	enter.text = "再次挑战" if cleared else "进入关卡"
	enter.disabled = not unlocked
	if enter.disabled:
		enter.text = "未解锁"
	enter.custom_minimum_size = ENTER_BUTTON_SIZE
	enter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiStyleClass.apply_geo_button(enter, _button_kind(high, cleared))
	enter.pressed.connect(func() -> void: enter_level(node))
	line.add_child(enter)
	# 通关后：在「再次挑战」旁显示不起眼的小按钮「重放CG」（用户 2026-12-27 需求）。
	# 条件 = 存档进度 cleared + 关卡剧本数据里存在 video 步骤（重放CG 数据源）；未通关/无视频不显示。
	if cleared:
		var replay_step: Dictionary = StoryVideoLookupClass.find_video_step(level_path)
		if not replay_step.is_empty():
			line.add_child(_gap_x(8.0))
			var replay: Button = Button.new()
			replay.name = "ReplayCg"
			replay.text = "重放CG"
			replay.tooltip_text = "重放本关结局CG（可跳过）"
			replay.custom_minimum_size = REPLAY_CG_BUTTON_SIZE
			replay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			UiStyleClass.apply_geo_button(replay, "secondary")
			replay.add_theme_font_size_override("font_size", 12)
			replay.pressed.connect(_on_replay_cg_pressed.bind(level_path))
			line.add_child(replay)
			replay_cg_button = replay

	# 读模型：关卡 id → 进入按钮（测试断言「玩家看到的按钮是不是锁着」，不靠猜层级）
	card_buttons[level_id] = enter
	_ignore_decor_mouse(row)
	return row


## 关卡卡上的「重放CG」：读取该关剧本里的同一份 video 步骤（path/skippable/subtitles/ending/bgm），
## 全屏从头播放；StoryVideoPlayer 负责跳过与结束通知，finished 后释放播放层并回到本选关页。
func _on_replay_cg_pressed(level_path: String) -> void:
	if _replay_cg_player != null and is_instance_valid(_replay_cg_player):
		return
	var step: Dictionary = StoryVideoLookupClass.find_video_step(level_path)
	if step.is_empty():
		push_error("LevelSelect: 找不到结局视频步骤（%s）" % level_path)
		Reject.warn("重放CG", "找不到结局视频配置", level_path)
		return
	last_replay_cg_step = step.duplicate(true)
	# vol4 结局 MV 无内嵌音轨：声音来自同一章紧邻 video 的 bgm 步骤（loop=false）。重放复用同一份 BGM 配置，
	# 否则重放CG会静音（用户 2026-12-27 报障）。BGM 与视频同时起播，播完/跳过后一起停止。
	var bgm_step: Dictionary = step.get("bgm", {}) as Dictionary
	if not bgm_step.is_empty():
		var bgm_player: BgmPlayer = BgmPlayerClass.acquire(get_tree())
		if bgm_player != null:
			var spec: Dictionary = bgm_step.duplicate(true)
			spec.erase("op")
			var bgm_result: Dictionary = bgm_player.play_spec(spec)
			if not bool(bgm_result.get("ok", false)):
				push_error("LevelSelect: 重放CG 背景音乐播放失败（%s）" % str(bgm_result.get("reason", "")))
				Reject.warn("重放CG", "背景音乐播放失败", str(bgm_result.get("reason", "")))
	_replay_cg_player = StoryVideoPlayerClass.new()
	_replay_cg_player.name = "ReplayCgPlayer"
	add_child(_replay_cg_player)
	_replay_cg_player.finished.connect(_on_replay_cg_finished)
	_replay_cg_player.play(
		str(step.get("path", "")),
		bool(step.get("skippable", true)),
		step.get("subtitles", []) as Array,
		step.get("ending", {}) as Dictionary,
		true)


func _on_replay_cg_finished(_skipped: bool) -> void:
	if _replay_cg_player != null and is_instance_valid(_replay_cg_player):
		_replay_cg_player.queue_free()
	_replay_cg_player = null
	# 重放结束/跳过：MV BGM 一起停（选关页本身保持静音）；loop=false 自然会结束，提前跳过必须在这里收掉。
	var bgm_player: BgmPlayer = BgmPlayerClass.acquire(get_tree())
	if bgm_player != null:
		bgm_player.stop()
	replay_cg_finished_count += 1



func _make_route_tag(line_id: String, line_color: Color) -> HBoxContainer:
	var tag: HBoxContainer = HBoxContainer.new()
	tag.name = "RouteTag"
	tag.add_theme_constant_override("separation", 8)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(_rule(Vector2(14.0, 2.0), line_color))
	tag.add_child(_sans_label(
		str(_graph.line_of(line_id).get("name", "")), 15, GEO_INK_DIM))
	return tag


func _make_inline_status(icon_key: String, text: String, color: Color) -> HBoxContainer:
	var group: HBoxContainer = HBoxContainer.new()
	group.name = "Status_%s" % text
	group.add_theme_constant_override("separation", 6)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiStyleClass.ui_texture(icon_key)
	icon.custom_minimum_size = Vector2(15.0, 15.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = color
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_child(icon)
	group.add_child(_sans_label(text, 15, color))
	return group


func _button_kind(high: bool, cleared: bool) -> String:
	if high:
		return "danger"
	if cleared:
		return "secondary"
	return "primary"


func _index_color(high: bool, cleared: bool, unlocked: bool, epic: bool = false) -> Color:
	if epic:
		return GEO_INK_EPIC
	if high:
		return GEO_INK_DANGER
	if cleared or unlocked:
		return UiStyleClass.GEO_ACCENT
	return GEO_INK_FAINT


func _set_row_hovered(row: PanelContainer, hovered: bool) -> void:
	if bool(row.get_meta("hovered", false)) == hovered:
		return
	row.set_meta("hovered", hovered)
	row.add_theme_stylebox_override("panel", UiStyleClass.slant_panel_style(hovered))


## 让行内除按钮外的装饰/文字不截获鼠标：整行点击与 hover 才能全区域生效。
func _ignore_decor_mouse(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Button:
			continue
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_decor_mouse(child)


# ---------------------------------------------------------------- 共用小件

func _sans_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _serif_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = _sans_label(text, font_size, color)
	if _serif_font != null:
		label.add_theme_font_override("font", _serif_font)
	return label


func _rule(minimum_size: Vector2, color: Color) -> ColorRect:
	var rule: ColorRect = ColorRect.new()
	rule.custom_minimum_size = minimum_size
	rule.color = color
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _gap_x(width: float) -> Control:
	var gap: Control = Control.new()
	gap.custom_minimum_size.x = width
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _gap_y(height: float) -> Control:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## 选中节点 → 记住选择 → 进选人界面。返回 false 表示关卡文件不存在（会给控制台报错）。
func enter_level(node: Dictionary) -> bool:
	var path: String = str(node.get("level_path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("LevelSelect: 关卡文件不存在：%s" % path)
		return false
	LevelPickClass.set_pick(str(node.get("id", "")), path)
	get_tree().change_scene_to_file(PARTY_SCENE)
	return true
