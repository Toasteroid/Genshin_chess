extends Control
## P2 选人界面（妖精村）：左侧 4 列小人（英文名在上、中文名在下，右上角可旋转），右侧显示选中单位详情。

const PartyBuilderClass = preload("res://scripts/systems/campaign/party_builder.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const EnemyBriefingClass = preload("res://scripts/systems/campaign/enemy_briefing.gd")

const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"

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
const PAGE_BG_TOP: Color = Color("0b1219")
const PAGE_BG_BOTTOM: Color = Color("102028")
const CARD_BG: Color = Color("141d27")

var _builder = PartyBuilderClass.new()
## config -> {main, side, armor, gear}（选人界面的真实配装）
var _loadouts: Dictionary = {}
var _status: Label = null
var _detail: VBoxContainer = null
var _grid: GridContainer = null
var _selected: String = ""
var _previews: Dictionary = {}
## 立绘侧栏（用户 2026-11-25：点「切换立绘」→ 侧栏向左展开 → 淡入立绘）
var _detail_panel: PanelContainer = null
## 立绘覆盖层：从侧栏左边界向左展开，盖住左侧选单；右侧不动。
var _art_overlay: PanelContainer = null
var _art_texture: TextureRect = null
var _art_label: Label = null
var _art_button: Button = null
var _art_expanded: bool = false
var _art_tween: Tween = null
const DETAIL_WIDTH: float = 560.0
## 底栏三个按钮统一高度（出击/返回/切换立绘），避免「出击比别的高一截」把底栏顶出画面。
const FOOTER_BUTTON_HEIGHT: float = 44.0
const ART_WIDTH: float = 960.0
const ART_GAP: float = 8.0
## T12 高难度选人提示 / 敌情简报（均由关卡 JSON difficulty=hard 驱动；普通关不存在这些控件）。
const HARD_WARNING_TEXT: String = "在高难度关卡中，请务必根据敌情简报选择合适的人员，并为人员配齐装备。"
const HARD_WARNING_COLOR: Color = Color("ff9a8f")
const BRIEFING_TITLE: String = "敌情简报"
## 敌情简报（高难度才创建；测试/读回用）：按钮/弹层/文本/数据
var _briefing_button: Button = null
var _briefing_overlay: Control = null
var _briefing_label: Label = null
var _briefing_data: Dictionary = {}
var _warning_label: Label = null


func _ready() -> void:
	_build_background()
	resolved_level_path = _resolve_level_path()
	if resolved_level_path.is_empty():
		_show_fatal("读不到关卡配置：%s" % campaign_path)
		return
	if not _builder.prepare_from_file(resolved_level_path):
		_show_fatal("关卡数据有问题：" + "; ".join(_builder.errors))
		return
	for config: String in _builder.required_units:
		_loadouts[config] = _builder.default_loadout_of(config)
	_build_layout()
	if not _builder.required_units.is_empty():
		_select_unit(_builder.required_units[0])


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
	for config: String in _builder.required_units:
		_add_tile(config)
	# 补空槽到整行（4 的倍数）：2 人 → 2 个空槽；5 人 → 第二行 3 个空槽
	var remainder: int = _builder.required_units.size() % _grid.columns
	if remainder != 0:
		for slot_index: int in _grid.columns - remainder:
			_grid.add_child(WidgetsClass.build_empty_slot())
	_detail_panel = PanelContainer.new()
	_detail_panel.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_panel.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, Color("2a3a4a"), 18, 20))
	body.add_child(_detail_panel)
	# 详情内容自己可滚动：内容再长也不会把底栏（出击按钮）顶出画面（用户 2026-12-13 报障：底部溢出）。
	var detail_scroller: ScrollContainer = ScrollContainer.new()
	detail_scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_panel.add_child(detail_scroller)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 10)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroller.add_child(_detail)
	_build_art_overlay()
	if _is_high_difficulty():
		_warning_label = UiStyleClass.label(HARD_WARNING_TEXT, 15, HARD_WARNING_COLOR, true)
		_warning_label.name = "DifficultyWarning"
		_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_warning_label.custom_minimum_size = Vector2(0, 24)
		column.add_child(_warning_label)
	column.add_child(_make_footer())
	if _is_high_difficulty():
		_build_briefing_overlay()


func _is_high_difficulty() -> bool:
	return _builder.level != null and _builder.level.is_high_difficulty()


