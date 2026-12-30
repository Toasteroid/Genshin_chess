extends Control
## 选人/出击准备页（重制版，2026-12-27 用户审核通过）：
## 晨雪玻璃版式——整页雪湖背景 + geo.sheet 1728×920 书页 + 左标题栏 + ScreenFrostFrame；
## 名单 3 列右上切角卡 + 右侧图鉴同款 kit.codex_dossier 卷宗（内滚区 560×620 + 自定义滚动条）；
## 所有原圆角矩形改为方角 + 右上切角（ChamferStyleBox）。
## 语义保持：固定必出名单（required_units 全锁）、配装四件套、立绘（有原图且非自动加入）、
## 高难度警告/敌情简报、出击 3 步（组队→写档→发请求）；数据/规则仍归 PartyBuilder / Save / BattleRequest / EnemyBriefing。
##
## 自由选人接口（预留，默认关闭；用户 2026-12-27 要求）：
##   外部（未来关卡数据/逻辑/测试）调用 set_free_selection_available(true, candidates, max_select, initial_selected)
##   → 底部出现「自由选人模式」提示；候选人卡片可多选切换；被选中的小人右上角显示对勾（kit.icon.check）；
##   max_select>0 时超出上限拒绝（Reject.warn + HUD 文案，严禁静默失败）。
##   真正的自由选人队伍构建尚未接入：若勾选结果与 PartyBuilder.selected 不一致，_build_party_members() 拒绝出击并留痕。

