extends Control
## 主页 → 选关（流程图扩展版）：读 campaign.json 的节点，按节点的 pos 摆放；线色来自角色视角主线。
## 当前只有 1 个节点（妖精村第一关），但数据/接口已经是流程图结构。

const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const LevelContractClass = preload("res://scripts/systems/campaign/level_contract.gd")

const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const PARTY_SCENE: String = "res://scenes/ui/party_select.tscn"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")
const PAGE_BG_TOP: Color = Color("0b1219")
const PAGE_BG_BOTTOM: Color = Color("102028")
const CARD_BG: Color = Color("141d27")
const ACCENT: Color = Color("2f7bff")
const NODE_WIDTH: float = 420.0
const NODE_HEIGHT: float = 230.0
## 高难度卡（T12：关卡 JSON difficulty=hard 驱动）：暗红主色 + 发光红边，区别于普通关的蓝卡。
const HARD_CARD_BG: Color = Color("2a1216")
const HARD_ACCENT: Color = Color("d0453f")
const HARD_TITLE: Color = Color("ffe1dc")
const HARD_GLOW: Color = Color(1.0, 0.24, 0.18, 0.55)
const HARD_GLOW_SIZE: int = 16
const COLUMN_STEP: float = 470.0
const ROW_STEP: float = 280.0

var _graph = CampaignGraphClass.new()
var _levels: Array = []
var _progress: CampaignProgress = null
## 关卡 id → 「进入关卡 / 再次挑战」按钮（只读查询用：测试断言玩家看得到的状态）
var card_buttons: Dictionary = {}
## 测试注入：绑到独立存档目录的进度；为空时用 Save 服务（真实流程）
var progress_override: CampaignProgress = null


func _ready() -> void:
	# 本页没有自己的 BGM：进页先静音，否则上一关的战斗曲会一直响到选关界面
	# （和「首页音乐带进关卡」是同一类串场问题，用户 2026-12-06 报障）。
	_stop_music()
	if progress_override != null:
		_progress = progress_override
	elif get_node_or_null("/root/Save") != null:
		# 进度只有一份（Save 服务持有），页面不自己 new store
		var service: Node = get_node_or_null("/root/Save")
		service.ensure()
		_progress = service.progress
	else:
		# 没有 Save 服务 = 装配错误（测试请注入 progress_override，不要自造第二份进度）
		push_error("LevelSelect: 没有 /root/Save，进度不可读（徽标将按未通关显示）")
	_build_background()
	_load_campaign()
	_build_layout()
	_build_continue_button()


## 「继续战斗」：存档里有战斗快照时出现（战斗中退出过），点一下直接回到那一手。
## 没有快照就不显示 —— 不留一个点了没反应的按钮。
func _build_continue_button() -> void:
	var service: Node = get_node_or_null("/root/Save")
	if service == null or not bool(service.has_battle()):
		return
	var button: Button = Button.new()
	button.name = "ContinueBattle"
	button.text = "继续战斗（%s）" % str(service.battle_level_id())
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 0.0
	button.anchor_bottom = 0.0
	button.offset_left = -320.0
	button.offset_right = -60.0
	button.offset_top = 40.0
	button.offset_bottom = 96.0
	button.pressed.connect(_on_continue_battle)
	add_child(button)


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


func _load_campaign() -> void:
	if not _graph.load_from_file(CAMPAIGN_PATH):
		push_error("LevelSelect: 流程图数据有误：%s" % "; ".join(_graph.errors))
	_levels = _graph.nodes


func _build_layout() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(UiStyleClass.label("寂静的春天", 36, UiStyleClass.TEXT_MAIN, true))
	column.add_child(UiStyleClass.label("选择关卡", 16, UiStyleClass.TEXT_DIM))
	column.add_child(_make_legend())
	var graph_area: Control = Control.new()
	graph_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(graph_area)
	var cards: Array[Control] = []
	for node: Dictionary in _levels:
		var card: Control = _make_node_card(node)
		graph_area.add_child(card)
		cards.append(card)
	# UI 统一（用户 2026-12-13：两张卡高度不一样）：全部按最高的那张对齐。
	# 内容（副标题长短、有没有「已通关」徽标）会决定各自的最小高度，这里在布局后收敛到同一个值。
	_equalize_card_heights(cards)
	var back: Button = Button.new()
	back.text = "返回主页"
	back.custom_minimum_size = Vector2(140, 44)
	back.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	back.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), ACCENT, 10, 14))
	back.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	column.add_child(back)