func _make_header() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var text_column: VBoxContainer = VBoxContainer.new()
	text_column.add_theme_constant_override("separation", 4)
	var level_title: String = str(_builder.level.title)
	text_column.add_child(UiStyleClass.label("%s 出击准备" % level_title, 34, UiStyleClass.TEXT_MAIN, true))
	text_column.add_child(UiStyleClass.label("%s   %d×%d" % [_builder.level.title, _builder.level.grid_size.x, _builder.level.grid_size.y], 14, UiStyleClass.TEXT_DIM))
	row.add_child(text_column)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var locked_count: int = _builder.required_units.size()
	var locked_text: String = "%d 人%s已锁定" % [locked_count, "均" if locked_count > 1 else ""]
	row.add_child(UiStyleClass.pill(locked_text, Color("2a3a4a")))
	row.add_child(UiStyleClass.pill("点小人右上角旋转", Color("1b2735"), Color("33475c")))
	return row


func _add_tile(config: String) -> void:
	var summary: Dictionary = _builder.unit_summary(config)
	var parts: Dictionary = WidgetsClass.build_tile(summary, config, _select_unit)
	_grid.add_child(parts["tile"])
	_previews[config] = parts["preview"]
	(parts["rotate"] as Button).pressed.connect(func() -> void:
		(parts["preview"] as Node2D).rotate_next()
		WidgetsClass.fit_preview(parts["preview"], (parts["preview"] as Node2D).get_parent()))


func _select_unit(config: String) -> void:
	if config.is_empty():
		return
	if config == _selected and _detail.get_child_count() > 0:
		return   # 重复点同一个单位不重建（避免快速点击时堆积节点）
	_selected = config
	_refresh_borders()
	WidgetsClass.fill_detail(_detail, _builder.unit_summary(config), _builder, config,
		_on_loadout_changed, true, _loadouts.get(config, {}) as Dictionary)
	_update_artwork(config)


func _on_loadout_changed(config: String, slot: String, id: String) -> void:
	var loadout: Dictionary = _loadouts.get(config, {}) as Dictionary
	loadout[slot] = id
	_loadouts[config] = loadout
	# 立即重建当前详情，页签属性跟着换
	_selected = ""
	_select_unit(config)
	_refresh_status()


func _refresh_borders() -> void:
	for node: Node in _grid.get_children():
		if not (node is PanelContainer) or not node.has_meta("unit_config"):
			continue
		var tile: PanelContainer = node
		var config: String = str(tile.get_meta("unit_config", ""))
		if config.is_empty():
			continue
		var summary: Dictionary = _builder.unit_summary(config)
		var accent: Color = UiStyleClass.element_color(str(summary.get("element", "")))
		var border: Color = accent if config == _selected else Color("2a3a4a")
		tile.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, border, 16, 12))


func _make_footer() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_status = UiStyleClass.label("", 13, UiStyleClass.TEXT_DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	if _is_high_difficulty():
		_briefing_button = Button.new()
		_briefing_button.text = "敌情简报"
		_briefing_button.name = "BriefingButton"
		_briefing_button.custom_minimum_size = Vector2(120, FOOTER_BUTTON_HEIGHT)
		_briefing_button.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("1f1416"), Color("b8403a"), 10, 14))
		_briefing_button.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("2e1b1d"), Color("ff8a82"), 10, 14))
		_briefing_button.add_theme_color_override("font_color", Color("ffd7d2"))
		_briefing_button.pressed.connect(_open_briefing)
		row.add_child(_briefing_button)
	_art_button = Button.new()
	_art_button.text = "切换立绘"
	_art_button.name = "ArtToggle"
	_art_button.custom_minimum_size = Vector2(120, FOOTER_BUTTON_HEIGHT)
	_art_button.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	_art_button.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
	_art_button.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	_art_button.pressed.connect(_toggle_artwork)
	row.add_child(_art_button)
	var back: Button = Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(120, FOOTER_BUTTON_HEIGHT)
	back.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	back.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
	back.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	row.add_child(back)
	var launch: Button = Button.new()
	launch.text = "出击"
	# 2026-12-13 用户口径：出击按钮偏大、把底栏顶出画面 —— 统一成和返回/切换立绘同一档高度。
	launch.custom_minimum_size = Vector2(150, FOOTER_BUTTON_HEIGHT)
	launch.add_theme_stylebox_override("normal", UiStyleClass.panel_style(UiStyleClass.ACCENT, UiStyleClass.ACCENT, 10, 12))
	launch.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("4a90ff"), Color("7fb4ff"), 10, 12))
	launch.add_theme_color_override("font_color", Color.WHITE)
	launch.add_theme_font_size_override("font_size", 18)
	launch.pressed.connect(_on_launch_pressed)
	row.add_child(launch)
	_refresh_status()
	return row