const PartyBuilderClass = preload("res://scripts/systems/campaign/party_builder.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")
const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")
const DetailClass = preload("res://scripts/ui/party_select_detail.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const ArtOverlayClass = preload("res://scripts/ui/party_select_art_overlay.gd")
const BriefingOverlayClass = preload("res://scripts/ui/party_select_briefing_overlay.gd")
const TitleRailClass = preload("res://scripts/ui/party_select_title_rail.gd")
const FooterClass = preload("res://scripts/ui/party_select_footer.gd")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const EnemyBriefingClass = preload("res://scripts/systems/campaign/enemy_briefing.gd")
const LoadoutPresetStoreClass = preload("res://scripts/systems/campaign/loadout_preset_store.gd")
const CodexNavClass = preload("res://scripts/ui/codex_nav.gd")
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")

const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const CODEX_SCENE: String = "res://scenes/ui/codex.tscn"
const PARTY_SELECT_SCENE: String = "res://scenes/ui/party_select.tscn"

## 关卡从哪来（AGENTS §12.2：生产代码不许写死具体地图）：
##   ① level_path_override（编辑器/调试显式指定）
##   ② 主页选关点过 → LevelPick
##   ③ 都没有 → campaign.json 的第一个节点（数据兜底）
@export_file("*.json") var level_path_override: String = ""
@export_file("*.json") var campaign_path: String = CAMPAIGN_PATH
## 本页最终用的关卡路径（解析结果，测试/诊断只读）
var resolved_level_path: String = ""
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
## 从敌情简报跳图鉴再返回时的一次性状态快照（仅内存；不落盘）
var _return_snapshot: Dictionary = {}

const FOOTER_BUTTON_HEIGHT: float = StyleClass.FOOTER_BUTTON_H
## T12 高难度选人提示 / 敌情简报（均由关卡 JSON difficulty=hard 驱动；普通关不存在这些控件）。
const HARD_WARNING_TEXT: String = "在高难度关卡中，请务必根据敌情简报选择合适的人员，并为人员配齐装备。"
## 史诗级（epic，用户 2026-12-31）：比高难度更强的一档提示文案
const EPIC_WARNING_TEXT: String = "在史诗级关卡中，请务必根据敌情简报选择合适的人员，并为人员配齐装备；每一步都可能决定成败。"
const HARD_WARNING_COLOR: Color = StyleClass.KIT_INK_DANGER
const BRIEFING_TITLE: String = "敌情简报"
const BRIEFING_SUBTITLE: String = "E N E M Y   B R I E F I N G"
const FREE_MODE_HINT_TEXT: String = "自由选人模式"
const ART_GAP: float = StyleClass.ART_GAP

var _builder = PartyBuilderClass.new()
## config -> {main, side, armor, gear}（选人界面的真实配装）
var _loadouts: Dictionary = {}
## 装备套组预设（每单位全局一份；进入本页时作为初始配装）
var _preset_store = LoadoutPresetStoreClass.new()
var _presets: Dictionary = {}
var _preset_button: Button = null
var _status: Label = null
var _detail: VBoxContainer = null
var _grid: GridContainer = null
var _selected: String = ""
var _previews: Dictionary = {}
var _cards: Dictionary = {}
var _checks: Dictionary = {}
## 立绘侧栏（用户 2026-11-25：点「切换立绘」→ 覆盖层向左展开盖住名单；右侧卷宗不动）
var _detail_panel: Control = null
var _art_overlay: PanelContainer = null
var _art_texture: TextureRect = null
var _art_button: Button = null
var _briefing_component: Control = null
var _art_expanded: bool = false
var _sheet_body: Control = null
var _footer = null
var _detail_scroll: ScrollContainer = null
var _detail_bar: VScrollBar = null
var _detail_bar_bound: bool = false
var _syncing_scroll: bool = false
var _launch_button: Button = null
var _back_button: Button = null
## T12 敌情简报（高难度才创建；测试/读回用）：按钮/弹层/文本/数据
var _briefing_button: Button = null
var _briefing_overlay: Control = null
var _briefing_label: Label = null
var _briefing_data: Dictionary = {}
var _warning_label: Label = null
var _warning_strip: PanelContainer = null
## 自由选人接口（默认关闭；接口见文件头注释）
var _free_selection_available: bool = false
var _free_candidates: Array[String] = []
var _free_selected: Array[String] = []
var _free_max_select: int = 0
var _free_hint: PanelContainer = null
var _free_hint_label: Label = null


func _ready() -> void:
	_build_background()
	resolved_level_path = _resolve_level_path()
	if resolved_level_path.is_empty():
		_show_fatal("读不到关卡配置：%s" % campaign_path)
		return
	if not _builder.prepare_from_file(resolved_level_path):
		_show_fatal("关卡数据有问题：" + "; ".join(_builder.errors))
		return
	_presets = _preset_store.load_all()
	for config: String in _builder.required_units:
		_loadouts[config] = _initial_loadout_for(config)
	_return_snapshot = CodexNavClass.take_party_snapshot()
	if not _return_snapshot.is_empty():
		_apply_snapshot_loadouts(_return_snapshot)
	_build_layout()
	if not _builder.required_units.is_empty():
		_select_unit(str(_builder.required_units[0]))
	if not _return_snapshot.is_empty():
		_restore_snapshot_view(_return_snapshot)


func _clean_loadout(config: String, raw: Dictionary) -> Dictionary:
	return LoadoutPresetStoreClass.clean_loadout(raw)


## 初始配装：该单位有合法全局预设就用预设，否则用单位/关卡默认。
## 预设条目过期/含开发者专属装备/文件被手改坏 → 明确告警并回退默认（不静默、不让坏预设卡死出击）。
func _initial_loadout_for(config: String) -> Dictionary:
	var fallback: Dictionary = _clean_loadout(config, _builder.default_loadout_of(config))
	var raw: Variant = _presets.get(config, null)
	if not (raw is Dictionary):
		return fallback
	var picked: Dictionary = _clean_loadout(config, raw as Dictionary)
	if not _loadout_allowed(picked):
		var why: String = "单位 %s 的装备预设无效或含已不可用条目（%s），回退默认配装" % [config, str(picked)]
		push_warning("PartySelect: " + why)
		Reject.warn("选人", "装备预设无效，已回退默认配装", why)
		return fallback
	return picked


## 从敌情简报跳图鉴再返回：还原跳转前的四件套配装（关卡必须一致；非法条目告警并保留当前有效配装）。
func _apply_snapshot_loadouts(snapshot: Dictionary) -> void:
	var snap_level: String = str(snapshot.get("level_path", ""))
	if not snap_level.is_empty() and snap_level != resolved_level_path:
		var mismatch: String = "敌情简报返回的关卡（%s）与当前关卡（%s）不一致，未还原配装" % [snap_level, resolved_level_path]
		push_warning("PartySelect: " + mismatch)
		Reject.warn("选人", "返回状态不匹配", mismatch)
		return
	var raw_map: Variant = snapshot.get("loadouts", null)
	if not (raw_map is Dictionary):
		return
	for config: String in _builder.required_units:
		var raw: Variant = (raw_map as Dictionary).get(config, null)
		if not (raw is Dictionary):
			continue
		var cleaned: Dictionary = _clean_loadout(config, raw as Dictionary)
		if _loadout_allowed(cleaned):
			_loadouts[config] = cleaned
		else:
			push_warning("PartySelect: 返回快照里单位 %s 的配装无效，保留有效配装" % config)


## 从敌情简报跳图鉴再返回：还原选中单位/详情页签/立绘展开/自由选人状态，并自动重新打开敌情简报。
func _restore_snapshot_view(snapshot: Dictionary) -> void:
	var selected: String = str(snapshot.get("selected", ""))
	if not selected.is_empty() and _builder.required_units.has(selected):
		_selected = ""
		_select_unit(selected)
		if _detail != null:
			_detail.set_active_tab(str(snapshot.get("detail_tab", "main")))
			_fill_detail(true)
	if bool(snapshot.get("art_expanded", false)) and not _art_expanded and _has_art(_selected):
		_expand_artwork()
	if bool(snapshot.get("free_available", false)):
		set_free_selection_available(true, snapshot.get("free_candidates", []),
			int(snapshot.get("free_max_select", 0)), snapshot.get("free_selected", []))
	if bool(snapshot.get("briefing_open", true)):
		_open_briefing()


## 预设/当前配装是否合法（主武器必须在可用武器表内；副武器/护甲/小道具允许空）。
func _loadout_allowed(loadout: Dictionary) -> bool:
	var weapons: Array[String] = WidgetsClass.weapon_ids()
	if not weapons.has(str(loadout.get("main", ""))):
		return false
	var side: String = str(loadout.get("side", ""))
	if not side.is_empty() and not weapons.has(side):
		return false
	var armor: String = str(loadout.get("armor", ""))
	if not armor.is_empty() and not WidgetsClass.equipment_ids("armor").has(armor):
		return false
	var gear: String = str(loadout.get("gear", ""))
	if not gear.is_empty() and not WidgetsClass.equipment_ids("gear").has(gear):
		return false
	return true


## 解析本页要用的关卡（优先级见文件头注释）。解析失败必须报错，不静默（AGENTS §11）。
func _resolve_level_path() -> String:
	if not level_path_override.is_empty():
		return level_path_override
	if LevelPickClass.has_pick():
		return LevelPickClass.level_path
	var graph: CampaignGraph = CampaignGraphClass.new()
	if graph.load_from_file(campaign_path):
		var fallback: String = graph.default_level_path()
		if not fallback.is_empty():
			return fallback
	push_error("PartySelect: campaign 没有可用节点，无法决定关卡：%s" % campaign_path)
	Reject.warn("选人", "读不到关卡配置", campaign_path)
	return ""


# ---------------------------------------------------------------- 版式骨架

func _build_background() -> void:
	var rect: TextureRect = TextureRect.new()
	rect.name = "Backdrop"
	rect.texture = UiStyleClass.ui_texture(StyleClass.BG_KEY)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_layout() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.name = "PageCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sheet: Panel = Panel.new()
	sheet.name = "Sheet"
	sheet.custom_minimum_size = StyleClass.SHEET_SIZE
	sheet.size = StyleClass.SHEET_SIZE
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
	_build_detail_panel()
	_build_footer()
	_build_art_overlay()
	var frost = ScreenFrostFrameClass.new()
	frost.name = "FrostFrame"
	add_child(frost)
	frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _is_high_difficulty():
		_build_briefing_overlay()


func _is_high_difficulty() -> bool:
	return _builder.level != null and _builder.level.is_high_difficulty()


func _is_epic() -> bool:
	return _builder.level != null and _builder.level.is_epic()


## 选人警告文案：epic 用史诗级文案，hard 用高难度文案（数据源都是 LevelContract.difficulty）
func _warning_text() -> String:
	return EPIC_WARNING_TEXT if _is_epic() else HARD_WARNING_TEXT


func _place(parent: Control, node: Control, pos: Vector2, target_size: Vector2) -> Control:
	parent.add_child(node)
	node.position = pos
	node.size = target_size
	return node


func _place_label(parent: Control, text: String, size: int, color: Color, pos: Vector2,
		target_size: Vector2, serif: bool = false) -> Label:
	var label: Label = StyleClass.label(text, size, color, serif)
	_place(parent, label, pos, target_size)
	return label


# ---------------------------------------------------------------- 左标题栏

func _build_title_rail() -> void:
	var rail = TitleRailClass.new()
	_sheet_body.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rail.setup(_builder.level, _is_high_difficulty(), _warning_text())
	_warning_label = rail.warning_label()
	_back_button = rail.back_button()
	_back_button.pressed.connect(_go_home)


func _go_home() -> void:
	get_tree().change_scene_to_file(HOME_SCENE)


# ---------------------------------------------------------------- 出战名单（3 列右上切角卡）

func _build_roster() -> void:
	var header: Label = _place_label(_sheet_body, "出战名单", 18, StyleClass.KIT_INK,
		Vector2(StyleClass.CONTENT_X, 50.0), Vector2(180.0, 26.0), true)
	header.name = "RosterTitle"
	_place(_sheet_body, StyleClass.rule(StyleClass.ROSTER_WIDTH, 1.0, StyleClass.ink_alpha(0.16)),
		Vector2(StyleClass.CONTENT_X, 82.0), Vector2(StyleClass.ROSTER_WIDTH, 1.0))
	_grid = GridContainer.new()
	_grid.name = "RosterGrid"
	_grid.columns = StyleClass.GRID_COLS
	_grid.add_theme_constant_override("h_separation", int(StyleClass.TILE_GAP))
	_grid.add_theme_constant_override("v_separation", int(StyleClass.TILE_GAP))
	_grid.position = Vector2(StyleClass.CONTENT_X, StyleClass.GRID_TOP)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_grid)
	for config: String in _builder.required_units:
		_add_tile(config)
	var remainder: int = _builder.required_units.size() % StyleClass.GRID_COLS
	if remainder != 0 and not _builder.required_units.is_empty():
		for _index: int in StyleClass.GRID_COLS - remainder:
			_grid.add_child(WidgetsClass.build_empty_slot())