## 关卡卡样式（T12）：普通 = 原蓝卡；高难度 = 暗红底 + 红描边 + 发光阴影。
func _card_panel_style(high: bool, accent: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = UiStyleClass.panel_style(HARD_CARD_BG if high else CARD_BG, accent, 18, 20)
	if high:
		style.border_width_left = 2
		style.border_width_right = 2
		style.border_width_top = 2
		style.border_width_bottom = 2
		style.shadow_color = HARD_GLOW
		style.shadow_size = HARD_GLOW_SIZE
		style.shadow_offset = Vector2.ZERO
	return style


## 把同屏的关卡卡统一到同一个高度（取最高那张的最小高度），宽度也统一。
func _equalize_card_heights(cards: Array[Control]) -> void:
	if cards.is_empty():
		return
	var tallest: float = NODE_HEIGHT
	for card: Control in cards:
		tallest = maxf(tallest, card.get_combined_minimum_size().y)
	for card: Control in cards:
		card.custom_minimum_size = Vector2(NODE_WIDTH, tallest)
		card.size = Vector2(NODE_WIDTH, tallest)


func _make_legend() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for line: Dictionary in _graph.lines:
		row.add_child(UiStyleClass.pill(str(line.get("name", "")), Color(0.08, 0.12, 0.17), _graph.line_color(str(line.get("id", "")))))
	return row


func _make_node_card(node: Dictionary) -> Control:
	var line_color: Color = _graph.line_color(str(node.get("line", "")))
	var level_path: String = str(node.get("level_path", ""))
	var high: bool = LevelContractClass.is_high_difficulty_file(level_path)
	var accent: Color = HARD_ACCENT if high else line_color
	var pos: Vector2i = node.get("pos", Vector2i.ZERO)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(NODE_WIDTH, NODE_HEIGHT)
	card.position = Vector2(pos.x * COLUMN_STEP, pos.y * ROW_STEP)
	card.size = Vector2(NODE_WIDTH, NODE_HEIGHT)
	card.add_theme_stylebox_override("panel", _card_panel_style(high, accent))
	card.set_meta("level_id", str(node.get("id", "")))
	card.set_meta("line_id", str(node.get("line", "")))
	card.set_meta("high_difficulty", high)
	card.set_meta("difficulty", "hard" if high else "normal")
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			enter_level(node))
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	card.add_child(body)
	body.add_child(UiStyleClass.pill(str(_graph.line_of(str(node.get("line", ""))).get("name", "")), Color(0.08, 0.12, 0.17), accent))
	var title: Label = UiStyleClass.label(str(node.get("title", "未命名关卡")), 24, HARD_TITLE if high else UiStyleClass.TEXT_MAIN, true)
	# 标题单行：长标题不许把卡片撑高（用户 2026-12-13：两张卡高度不统一）
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size = Vector2(0, 32)
	body.add_child(title)
	var subtitle: Label = UiStyleClass.label(str(node.get("subtitle", "")), 13, UiStyleClass.TEXT_DIM)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle.custom_minimum_size = Vector2(0, 20)
	body.add_child(subtitle)
	# 进度徽标：已通关 / 未解锁（数据来自 CampaignProgress，唯一写入入口）
	var level_id: String = str(node.get("id", ""))
	var cleared: bool = _progress != null and _progress.is_cleared(level_id)
	# 解锁判据**只有一份**：战役图（campaign.json 的 requires + 已通关集合）。
	# 以前这里还 OR 了存档里的 unlocked 数组 —— 两份判据取并集，任一处宽松就放行，
	# 写错了也看不出来（用户 2026-12-13 指出）。存档里的 unlocked 现在只作为展示/兼容数据。
	var unlocked: bool = _graph.is_unlocked(node, _progress.cleared if _progress != null else [])
	# 徽标行**永远存在且等高**：没有徽标时也占一份高度，
	# 否则「通关后多出一个徽标」会把这张卡撑高，两张卡高度就不统一了。
	var badge_row: HBoxContainer = HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 8)
	badge_row.custom_minimum_size = Vector2(0, 30)
	if high:
		badge_row.add_child(UiStyleClass.pill("高难度", Color(0.25, 0.10, 0.10), HARD_ACCENT))
	if cleared:
		badge_row.add_child(UiStyleClass.pill("已通关", Color(0.08, 0.2, 0.12), Color("6fe0b0")))
	elif not unlocked:
		badge_row.add_child(UiStyleClass.pill("未解锁", Color(0.18, 0.12, 0.12), Color("d97a7a")))
	body.add_child(badge_row)
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(fill)
	body.add_child(UiStyleClass.label("后续 %d 个节点" % (node.get("next", []) as Array).size(), 11, UiStyleClass.TEXT_DIM))
	var enter: Button = Button.new()
	enter.text = "再次挑战" if cleared else "进入关卡"
	enter.disabled = not unlocked
	if enter.disabled:
		enter.text = "未解锁"
	enter.custom_minimum_size = Vector2(140, 44)
	var button_accent: Color = HARD_ACCENT if high else ACCENT
	enter.add_theme_stylebox_override("normal", UiStyleClass.panel_style(button_accent, button_accent, 10, 14))
	enter.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("e15a52") if high else Color("4a90ff"), Color("ff9a92") if high else Color("7fb4ff"), 10, 14))
	enter.add_theme_color_override("font_color", Color.WHITE)
	enter.pressed.connect(func() -> void: enter_level(node))
	body.add_child(enter)
	# 读模型：关卡 id → 进入按钮（测试断言「玩家看到的按钮是不是锁着」，不靠猜层级）
	card_buttons[str(node.get("id", ""))] = enter
	return card


## 选中节点 → 记住选择 → 进选人界面。返回 false 表示关卡文件不存在（会给控制台报错）。
func enter_level(node: Dictionary) -> bool:
	var path: String = str(node.get("level_path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("LevelSelect: 关卡文件不存在：%s" % path)
		return false
	LevelPickClass.set_pick(str(node.get("id", "")), path)
	get_tree().change_scene_to_file(PARTY_SCENE)
	return true