## 出击 = 三步各自独立（AGENTS §8.6：一个函数不做两件事）：
##   ① 组队（纯数据）→ ② 写存档（Save 服务）→ ③ 设置一次性战斗请求 → 切场景。
func _on_launch_pressed() -> void:
	var built: Dictionary = _build_party_members()
	if not bool(built.get("ok", false)):
		_set_status(str(built.get("reason", "")), Color("ff8a8a"))
		return
	var saved: Dictionary = _write_party_slot(built.get("members", []))
	if not bool(saved.get("ok", false)):
		_set_status(str(saved.get("reason", "")), Color("ff8a8a"))
		return
	_set_battle_request(built.get("party", []))
	get_tree().change_scene_to_file(BATTLE_SCENE)


## ① 按当前配装算出队伍（纯数据，不写盘、不发请求）。
## 成功 {ok: true, party, members}；失败 {ok: false, reason}。
func _build_party_members() -> Dictionary:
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
	_set_status("队伍 %d 人   装备已就绪" % _builder.selected.size(), UiStyleClass.TEXT_DIM)


func _set_status(text: String, color: Color) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", color)


func _show_fatal(message: String) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER)
	add_child(column)
	column.add_child(UiStyleClass.label(message, 16, Color("ff8a8a")))


## 立绘覆盖层：作为页面顶层子节点，右侧贴住侧栏左边界；展开时只向左长，左侧选单被盖住。
func _build_art_overlay() -> void:
	_art_overlay = PanelContainer.new()
	_art_overlay.name = "ArtOverlay"
	_art_overlay.visible = false
	_art_overlay.size = Vector2(0.0, 0.0)
	var style: StyleBoxFlat = UiStyleClass.panel_style(Color(0.05, 0.08, 0.11, 0.97), Color(0.20, 0.30, 0.40, 0.9), 18, 0)
	_art_overlay.add_theme_stylebox_override("panel", style)
	add_child(_art_overlay)
	_art_texture = TextureRect.new()
	_art_texture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_texture.offset_left = 6.0
	_art_texture.offset_right = -6.0
	_art_texture.offset_top = 6.0
	_art_texture.offset_bottom = -6.0
	_art_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_texture.modulate.a = 0.0
	_art_overlay.add_child(_art_texture)
	_art_label = UiStyleClass.label("", 14, UiStyleClass.TEXT_DIM)
	_art_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_art_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_label.modulate.a = 0.0
	_art_overlay.add_child(_art_label)


## 右侧贴住侧栏左边界：overlay 的右边界固定 = 侧栏 global 左边界 - 间隙。
func _art_right_edge() -> float:
	var page_left: float = get_global_rect().position.x
	return _detail_panel.get_global_rect().position.x - page_left - ART_GAP


func _place_overlay(width: float) -> void:
	var clamped: float = maxf(width, 0.0)
	# 宽度接近 0 时直接隐藏：否则 1px 边框会留下一条竖线（收起时闪一下的元凶）
	_art_overlay.visible = clamped > 2.0
	if not _art_overlay.visible:
		_art_overlay.size = Vector2(0.0, 0.0)
		return
	var right_edge: float = _art_right_edge()
	var top: float = _detail_panel.get_global_rect().position.y - get_global_rect().position.y
	var height: float = _detail_panel.size.y
	_art_overlay.position = Vector2(right_edge - clamped, top)
	_art_overlay.size = Vector2(clamped, height)


func _toggle_artwork() -> void:
	if _art_button != null and not _art_button.visible:
		return
	if _art_expanded:
		_close_artwork()
	else:
		_expand_artwork()


func _expand_artwork() -> void:
	_art_expanded = true
	_art_overlay.modulate.a = 1.0
	_place_overlay(0.0)
	_kill_art_tween()
	_art_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_art_tween.tween_method(_place_overlay, 0.0, ART_WIDTH, 0.28)
	_art_tween.tween_property(_art_texture, "modulate:a", 1.0, 0.26).set_delay(0.16)
	_art_tween.tween_property(_art_label, "modulate:a", 1.0, 0.26).set_delay(0.16)
	if _art_button != null:
		_art_button.text = "收起立绘"