func _add_tile(config: String) -> void:
	var summary: Dictionary = _builder.unit_summary(config)
	var parts: Dictionary = WidgetsClass.build_tile(summary, config, _on_card_pressed)
	_grid.add_child(parts["tile"])
	_cards[config] = parts["tile"] as Button
	_previews[config] = parts["preview"]
	_checks[config] = parts["check"] as Control
	var rotate: Button = parts["rotate"] as Button
	if rotate != null:
		var preview = parts["preview"]
		rotate.pressed.connect(func() -> void:
			(preview as Node2D).rotate_next()
			WidgetsClass.fit_preview(preview, (preview as Node2D).get_parent() as Control))


func _on_card_pressed(config: String) -> void:
	if _free_selection_available:
		_on_free_card_pressed(config)
	else:
		_select_unit(config)


func _refresh_card_styles() -> void:
	for config: String in _cards.keys():
		var card: Button = _cards[config] as Button
		var checked: bool = _free_selection_available and _free_selected.has(config)
		var highlighted: bool = checked if _free_selection_available else config == _selected
		card.add_theme_stylebox_override("normal", StyleClass.card_style(highlighted))
		card.add_theme_stylebox_override("hover", StyleClass.card_style(highlighted, not highlighted))
		card.add_theme_stylebox_override("pressed", StyleClass.card_style(true))
		card.set_meta("free_selected", checked)
		var check: Control = _checks.get(config, null) as Control
		if check != null:
			check.visible = checked


# ---------------------------------------------------------------- 右侧档案卷宗

func _build_detail_panel() -> void:
	_detail_panel = Control.new()
	_detail_panel.name = "DetailPanel"
	_detail_panel.position = Vector2(StyleClass.DETAIL_X, StyleClass.DETAIL_Y)
	_detail_panel.size = StyleClass.DETAIL_SIZE
	_detail_panel.custom_minimum_size = StyleClass.DETAIL_SIZE
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(_detail_panel)
	var frame: TextureRect = TextureRect.new()
	frame.name = "DossierFrame"
	frame.texture = UiStyleClass.ui_texture("kit.codex_dossier")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_child(frame)
	frame.position = Vector2.ZERO
	frame.size = StyleClass.DETAIL_SIZE
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.name = "DetailScroll"
	_detail_scroll.position = StyleClass.DETAIL_CONTENT_POS
	_detail_scroll.size = StyleClass.DETAIL_CONTENT_SIZE
	_detail_scroll.custom_minimum_size = StyleClass.DETAIL_CONTENT_SIZE
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_detail_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_detail_panel.add_child(_detail_scroll)
	_detail = DetailClass.new()
	_detail_scroll.add_child(_detail)
	_detail_bar = VScrollBar.new()
	_detail_bar.name = "DetailScrollBar"
	_detail_bar.position = StyleClass.DETAIL_BAR_POS
	_detail_bar.size = StyleClass.DETAIL_BAR_SIZE
	_detail_bar.custom_minimum_size = StyleClass.DETAIL_BAR_SIZE
	_detail_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_bar.modulate = Color(0.55, 0.67, 0.80, 0.95)
	_detail_bar.add_theme_stylebox_override("scroll", UiStyleClass.kit_scroll_track_style())
	_detail_bar.add_theme_stylebox_override("scroll_focus", UiStyleClass.kit_scroll_track_style())
	_detail_bar.add_theme_stylebox_override("grabber", UiStyleClass.kit_scroll_grabber_style("normal"))
	_detail_bar.add_theme_stylebox_override("grabber_highlight", UiStyleClass.kit_scroll_grabber_style("hover"))
	_detail_bar.add_theme_stylebox_override("grabber_pressed", UiStyleClass.kit_scroll_grabber_style("pressed"))
	_detail_bar.value_changed.connect(_on_detail_bar_changed)
	_detail_panel.add_child(_detail_bar)
	_schedule_scroll_refresh()


func _schedule_scroll_refresh() -> void:
	if not is_inside_tree():
		return
	_deferred_scroll_refresh.call_deferred()


func _deferred_scroll_refresh() -> void:
	await get_tree().process_frame
	_refresh_detail_scroll()


func _bind_detail_scroll() -> void:
	if _detail_scroll == null or _detail_bar == null or _detail_bar_bound:
		return
	var inner: VScrollBar = _detail_scroll.get_v_scroll_bar()
	if inner != null:
		inner.value_changed.connect(_on_inner_scroll_changed)
		_detail_bar_bound = true
	_refresh_detail_scroll()