## 收起：即使按钮被隐藏（切到 NPC）也必须能收起，所以不检查按钮可见性。
func _close_artwork() -> void:
	if not _art_expanded and not _art_overlay.visible:
		return
	_art_expanded = false
	_kill_art_tween()
	_art_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_art_tween.tween_property(_art_texture, "modulate:a", 0.0, 0.12)
	_art_tween.tween_property(_art_label, "modulate:a", 0.0, 0.12)
	_art_tween.tween_method(_place_overlay, _art_overlay.size.x, 0.0, 0.26).set_delay(0.12)
	_art_tween.chain().tween_callback(func() -> void: _place_overlay(0.0))
	if _art_button != null:
		_art_button.text = "切换立绘"


func _kill_art_tween() -> void:
	if _art_tween != null and _art_tween.is_valid():
		_art_tween.kill()

## 选中单位的立绘；NPC 没有立绘 → 隐藏切换按钮，并自动收起。
func _update_artwork(config: String) -> void:
	var summary: Dictionary = _builder.unit_summary(config)
	var avatar: String = str(summary.get("avatar", ""))
	var path: String = "res://assets/ui/avatar/full_pic_in_scenerio/%s.png" % avatar
	var has_art: bool = not avatar.is_empty() and ResourceLoader.exists(path) and not _builder.auto_units.has(config)
	if _art_button != null:
		_art_button.visible = has_art
	if has_art:
		_art_texture.texture = _cropped_art(path)
		_art_label.text = ""
	else:
		_art_texture.texture = null
		_art_label.text = ""
		if _art_expanded:
			_close_artwork()


## 立绘原图四周有大片透明留白；裁到实际内容，让角色在侧栏里尽量大（用户要求完整显示角色）。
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


# ---------------------------------------------------------------- T12 敌情简报（仅高难度）

func has_difficulty_warning() -> bool:
	return _warning_label != null and _warning_label.visible


func difficulty_warning_text() -> String:
	return _warning_label.text if _warning_label != null else ""


func has_briefing_button() -> bool:
	return _briefing_button != null and _briefing_button.visible


func is_briefing_open() -> bool:
	return _briefing_overlay != null and _briefing_overlay.visible


func briefing_text() -> String:
	return _briefing_label.text if _briefing_label != null else ""


func briefing_data() -> Dictionary:
	return _briefing_data.duplicate(true)


func _build_briefing_overlay() -> void:
	_briefing_overlay = Control.new()
	_briefing_overlay.name = "BriefingOverlay"
	_briefing_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_briefing_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_briefing_overlay.visible = false
	_briefing_overlay.z_index = 50
	add_child(_briefing_overlay)
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.02, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_briefing_overlay.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_briefing_overlay.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "BriefingPanel"
	panel.custom_minimum_size = Vector2(820, 0)
	var style: StyleBoxFlat = UiStyleClass.panel_style(Color("171316"), Color("a83832"), 16, 26)
	style.shadow_color = Color(0.75, 0.12, 0.10, 0.42)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(UiStyleClass.label(BRIEFING_TITLE, 26, Color("ffd7d2"), true))
	var rule: ColorRect = ColorRect.new()
	rule.color = Color("8a2b2b")
	rule.custom_minimum_size = Vector2(0, 2)
	col.add_child(rule)
	_briefing_label = UiStyleClass.label("", 17, UiStyleClass.TEXT_MAIN)
	_briefing_label.name = "BriefingText"
	_briefing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_briefing_label.custom_minimum_size = Vector2(760, 0)
	col.add_child(_briefing_label)
	var row: HBoxContainer = HBoxContainer.new()
	col.add_child(row)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var close: Button = Button.new()
	close.name = "BriefingClose"
	close.text = "关闭"
	close.custom_minimum_size = Vector2(120, 42)
	close.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("2a1b1c"), Color("a83832"), 10, 12))
	close.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("3a2425"), Color("ff8a82"), 10, 12))
	close.add_theme_color_override("font_color", Color("ffd7d2"))
	close.pressed.connect(_close_briefing)
	row.add_child(close)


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
		_set_status("敌情简报生成失败：" + why, Color("ff8a8a"))
		return
	_briefing_label.text = str(_briefing_data.get("text", ""))
	_briefing_overlay.visible = true


func _close_briefing() -> void:
	if _briefing_overlay != null:
		_briefing_overlay.visible = false


func artwork_visible() -> bool:
	return _art_expanded and _art_overlay.visible and _art_texture.modulate.a > 0.5