func _refresh_detail_scroll() -> void:
	if _detail_scroll == null or _detail_bar == null or _detail == null:
		return
	if not _detail_bar_bound:
		_bind_detail_scroll()
	var content_h: float = maxf(_detail.get_combined_minimum_size().y, _detail_scroll.size.y)
	_syncing_scroll = true
	_detail_bar.min_value = 0.0
	_detail_bar.max_value = content_h
	_detail_bar.page = _detail_scroll.size.y
	_detail_bar.value = clampf(float(_detail_scroll.scroll_vertical), 0.0, maxf(0.0, content_h - _detail_scroll.size.y))
	_syncing_scroll = false


func _on_detail_bar_changed(value: float) -> void:
	if _syncing_scroll or _detail_scroll == null:
		return
	_syncing_scroll = true
	_detail_scroll.scroll_vertical = int(round(value))
	_syncing_scroll = false


func _on_inner_scroll_changed(value: float) -> void:
	if _syncing_scroll:
		return
	_syncing_scroll = true
	_detail_bar.value = value
	_syncing_scroll = false


func _fill_detail(reset_scroll: bool = true) -> void:
	if _selected.is_empty() or _detail == null:
		return
	var keep_scroll: int = _detail_scroll.scroll_vertical if _detail_scroll != null else 0
	var summary: Dictionary = _builder.unit_summary(_selected)
	var loadout: Dictionary = _loadouts.get(_selected, {}) as Dictionary
	_detail.setup(summary, _builder, _selected, loadout, _detail.active_tab(), _on_loadout_changed)
	if _detail_scroll != null:
		_detail_scroll.scroll_vertical = 0 if reset_scroll else keep_scroll
	_schedule_scroll_refresh()


func _select_unit(config: String) -> void:
	if config.is_empty():
		return
	if config == _selected and _detail != null and _detail.get_child_count() > 0:
		return   # 重复点同一个单位不重建（避免快速点击时堆积节点）
	_selected = config
	if _detail != null:
		_detail.set_active_tab("main")
	_refresh_card_styles()
	_fill_detail(true)
	_update_artwork(config)


## 保存当前选中单位的四件套配装为全局预设（覆盖旧预设；写盘失败/HUD 双通道留痕）。
func _on_save_preset_pressed() -> void:
	if _selected.is_empty():
		var why_none: String = "没有选中单位，无法保存预设"
		Reject.warn("选人", why_none)
		_set_status("保存预设失败：" + why_none, StyleClass.ERROR_INK)
		return
	var config: String = _selected
	var loadout: Dictionary = _clean_loadout(config, _loadouts.get(config, {}) as Dictionary)
	if not _loadout_allowed(loadout):
		var why_bad: String = "当前配装不合法（缺主武器或含不可用装备），未保存"
		Reject.warn("选人", "保存预设失败", why_bad)
		_set_status("保存预设失败：" + why_bad, StyleClass.ERROR_INK)
		return
	var result: Dictionary = _preset_store.save_preset(config, loadout)
	if not bool(result.get("ok", false)):
		var why: String = str(result.get("reason", "未知错误"))
		Reject.warn("选人", "保存装备预设失败", why)
		_set_status("保存预设失败：" + why, StyleClass.ERROR_INK)
		return
	_presets[config] = loadout.duplicate(true)
	var display: String = WidgetsClass.unit_display_name(_builder.unit_summary(config), config)
	print("[选人] 已保存 %s（%s）的装备预设：%s" % [display, config, str(loadout)])
	_set_status("已保存 %s 的装备预设" % display, StyleClass.KIT_INK)


func _on_loadout_changed(config: String, slot: String, id: String) -> void:
	var loadout: Dictionary = _loadouts.get(config, {}) as Dictionary
	loadout[slot] = id
	_loadouts[config] = loadout
	if _detail != null:
		_detail.set_active_tab(slot)
	if config == _selected:
		_fill_detail(false)
	else:
		_selected = config
		_refresh_card_styles()
		_fill_detail(true)
		_update_artwork(config)
	_refresh_status()


# ---------------------------------------------------------------- 底栏 + 自由选人接口

func _build_footer() -> void:
	_footer = FooterClass.new()
	_sheet_body.add_child(_footer)
	_footer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_footer.setup(_is_high_difficulty())
	_status = _footer.status_label()
	_free_hint = _footer.free_hint()
	_free_hint_label = _footer.free_hint_label()
	_launch_button = _footer.launch_button()
	_art_button = _footer.art_button()
	_briefing_button = _footer.briefing_button()
	_preset_button = _footer.preset_button()
	_launch_button.pressed.connect(_on_launch_pressed)
	_art_button.pressed.connect(_toggle_artwork)
	if _briefing_button != null:
		_briefing_button.pressed.connect(_open_briefing)
	if _preset_button != null:
		_preset_button.pressed.connect(_on_save_preset_pressed)


func set_free_selection_available(available: bool, candidates: Array = [], max_select: int = 0,
		initial_selected: Array = []) -> void:
	if not available:
		_free_selection_available = false
		_free_candidates.clear()
		_free_selected.clear()
		_free_max_select = 0
		_refresh_free_selection_ui()
		_refresh_status()
		return
	var requested: Array = candidates if not candidates.is_empty() else _builder.selectable
	var filtered: Array[String] = []
	for raw: Variant in requested:
		var cfg: String = str(raw)
		if not _builder.required_units.has(cfg):
			Reject.warn("选人", "自由选人候选不在本关名单", cfg)
			continue
		if not filtered.has(cfg):
			filtered.append(cfg)
	if filtered.is_empty():
		Reject.warn("选人", "自由选人没有可选角色", "candidates empty")
		_set_status("自由选人没有可选角色", StyleClass.ERROR_INK)
		return
	var source: Array = initial_selected if not initial_selected.is_empty() else filtered
	var picked: Array[String] = []
	for raw: Variant in source:
		var cfg: String = str(raw)
		if not filtered.has(cfg):
			Reject.warn("选人", "自由选人初始选中不在候选内", cfg)
			continue
		if not picked.has(cfg):
			picked.append(cfg)
	_free_max_select = maxi(0, max_select)
	if _free_max_select > 0 and picked.size() > _free_max_select:
		Reject.warn("选人", "自由选人初始选择超过上限", "%d/%d" % [picked.size(), _free_max_select])
		picked.resize(_free_max_select)
	_free_candidates = filtered
	_free_selected = picked
	_free_selection_available = true
	var view: String = _selected
	if not filtered.has(view) or not _free_selected.has(view):
		view = _free_selected[0] if not _free_selected.is_empty() else filtered[0]
	_refresh_free_selection_ui()
	if view != _selected:
		_selected = view
		if _detail != null:
			_detail.set_active_tab("main")
		_refresh_card_styles()
		_fill_detail(true)
		_update_artwork(view)
	else:
		_refresh_card_styles()
	_refresh_status()


func is_free_selection_available() -> bool:
	return _free_selection_available


func is_free_selection_mode() -> bool:
	return _free_selection_available


func free_selection_candidates() -> Array[String]:
	return _free_candidates.duplicate()


func free_selection_max() -> int:
	return _free_max_select


func free_selection_selected() -> Array[String]:
	return _free_selected.duplicate()


func free_selection_hint_text() -> String:
	return FREE_MODE_HINT_TEXT


func _refresh_free_selection_ui() -> void:
	if _footer != null:
		_footer.set_free_mode_visible(_free_selection_available)
	elif _free_hint != null:
		_free_hint.visible = _free_selection_available
	_refresh_card_styles()


func _on_free_card_pressed(config: String) -> void:
	if not _free_candidates.has(config):
		_select_unit(config)
		return
	if _free_selected.has(config):
		_free_selected.erase(config)
		_view_after_free_toggle(config)
		_refresh_free_selection_ui()
		_refresh_status()
		return
	if _free_max_select > 0 and _free_selected.size() >= _free_max_select:
		Reject.warn("选人", "自由选人已满", "%d/%d" % [_free_selected.size(), _free_max_select])
		_set_status("自由选人已满：最多可选 %d 人" % _free_max_select, StyleClass.ERROR_INK)
		_view_after_free_toggle(config)
		_refresh_free_selection_ui()
		return
	_free_selected.append(config)
	_view_after_free_toggle(config)
	_refresh_free_selection_ui()
	_refresh_status()


func _view_after_free_toggle(config: String) -> void:
	if config == _selected and _detail != null and _detail.get_child_count() > 0:
		return
	_selected = config
	if _detail != null:
		_detail.set_active_tab("main")
	_fill_detail(true)
	_update_artwork(config)


func _free_selection_matches_builder() -> bool:
	var builder_selected: Array = _builder.selected
	if _free_selected.size() != builder_selected.size():
		return false
	for config: String in _free_selected:
		if not builder_selected.has(config):
			return false
	return true


# ---------------------------------------------------------------- 出击（三步各自独立）

## 出击 = 三步各自独立（AGENTS §8.6：一个函数不做两件事）：
##   ① 组队（纯数据）→ ② 写存档（Save 服务）→ ③ 设置一次性战斗请求 → 切场景。
func _on_launch_pressed() -> void:
	var built: Dictionary = _build_party_members()
	if not bool(built.get("ok", false)):
		_set_status(str(built.get("reason", "")), StyleClass.ERROR_INK)
		return
	var saved: Dictionary = _write_party_slot(built.get("members", []))
	if not bool(saved.get("ok", false)):
		_set_status(str(saved.get("reason", "")), StyleClass.ERROR_INK)
		return
	_set_battle_request(built.get("party", []))
	get_tree().change_scene_to_file(BATTLE_SCENE)


## ① 按当前配装算出队伍（纯数据，不写盘、不发请求）。
## 成功 {ok: true, party, members}；失败 {ok: false, reason}。
func _build_party_members() -> Dictionary:
	if _free_selection_available and not _free_selection_matches_builder():
		var why: String = "自由选人逻辑尚未接入，不能按当前勾选出击"
		Reject.warn("选人", why, "free_selected=%s" % str(_free_selected))
		return {"ok": false, "reason": why}
	var party: Array[Dictionary] = _builder.build_party(_loadouts, DevModeClass.is_enabled())
	if not _builder.errors.is_empty():
		return {"ok": false, "reason": "不能出击：" + "; ".join(_builder.errors)}
	var members: Array[Dictionary] = []
	for member: Dictionary in party:
		members.append({
			"config": str(member.get("config", "")),
			"main_weapon": str(member.get("main_weapon", "")),
			"side_weapon": str(member.get("side_weapon", "")),
			"armor": str(member.get("armor", "")),
			"gear": str(member.get("gear", "")),
			"cell": member.get("cell", Vector2i.ZERO),
		})
	return {"ok": true, "reason": "", "party": party, "members": members}


## ② 只负责把队伍写进存档（存档唯一持有者是 Save 服务）。
func _write_party_slot(members: Array) -> Dictionary:
	var node: Node = get_node_or_null("/root/Save")
	if node == null:
		# 没有 Save 服务 = 装配错误：不许自造第二份（测试请注入真服务或直接测逻辑层）
		push_error("PartySelect: 没有 /root/Save，队伍无法落盘")
		return {"ok": false, "reason": "没有存档服务"}
	var result: Dictionary = node.record_party(
		_builder.level.id, _builder.level.map_res, _builder.level.seed, members)
	if not bool(result.get("ok", false)):
		return {"ok": false, "reason": "存档写入失败：" + str(result.get("reason", ""))}
	return {"ok": true, "reason": ""}


## ③ 只负责放好一次性战斗请求（切换场景是调用方的事）。
func _set_battle_request(party: Array) -> void:
	BattleRequestClass.set_pending(_builder.level.id, _builder.level.map_res, party)


func _refresh_status() -> void:
	_set_status("装备已就绪  可以出击", StyleClass.KIT_INK_DIM)


func _set_status(text: String, color: Color) -> void:
	if _footer != null:
		_footer.set_status(text, color)
	elif _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", color)


func _show_fatal(message: String) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(480.0, 420.0)
	panel.custom_minimum_size = Vector2(960.0, 0.0)
	panel.add_theme_stylebox_override("panel",
		UiStyleClass.kit_full_style("kit.modal_panel_danger", 68.0, 48.0, 68.0, 40.0))
	add_child(panel)
	panel.add_child(StyleClass.label(message, 16, StyleClass.KIT_INK_DANGER))


# ---------------------------------------------------------------- 立绘覆盖层

func _build_art_overlay() -> void:
	_art_overlay = ArtOverlayClass.new()
	_sheet_body.add_child(_art_overlay)
	_art_texture = _art_overlay.texture_node()


func _has_art(config: String) -> bool:
	var summary: Dictionary = _builder.unit_summary(config)
	var avatar: String = str(summary.get("avatar", ""))
	var path: String = "res://assets/ui/avatar/full_pic_in_scenerio/%s.png" % avatar
	return not avatar.is_empty() and ResourceLoader.exists(path) and not _builder.auto_units.has(config)


func _toggle_artwork() -> void:
	if _art_button != null and not _art_button.visible:
		return
	if _art_expanded:
		_close_artwork()
	else:
		_expand_artwork()


func _expand_artwork() -> void:
	if not _has_art(_selected):
		return
	_art_expanded = true
	_art_overlay.open()
	if _art_button != null:
		_art_button.text = "收起立绘"
	if _footer != null:
		_footer.layout_buttons()


func _close_artwork() -> void:
	if not _art_expanded and (_art_overlay == null or not _art_overlay.visible):
		return
	_art_expanded = false
	_art_overlay.close()
	if _art_button != null:
		_art_button.text = "切换立绘"
	if _footer != null:
		_footer.layout_buttons()




func _update_artwork(config: String) -> void:
	var summary: Dictionary = _builder.unit_summary(config)
	var has_art: bool = _has_art(config)
	if _footer != null:
		_footer.set_art_visible(has_art)
	elif _art_button != null:
		_art_button.visible = has_art
	if has_art:
		var avatar: String = str(summary.get("avatar", ""))
		var path: String = "res://assets/ui/avatar/full_pic_in_scenerio/%s.png" % avatar
		var cell: Vector2i = WidgetsClass._cell_of(summary)
		_art_overlay.set_content(WidgetsClass.unit_display_name(summary, config),
			StyleClass.spaced(str(summary.get("name_en", ""))),
			"元素  %s    定位  %s    出生位置  %d, %d" % [
				UiStyleClass.element_name(str(summary.get("element", ""))), str(summary.get("role", "")),
				cell.x, cell.y],
			_cropped_art(path))
	else:
		if _art_overlay != null:
			_art_overlay.set_content("", "", "", null)
		if _art_expanded:
			_close_artwork()


## 立绘原图四周有大片透明留白；裁到实际内容，让角色在展示板里尽量大（完整显示角色）。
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


func artwork_visible() -> bool:
	return _art_expanded and _art_overlay != null and _art_overlay.visible \
		and _art_overlay.modulate.a > 0.5 and _art_texture != null and _art_texture.texture != null


# ---------------------------------------------------------------- T12 敌情简报（仅高难度）

func has_difficulty_warning() -> bool:
	return _warning_label != null and _warning_label.visible


func difficulty_warning_text() -> String:
	return _warning_label.text if _warning_label != null else ""


func has_briefing_button() -> bool:
	return _briefing_button != null and _briefing_button.visible


func preset_button() -> Button:
	return _preset_button


## 测试/诊断用：本页使用的预设存储（含隔离路径）
func preset_store():
	return _preset_store


func loadout_of(config: String) -> Dictionary:
	return _clean_loadout(config, _loadouts.get(config, {}) as Dictionary)


func is_briefing_open() -> bool:
	return _briefing_overlay != null and _briefing_overlay.visible


func briefing_text() -> String:
	return _briefing_label.text if _briefing_label != null else ""


func briefing_data() -> Dictionary:
	return _briefing_data.duplicate(true)


func _build_briefing_overlay() -> void:
	_briefing_component = BriefingOverlayClass.new()
	_briefing_overlay = _briefing_component as Control
	add_child(_briefing_overlay)
	_briefing_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing_label = _briefing_component.label_node()
	_briefing_component.enemy_link_pressed.connect(_on_briefing_enemy_link_pressed)


func _open_briefing() -> void:
	if _briefing_overlay == null:
		push_error("PartySelect: 当前关卡不是高难度，或敌情简报弹层未装配")
		return
	if _briefing_data.is_empty():
		_briefing_data = EnemyBriefingClass.build(_builder.level)
	if not bool(_briefing_data.get("ok", false)):
		var why: String = str(_briefing_data.get("error", "敌情简报生成失败"))
		push_error("PartySelect: " + why)
		Reject.warn("选人", "敌情简报生成失败", why)
		_set_status("敌情简报生成失败：" + why, StyleClass.ERROR_INK)
		return
	_briefing_label.text = str(_briefing_data.get("text", ""))
	if _briefing_component != null:
		var entries: Array = _briefing_data.get("entries", []) as Array
		var clickable: Dictionary = {}
		for raw_entry: Variant in entries:
			if not (raw_entry is Dictionary):
				continue
			var cfg: String = str((raw_entry as Dictionary).get("config", ""))
			if not cfg.is_empty() and CodexCatalogClass.has_entry(cfg):
				clickable[cfg] = true
		_briefing_component.open_with(_briefing_label.text, entries, clickable)
	else:
		_briefing_overlay.visible = true


## 简报里的敌人超链接：保存选人页状态并切到图鉴对应条目；返回时由 _ready 还原。
func _on_briefing_enemy_link_pressed(unit_config: String) -> void:
	if unit_config.is_empty():
		return
	if not CodexCatalogClass.has_entry(unit_config):
		var why: String = "图鉴中没有该敌人的条目：%s" % unit_config
		push_warning("PartySelect: " + why)
		Reject.warn("选人", "无法打开图鉴", why)
		_set_status(why, StyleClass.ERROR_INK)
		return
	var snapshot: Dictionary = _build_return_snapshot()
	CodexNavClass.begin_from_briefing(unit_config, snapshot, PARTY_SELECT_SCENE)
	var err: Error = get_tree().change_scene_to_file(CODEX_SCENE)
	if err != OK:
		CodexNavClass.clear()
		var fail_text: String = "打开图鉴失败：%s" % error_string(err)
		push_error("PartySelect: " + fail_text)
		Reject.warn("选人", "打开图鉴失败", fail_text)
		_set_status(fail_text, StyleClass.ERROR_INK)


## 返回快照：关卡 + 全部配装 + 选中单位 + 详情页签 + 立绘/自由选人状态（简报返回后自动重开简报）。
func _build_return_snapshot() -> Dictionary:
	return {
		"level_path": resolved_level_path,
		"loadouts": _loadouts.duplicate(true),
		"selected": _selected,
		"detail_tab": _detail.active_tab() if _detail != null else "main",
		"art_expanded": _art_expanded,
		"free_available": _free_selection_available,
		"free_candidates": _free_candidates.duplicate(),
		"free_selected": _free_selected.duplicate(),
		"free_max_select": _free_max_select,
		"briefing_open": true,
	}


func briefing_overlay():
	return _briefing_component


func _close_briefing() -> void:
	if _briefing_component != null:
		_briefing_component.close()
	elif _briefing_overlay != null:
		_briefing_overlay.visible = false
