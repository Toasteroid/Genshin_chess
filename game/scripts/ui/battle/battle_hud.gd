class_name BattleHud
extends RefCounted

signal cover_toggle_pressed
signal inspect_toggle_pressed
signal ai_log_toggle_pressed
## 左侧角色技能面板开/关变化（查看模式据此填入被查看单位的只读技能）
signal character_skill_toggled(open: bool)
## 表现层：把 BattleHUD 的四个边栏建起来、并按当前局面刷新。
##
## 为什么单独一个模块（TECH-01）：这些代码**与具体地图/关卡无关**，任何一张新地图都原样复用；
## 混在场景脚本里会让「关卡特有内容」和「通用 HUD」互相埋没。
##
## 约定：**表现层的可变参数（节奏、颜色）与可变状态（move_range / undo_record）都留在宿主节点上**，
## 本模块每次用时从 `host` 现读，不缓存副本 —— 于是测试改了 `scene.pacing_enabled` 立刻生效。
##
## 不做什么：不认识战斗规则、不改任何逻辑状态、不 await。

const BossHealthBarsClass = preload("res://scripts/ui/battle/boss_health_bars.gd")
const RiotClockBarClass = preload("res://scripts/ui/battle/riot_clock_bar.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
const UnitInspectFrameClass = preload("res://scripts/ui/battle/unit_inspect_frame.gd")
const VitalsBarsClass = preload("res://scripts/ui/battle/vitals_bars.gd")
const AVATAR_SIDE: float = 172.0
const VITALS_WIDTH: float = 360.0

## 宿主（战斗场景节点）。只用来 get_node_or_null 与 add_child 前的查找。
var host: Node = null
var session: BattleSession = null
var scenario: BattleScenario = null
var selection: SelectionState = null
var grid: GridState = null
var balance: CombatBalance = null
## 棋盘高亮层（时间轴里画探身箭头要用，由场景注入）
var board_view: BattleBoardView = null
var hud_label: Label = null
var fx_layer: Node2D = null

var top_bar: Control = null
var hero_portrait: HeroPortrait = null
var vitals_bars: VitalsBars = null
var info_panel: BattleInfoPanel = null
var turn_order_bar: TurnOrderBar = null
var turn_banner: BattleTurnBanner = null
## BOSS 级敌人血条：固定在屏幕上方（不画在棋盘头顶）
var boss_bars = null
## 第六章作乱：顶部时钟计量槽（与 BOSS 血条同一位置；非作乱关隐藏）
var riot_clock = null
var skill_bar: SkillBar = null
var skill_panel: Control = null
## 左下角角色技能面板（角色技能不再放底部技能栏）
var character_skill_panel: CharacterSkillPanel = null
var character_skill_host: Control = null
var character_skill_toggle: Button = null
var _character_skill_open: bool = false
var wave_bar: BattleWaveBar = null
var undo_button: BattleUndoButton = null
var cover_button: Button = null
## 查看单位：右下「掩体边界」正上方的开关按钮 + 屏幕边缘细线框
var inspect_button: Button = null
var inspect_frame: Control = null
## P4.2：AI 决策日志调试面板开关按钮（右下，查看单位按钮上方）
var ai_log_button: Button = null
## 查看模式激活时抑制常规角色技能面板刷新（避免把被查看单位技能覆盖成当前行动角色）
var inspect_mode_active: bool = false
## 顶部 RimWorld 式提醒：非法开火时显示原因，几秒后自动淡出。
var toast_panel: PanelContainer = null
var toast_label: Label = null
var toast_tween: Tween = null
var fx: BattleFx = null
## 飘字层（一过性文字的唯一所有者：伤害/治疗/破甲/破盾/倒地/阵亡/MISS/OVERWATCH）
var float_text: FloatTextLayer = null
## 右侧信息栏的显示开关（大地图正式副本 5.2：默认隐藏，右侧贴边 INFO 三角按钮切换）
var info_toggle: Button = null
## 行动轴上方的英文回合标记（大地图正式副本：第几大回合用 ROUND X 放在这里）
var round_label: Label = null
var info_panel_host: Control = null


func setup(p_host: Node, p_session: BattleSession, p_scenario: BattleScenario,
		p_selection: SelectionState, p_grid: GridState, p_balance: CombatBalance,
		p_hud_label: Label, p_fx_layer: Node2D) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	selection = p_selection
	grid = p_grid
	balance = p_balance
	hud_label = p_hud_label
	fx_layer = p_fx_layer
	# build_all 在 setup 之前调用（首次 scenario=null），第二次注入真实 scenario 后重绑 BOSS 顶栏。
	if boss_bars != null:
		boss_bars.setup(p_scenario)
	if riot_clock != null:
		riot_clock.setup(p_session)


## 建全部 HUD 部件。两个回调由场景提供（技能按钮 / 悔棋按钮的点击）。
func build_all(on_skill_pressed: Callable, on_undo_pressed: Callable) -> void:
	_build_top_bar()
	_build_boss_bars()
	_build_wave_bar()
	_build_info_panel()
	_build_fx()
	_build_turn_order_bar()
	_build_turn_banner()
	_build_skill_bar(on_skill_pressed, on_undo_pressed)
	_build_character_skill_panel(on_skill_pressed)
	_build_inspect_frame()
	_build_toast()


# ---------------------------------------------------------------- 构建

func _build_toast() -> void:
	var hud_root: Node = host.get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	toast_panel = PanelContainer.new()
	toast_panel.name = "BattleToast"
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 0.0
	toast_panel.offset_left = -270.0
	toast_panel.offset_right = 270.0
	toast_panel.offset_top = 72.0
	toast_panel.offset_bottom = 72.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = Label.new()
	toast_label.name = "Text"
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	BattleStyleClass.apply_hud_toast(toast_panel, toast_label)
	toast_panel.add_child(toast_label)
	toast_panel.visible = false
	hud_root.add_child(toast_panel)

## 上方角色栏：头像框（按定位）+ 大头照 + HP/WILL 双条。
## 布局参照《玩家操控UI.md》1.1：头像在左，双条紧贴右侧，左端压到头像下面（遮挡处理）。
func _build_top_bar() -> void:
	top_bar = host.get_node_or_null(^"BattleHUD/TopBar") as Control
	if top_bar == null:
		return
	# 大地图正式副本 5.1：上方任务栏透明，只在头像/双条所在处显示内容
	_clear_panel_background(top_bar)
	# **点击穿透**：顶栏是纯展示（头像/双条/提示），却盖住棋盘上边缘。
	# 相机被夹在棋盘内、滚不出顶栏覆盖区，于是玩家点不到最上面几行格子
	# （真机 2026-12-05 实测：AI 打不到站在该区域的目标）。
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var avatar_side: float = AVATAR_SIDE
	# 用户口径：当前主控头像在左上角（之前缺的是头像图，不是位置）
	hero_portrait = HeroPortrait.new()
	hero_portrait.name = "HeroPortrait"
	hero_portrait.custom_minimum_size = Vector2(avatar_side, avatar_side)
	hero_portrait.position = Vector2(12.0, 12.0)
	hero_portrait.size = Vector2(avatar_side, avatar_side)
	hero_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE

	vitals_bars = VitalsBars.new()
	vitals_bars.name = "VitalsBars"
	vitals_bars.position = Vector2(12.0 + avatar_side - 14.0, 34.0)
	vitals_bars.size = Vector2(VITALS_WIDTH, 74.0)
	vitals_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 2026-12-27 动态大面板：三量表底板玻璃宿主（位于底板矩形，先于 VitalsBars 绘制 => 玻璃垫在花边/血条下方）
	var vitals_plate_rect: Rect2 = VitalsBarsClass.plate_rect_for(vitals_bars.size)
	var vitals_glass_host: Control = Control.new()
	vitals_glass_host.name = "VitalsGlassHost"
	vitals_glass_host.position = vitals_bars.position + vitals_plate_rect.position
	vitals_glass_host.size = vitals_plate_rect.size
	vitals_glass_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vitals_gt: Array = BattleStyleClass.dynamic_glass_textures("panel.vitals_plate")
	BattleGlassClass.attach(vitals_glass_host, vitals_gt[0] as Texture2D, vitals_gt[1] as Texture2D, "hud", BattleStyleClass.dynamic_glass_overrides("panel.vitals_plate", "hud"))
	top_bar.add_child(vitals_glass_host)
	# **渲染顺序**：玻璃宿主/双条先加、头像后加 —— 后加的兄弟在上层，
	# 于是双条左端真的被头像框挡住（不是画在框上面）。
	top_bar.add_child(vitals_bars)
	top_bar.add_child(hero_portrait)

	# 顶部那一行提示文字挪到头像右侧，避免和头像重叠
	var hint: Control = host.get_node_or_null(^"BattleHUD/TopBar/Hint") as Control
	if hint != null:
		# 用户口径：删掉顶部与玩法无关的小白字
		hint.visible = false


## BOSS 血条层：屏幕上方居中固定（锚在 CanvasLayer 上，不随相机移动）。
func _build_boss_bars() -> void:
	var hud_root: Node = host.get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	boss_bars = BossHealthBarsClass.new()
	boss_bars.name = "BossHealthBars"
	boss_bars.anchor_left = 0.5
	boss_bars.anchor_right = 0.5
	boss_bars.anchor_top = 0.0
	boss_bars.anchor_bottom = 0.0
	boss_bars.offset_left = -BossHealthBarsClass.BOSS_BAR_WIDTH * 0.5
	boss_bars.offset_right = BossHealthBarsClass.BOSS_BAR_WIDTH * 0.5
	boss_bars.offset_top = 10.0
	boss_bars.offset_bottom = 10.0 + BossHealthBarsClass.ROW_HEIGHT
	boss_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(boss_bars)
	boss_bars.setup(scenario)
	# 第六章作乱：同一位置放时钟计量槽（仅作乱关可见；session 就绪后由 setup 重绑）
	riot_clock = RiotClockBarClass.new()
	riot_clock.name = "RiotClockBar"
	riot_clock.anchor_left = 0.5
	riot_clock.anchor_right = 0.5
	riot_clock.anchor_top = 0.0
	riot_clock.anchor_bottom = 0.0
	riot_clock.offset_left = -RiotClockBarClass.BAR_WIDTH * 0.5
	riot_clock.offset_right = RiotClockBarClass.BAR_WIDTH * 0.5
	riot_clock.offset_top = 10.0
	riot_clock.offset_bottom = 10.0 + 240.0
	riot_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	riot_clock.visible = false
	hud_root.add_child(riot_clock)
	riot_clock.setup(null)


## 回合/阶段横幅：全屏一层 Control（不吃鼠标），居中偏上画一条带子。
## 波次条：右上角、TopBar 之下（不挡技能栏/信息栏/行动轴）。
## 对话显示时隐藏技能栏；没有对话再显示。
func set_skill_bar_visible(visible: bool) -> void:
	if skill_panel != null:
		skill_panel.visible = visible
	if character_skill_toggle != null:
		character_skill_toggle.visible = visible
	if character_skill_host != null:
		character_skill_host.visible = visible and _character_skill_open
	if cover_button != null:
		cover_button.visible = visible


func _build_wave_bar() -> void:
	# BattleHUD 是 CanvasLayer（不是 Control）：Control 子节点在它下面仍按视口锚点定位
	var hud_root: Node = host.get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	wave_bar = BattleWaveBar.new()
	wave_bar.name = "WaveBar"
	wave_bar.anchor_left = 1.0
	wave_bar.anchor_right = 1.0
	# 右边缘与剧情目标条统一为 -24，目标条放在其下方（y196 起）
	wave_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 2026-12-27 目标轮 6：波次条放大到 378×90（1.5×）；保持右下角与任务面板的 10px 间距（底边仍 186），向上/向左扩展
	wave_bar.offset_left = -24.0 - BattleWaveBar.BAR_SIZE.x
	wave_bar.offset_top = 186.0 - BattleWaveBar.BAR_SIZE.y
	wave_bar.offset_right = -24.0
	wave_bar.offset_bottom = 186.0
	wave_bar.visible = false
	hud_root.add_child(wave_bar)


## 波次信息（由场景推入）：第 N / M 波、本波剩余、全场剩余。返回是否变化。
func set_wave_info(current: int, total: int, in_wave: int, total_alive: int) -> bool:
	if wave_bar == null:
		return false
	return wave_bar.set_info(current, total, in_wave, total_alive)


func _build_turn_banner() -> void:
	# BattleHUD 是 CanvasLayer（不是 Control），所以按 Node 取
	var hud: Node = host.get_node_or_null(^"BattleHUD")
	if hud == null:
		return
	turn_banner = BattleTurnBanner.new()
	turn_banner.name = "TurnBanner"
	turn_banner.anchor_left = 0.0
	turn_banner.anchor_top = 0.0
	turn_banner.anchor_right = 1.0
	turn_banner.anchor_bottom = 1.0
	turn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_banner.modulate.a = 0.0
	hud.add_child(turn_banner)


## 左方行动轴：铺满 TurnOrderBar 面板内部（占位 Hint 隐藏）。
func _build_turn_order_bar() -> void:
	var panel: Control = host.get_node_or_null(^"BattleHUD/TurnOrderBar") as Control
	if panel == null:
		return
	# 左侧行动轴也是纯展示：不穿透的话会吃掉棋盘左边缘的点击
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var placeholder: Control = host.get_node_or_null(^"BattleHUD/TurnOrderBar/Hint") as Control
	if placeholder != null:
		placeholder.visible = false
	# 大地图正式副本 5.1：左侧行动轴透明，最大化地图视野
	_clear_panel_background(panel)
	turn_order_bar = TurnOrderBar.new()
	turn_order_bar.name = "TurnOrderContent"
	turn_order_bar.anchor_left = 0.0
	turn_order_bar.anchor_top = 0.0
	turn_order_bar.anchor_right = 1.0
	turn_order_bar.anchor_bottom = 1.0
	# ROUND X：行动轴上方，英文标记（用户 2026-11-25 要求）
	round_label = Label.new()
	round_label.name = "RoundLabel"
	round_label.text = "ROUND %d" % (session.round_number() if session != null else 0)
	BattleStyleClass.apply_hud_round_label(round_label)
	round_label.position = Vector2(12.0, 6.0)
	round_label.size = Vector2(180.0, 20.0)
	round_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(round_label)
	turn_order_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_order_bar.offset_top = 26.0
	panel.add_child(turn_order_bar)
	turn_order_bar.configure(session, scenario)


## 战斗反馈层：挂在 FxLayer 下（准星 + 弹道；不改任何战斗状态）。
## 飘字层是它的兄弟节点：一过性文字的**唯一所有者**，见 float_text_layer.gd。
func _build_fx() -> void:
	if fx_layer == null:
		return
	fx = BattleFx.new()
	fx.name = "BattleFx"
	fx_layer.add_child(fx)
	float_text = FloatTextLayer.new()
	float_text.name = "FloatTextLayer"
	fx_layer.add_child(float_text)


## 右方信息面板：占据 InfoPanel 面板内部（占位 Hint 隐藏）。
func _build_info_panel() -> void:
	var panel: Control = host.get_node_or_null(^"BattleHUD/InfoPanel") as Control
	if panel == null:
		return
	var placeholder: Control = host.get_node_or_null(^"BattleHUD/InfoPanel/Hint") as Control
	if placeholder != null:
		placeholder.visible = false
	info_panel = BattleInfoPanel.new()
	info_panel.name = "InfoContent"
	info_panel.anchor_left = 0.0
	info_panel.anchor_top = 0.0
	info_panel.anchor_right = 1.0
	info_panel.anchor_bottom = 1.0
	# 透明宿主：自己不吃点击（只由内容区 / 卡片接），否则整条右侧竖带都点不进去
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if selection != null:
		info_panel.set_battle_info(["模式：%s" % selection.mode_name()])
	panel.add_child(info_panel)
	# 宿主 Panel 只是一块透明底：不吃点击（用户 2026-12-06：菜单没展开的地方不该挡棋盘）
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel_host = panel
	# 大地图正式副本 5.2：默认隐藏，右侧贴边一个 INFO 三角按钮切换
	panel.visible = false
	_clear_panel_background(panel)
	_build_info_toggle()


## 左下角角色技能面板：按钮像 INFO 一样贴在左侧，点击后向右展开。
## 该屏幕坐标是否落在「可滚动 HUD 面板」上：信息栏（右侧 INFO）与左下技能面板。
## 滚轮落在这些面板里时归面板自己滚动，不能再同时缩放地图（用户 2026-12-06 报障）。
func is_point_over_scroll_panel(screen_pos: Vector2) -> bool:
	# 信息栏：只认**内容的实际矩形**（用户 2026-12-06：整条竖带一刀切会把下面的格子锁死）
	if info_panel != null and info_panel_host != null \
			and info_panel_host.is_inside_tree() and info_panel_host.is_visible_in_tree():
		var content: Rect2 = info_panel.content_global_rect() \
			if info_panel.has_method("content_global_rect") else info_panel.get_global_rect()
		if content.has_point(screen_pos):
			return true
	# 左下技能面板：宿主只有展开时才可见（所以直接用它的矩形）
	if character_skill_panel != null and character_skill_host != null \
			and character_skill_host.is_inside_tree() and character_skill_host.is_visible_in_tree():
		if character_skill_panel.get_global_rect().has_point(screen_pos):
			return true
	return false


func _build_character_skill_panel(on_skill_pressed: Callable) -> void:
	var hud: Node = host.get_node_or_null(^"BattleHUD")
	if hud == null:
		return
	character_skill_host = Control.new()
	character_skill_host.name = "CharacterSkillPanelHost"
	character_skill_host.anchor_left = 0.0
	character_skill_host.anchor_top = 1.0
	character_skill_host.anchor_right = 0.0
	character_skill_host.anchor_bottom = 1.0
	# 2026-12-27 第 6 批：装饰面板九宫格边饰带 70px → 宿主放大到 500×520（内区 360 宽 = ROW_MIN_WIDTH）
	character_skill_host.offset_left = 84.0
	character_skill_host.offset_right = 584.0
	character_skill_host.offset_top = -690.0
	character_skill_host.offset_bottom = -170.0
	character_skill_host.visible = false
	hud.add_child(character_skill_host)
	character_skill_panel = CharacterSkillPanel.new()
	character_skill_panel.name = "CharacterSkillPanel"
	character_skill_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	character_skill_host.add_child(character_skill_panel)
	if on_skill_pressed.is_valid():
		character_skill_panel.skill_pressed.connect(on_skill_pressed)
	character_skill_toggle = Button.new()
	character_skill_toggle.name = "CharacterSkillToggle"
	character_skill_toggle.text = "技能 ▶"
	character_skill_toggle.tooltip_text = "角色技能与描述"
	character_skill_toggle.anchor_left = 0.0
	character_skill_toggle.anchor_right = 0.0
	character_skill_toggle.anchor_top = 1.0
	character_skill_toggle.anchor_bottom = 1.0
	character_skill_toggle.offset_left = 8.0
	character_skill_toggle.offset_right = 76.0
	character_skill_toggle.offset_top = -266.0
	character_skill_toggle.offset_bottom = -190.0
	BattleStyleClass.apply_hud_toggle(character_skill_toggle, BattleStyleClass.HUD_BUTTON_SKILL)
	character_skill_toggle.pressed.connect(_on_character_skill_toggle_pressed)
	hud.add_child(character_skill_toggle)


func _on_character_skill_toggle_pressed() -> void:
	_character_skill_open = not _character_skill_open
	if character_skill_host != null:
		character_skill_host.visible = _character_skill_open
	if character_skill_toggle != null:
		character_skill_toggle.text = "技能 ◀" if _character_skill_open else "技能 ▶"
	character_skill_toggled.emit(_character_skill_open)


func is_character_skill_open() -> bool:
	return _character_skill_open


func set_character_skill_open(open: bool) -> void:
	_character_skill_open = open
	if character_skill_host != null:
		character_skill_host.visible = open
	if character_skill_toggle != null:
		character_skill_toggle.text = "技能 ◀" if open else "技能 ▶"


func is_info_panel_visible() -> bool:
	return info_panel_host != null and info_panel_host.visible


func set_info_panel_visible(visible_now: bool) -> void:
	if info_panel_host == null:
		return
	info_panel_host.visible = visible_now
	if info_toggle != null:
		info_toggle.text = "INFO ▶" if visible_now else "INFO ◀"


## 查看单位：右侧 INFO 自动弹出并显示被查看单位的只读状态。
func show_inspect_unit(unit: UnitState) -> void:
	if info_panel == null or scenario == null or unit == null:
		return
	info_panel.configure(scenario)
	info_panel.set_inspect(unit)
	set_info_panel_visible(true)


## 查看单位：左下技能面板只读展示被查看单位的技能（角色技能 + 被动，与常规面板同源）。
func show_inspect_skills(unit: UnitState) -> void:
	if character_skill_panel == null or scenario == null or unit == null:
		return
	var character_entries: Array[SkillCatalog.Entry] = SkillCatalog.character_entries(
		scenario.character_skills_of(unit.unit_id))
	character_entries.append_array(SkillCatalog.passive_entries(
		scenario.character_skills_of(unit.unit_id)))
	character_skill_panel.show_inspect(unit, character_entries, scenario.name_of(unit.unit_id))


func show_inspect_skill_placeholder() -> void:
	if character_skill_panel != null:
		character_skill_panel.show_inspect_placeholder()


## 退出查看模式：清 INFO 覆盖并恢复进入前的可见性/技能面板开关与当前角色内容。
func leave_inspect_mode(info_was_visible: bool, skill_was_open: bool) -> void:
	inspect_mode_active = false
	if info_panel != null:
		info_panel.set_inspect(null)
	refresh_info_panel()
	set_info_panel_visible(info_was_visible)
	var current: UnitState = session.current_unit() if session != null else null
	if host != null and host.has_method("_refresh_skill_bar"):
		host.call("_refresh_skill_bar", current)
	set_character_skill_open(skill_was_open)


## 技能栏 + 悔棋按钮：挂在 BattleHUD/SkillBar 这个 Panel 下（节点由 .tscn 提供）。
func _build_skill_bar(on_skill_pressed: Callable, on_undo_pressed: Callable) -> void:
	skill_panel = host.get_node_or_null(^"BattleHUD/SkillBar") as Control
	if skill_panel == null:
		return
	# 技能栏左上角说明文字不再显示（用户 2026-11-30）
	var skill_hint: Control = skill_panel.get_node_or_null(^"Hint") as Control
	if skill_hint != null:
		skill_hint.visible = false
	# 大地图正式副本 5.3：技能栏整体透明，只有长条技能区域要半透明黑底
	_clear_panel_background(skill_panel)
	var strip: Panel = Panel.new()
	strip.name = "SkillStripBackground"
	strip.add_theme_stylebox_override("panel", BattleStyleClass.hud_skill_strip_style())
	# 2026-12-27：固定 1024×160 不随分辨率拉伸（花边异形件不拉伸）；底部居中、四周透明留边 8px。
	strip.anchor_left = 0.5
	strip.anchor_top = 1.0
	strip.anchor_right = 0.5
	strip.anchor_bottom = 1.0
	strip.offset_left = -512.0
	strip.offset_top = -164.0
	strip.offset_right = 512.0
	strip.offset_bottom = -4.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_panel.add_child(strip)
	# 2026-12-27：长方形花边包线整图（内部透明）+ BattleGlass 真背景模糊/凸起层（旧白底已备份）
	var strip_glass_tex: Array = BattleStyleClass.hud_skill_strip_glass_textures()
	var strip_glass = BattleGlassClass.attach(strip, strip_glass_tex[0] as Texture2D, strip_glass_tex[1] as Texture2D, "hud", BattleStyleClass.glass_overrides("hud"))
	if strip_glass == null:
		push_warning("BattleHud: 技能条玻璃层创建失败（保留花边底板，无背景模糊）")
	skill_bar = SkillBar.new()
	skill_bar.name = "SkillButtons"
	skill_panel.add_child(skill_bar)
	# 技能图标行固定在花边内容安全区（946×50 居中；可装当前 11 槽+悔棋 50×50，并预留约 5 个额外技能图标位）。
	skill_bar.anchor_left = 0.5
	skill_bar.anchor_top = 1.0
	skill_bar.anchor_right = 0.5
	skill_bar.anchor_bottom = 1.0
	skill_bar.offset_left = -473.0
	skill_bar.offset_top = -109.0
	skill_bar.offset_right = 473.0
	skill_bar.offset_bottom = -59.0
	if on_skill_pressed.is_valid():
		skill_bar.skill_pressed.connect(on_skill_pressed)
	undo_button = BattleUndoButton.new()
	undo_button.name = "UndoButton"
	if on_undo_pressed.is_valid():
		undo_button.undo_pressed.connect(on_undo_pressed)
	skill_bar.add_child(undo_button)
	cover_button = Button.new()
	cover_button.name = "CoverToggle"
	cover_button.text = "掩体边界"
	cover_button.toggle_mode = true
	cover_button.focus_mode = Control.FOCUS_NONE
	cover_button.tooltip_text = "开/关掩体边界：橙色虚线=半掩体，橙色实线=全掩体"
	# 2026-12-27：掩体边界按钮移出技能条，独立放置在屏幕右下角。
	cover_button.anchor_left = 1.0
	cover_button.anchor_top = 1.0
	cover_button.anchor_right = 1.0
	cover_button.anchor_bottom = 1.0
	cover_button.offset_left = -172.0
	cover_button.offset_top = -52.0
	cover_button.offset_right = -16.0
	cover_button.offset_bottom = -16.0
	BattleStyleClass.apply_hud_cover_button(cover_button)
	cover_button.pressed.connect(_on_cover_toggle_pressed)
	skill_panel.add_child(cover_button)
	# 2026-12-27：查看单位按钮放在「掩体边界」正上方（同款右锚点/同宽/同高，间距 4px）
	inspect_button = Button.new()
	inspect_button.name = "InspectToggle"
	inspect_button.text = "查看单位"
	inspect_button.toggle_mode = true
	inspect_button.focus_mode = Control.FOCUS_NONE
	inspect_button.tooltip_text = "查看单位：进入只读查看模式（点击任意单位查看状态与技能；再点一次或按 Esc 退出）"
	inspect_button.anchor_left = 1.0
	inspect_button.anchor_top = 1.0
	inspect_button.anchor_right = 1.0
	inspect_button.anchor_bottom = 1.0
	inspect_button.offset_left = -172.0
	inspect_button.offset_top = -92.0
	inspect_button.offset_right = -16.0
	inspect_button.offset_bottom = -56.0
	BattleStyleClass.apply_hud_cover_button(inspect_button)
	inspect_button.pressed.connect(_on_inspect_toggle_pressed)
	skill_panel.add_child(inspect_button)
	# P4.2：AI 决策日志调试面板开关（与查看单位按钮同款、同宽同高、位于其正上方 4px）
	ai_log_button = Button.new()
	ai_log_button.name = "AILogToggle"
	ai_log_button.text = "AI 日志"
	ai_log_button.toggle_mode = true
	ai_log_button.focus_mode = Control.FOCUS_NONE
	ai_log_button.tooltip_text = "打开或关闭 AI 决策日志（只读）"
	ai_log_button.anchor_left = 1.0
	ai_log_button.anchor_top = 1.0
	ai_log_button.anchor_right = 1.0
	ai_log_button.anchor_bottom = 1.0
	ai_log_button.offset_left = -172.0
	ai_log_button.offset_top = -132.0
	ai_log_button.offset_right = -16.0
	ai_log_button.offset_bottom = -96.0
	BattleStyleClass.apply_hud_cover_button(ai_log_button)
	ai_log_button.pressed.connect(_on_ai_log_toggle_pressed)
	skill_panel.add_child(ai_log_button)


func _on_cover_toggle_pressed() -> void:
	cover_toggle_pressed.emit()


func _on_inspect_toggle_pressed() -> void:
	inspect_toggle_pressed.emit()

func _on_ai_log_toggle_pressed() -> void:
	ai_log_toggle_pressed.emit()

func set_ai_log_open(open: bool) -> void:
	if ai_log_button != null:
		ai_log_button.button_pressed = open


func set_inspect_checked(value: bool) -> void:
	if inspect_button != null:
		inspect_button.button_pressed = value
		inspect_button.text = "查看单位：开" if value else "查看单位"


func is_inspect_mode_active() -> bool:
	return inspect_mode_active


## 查看单位模式绑定 HUD 表现：按钮状态 + 屏幕边缘细线框（不碰逻辑状态）。
func set_inspect_active(active: bool) -> void:
	inspect_mode_active = active
	set_inspect_checked(active)
	if inspect_frame != null:
		if inspect_frame.has_method("set_active"):
			inspect_frame.call("set_active", active)
		else:
			inspect_frame.visible = active


func _build_inspect_frame() -> void:
	var hud_root: Node = host.get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	inspect_frame = UnitInspectFrameClass.new()
	inspect_frame.name = "InspectFrame"
	inspect_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(inspect_frame)
	inspect_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inspect_frame.visible = false


func set_cover_checked(value: bool) -> void:
	if cover_button != null:
		cover_button.button_pressed = value
		cover_button.text = "掩体边界：开" if value else "掩体边界"


## 顶部提醒：默认 3 秒后淡出。重复调用会替换文字并重置计时。
func show_toast(text: String, seconds: float = 3.0) -> void:
	if toast_panel == null or toast_label == null or text.is_empty():
		return
	toast_label.text = text
	toast_panel.visible = true
	toast_panel.modulate.a = 1.0
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = toast_panel.create_tween()
	toast_tween.tween_interval(maxf(seconds, 0.1))
	toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.3)
	toast_tween.tween_callback(func() -> void: toast_panel.visible = false)


# ---------------------------------------------------------------- 刷新

## 按当前行动单位刷新角色栏（没有单位时清空）。
func refresh_top_bar(actor: UnitState, slot: String = "main") -> void:
	if hero_portrait == null or vitals_bars == null:
		return
	if actor == null or scenario == null:
		hero_portrait.configure("", "")
		vitals_bars.configure(null)
		vitals_bars.configure_ammo(0, 0)
		return
	hero_portrait.configure(scenario.role_of(actor.unit_id), scenario.avatar_of(actor.unit_id))
	vitals_bars.configure(actor)
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if slot == "secondary" else scenario.main_weapon_of(actor.unit_id)
	if weapon != null and weapon.definition != null:
		vitals_bars.configure_ammo(weapon.ammo, weapon.definition.ammo_cap, weapon.has_infinite_ammo())
	else:
		vitals_bars.configure_ammo(0, 0)


## 按「当前单位 + 选中目标 + 预判」刷新信息面板。
## 供意图层查「这个技能是否在当前单位的技能集里」：底部通用栏 + 左下角色技能面板。
func entry_of_skill(id: StringName) -> SkillCatalog.Entry:
	if skill_bar != null:
		var entry: SkillCatalog.Entry = skill_bar.entry_of(id)
		if entry != null:
			return entry
	if character_skill_panel != null:
		return character_skill_panel.entry_of(id)
	return null


func refresh_info_panel(weapon_override: WeaponState = null) -> void:
	if info_panel == null or session == null or scenario == null:
		return
	info_panel.configure(scenario)
	info_panel.set_current(session.current_unit())
	var target: UnitState = null
	if selection != null and selection.mode == SelectionState.Mode.ATTACK_TARGET \
			and selection.target_unit_id >= 0:
		target = scenario.unit_by_id(selection.target_unit_id)
	info_panel.set_target(target)
	if target != null:
		var actor: UnitState = session.current_unit()
		if actor != null:
			var weapon_for_preview: WeaponState = weapon_override
			if weapon_for_preview == null:
				weapon_for_preview = scenario.main_weapon_of(actor.unit_id)
			info_panel.set_preview(AttackPreview.compute(
				actor, target, weapon_for_preview, grid, balance))
		else:
			info_panel.set_preview(null)


## 按当前行动单位刷新技能栏的可用性（不认识规则，规则在 SkillCatalog）。
func refresh_skill_bar(actor: UnitState, door_adjacent: bool = false, door_open: bool = false) -> void:
	if skill_bar == null:
		return
	if actor == null or scenario == null:
		skill_bar.refresh(null, null, null)
		return
	# T-108：装备授予的技能从**单位身上**现读（次数是活的），数据来源是装备注册表
	var granted: Array[SkillCatalog.Entry] = []
	var registry: EquipmentRegistry = scenario.equipment_registry()
	if registry != null:
		granted = SkillCatalog.granted_entries(actor, registry)
	var main_weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var side_weapon: WeaponState = scenario.side_weapon_of(actor.unit_id)
	skill_bar.refresh(
		actor, main_weapon, side_weapon, granted,
		scenario.units, door_adjacent, door_open)
	# 角色技能从底部技能栏移到左下角角色技能面板
	var character_entries: Array[SkillCatalog.Entry] = SkillCatalog.character_entries(
		scenario.character_skills_of(actor.unit_id))
	# 被动技能也要在面板里看得见（只展示、不可点）：用户 2026-12-05 报「点开角色面板无技能」，
	# 其实帕拉萨提的三个技能都是 passive。
	character_entries.append_array(SkillCatalog.passive_entries(
		scenario.character_skills_of(actor.unit_id)))
	if character_skill_panel != null and not inspect_mode_active:
		character_skill_panel.refresh(actor, character_entries, main_weapon, side_weapon,
			scenario.units, door_adjacent, door_open)


## 「已瞄准」标记的唯一对外入口（空 id = 取消）：技能栏不认识战斗规则，只负责标记。
func set_armed_skill(id: StringName) -> void:
	if skill_bar != null:
		skill_bar.set_armed(id)


## 锁定态（第一个敌人已点过）：三角上显示 [LOCK ON]（用户 2026-12-06 口径）。
func set_armed_lock(locked: bool) -> void:
	if skill_bar != null:
		skill_bar.set_lock_state(locked)


## 行动轴刷新（顺序由 TurnManager 给，本方法只重画）。
func refresh_turn_order_bar() -> void:
	if turn_order_bar != null:
		turn_order_bar.configure(session, scenario)


## 战斗结束：屏幕上给出**常驻**的胜负横幅（用户 2026-11-22：全倒地后界面看不到结果）。
func show_result(over_text: String) -> void:
	if turn_banner != null:
		turn_banner.show_result(over_text)


## 悔棋按钮的可用性（可用性判定归调用方，这里只负责显示）。
func refresh_undo_button(available: bool, reason: String) -> void:
	if undo_button != null:
		undo_button.set_availability(available, reason)


## HUD 顶部那行文字：正文 + 「第 N 大回合｜当前选择模式」。
## 顶部只留一行提示；回合数移到行动轴上方（ROUND X），模式等信息进右侧信息栏。
func set_hud(text: String) -> void:
	if round_label != null:
		round_label.text = "ROUND %d" % (session.round_number() if session != null else 0)
	if info_panel != null and selection != null:
		info_panel.set_battle_info(["模式：%s" % selection.mode_name()])
	if hud_label == null:
		return
	hud_label.text = text


# ---------------------------------------------------------------- 大地图正式副本 UI 要求

## 5.1：面板不带底色（只用 StyleBoxEmpty），让地图透出来。
func _clear_panel_background(panel: Control) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())


## 5.2：右侧贴边 INFO 三角按钮，点击显示/隐藏信息面板。
func _build_info_toggle() -> void:
	var hud: Node = host.get_node_or_null(^"BattleHUD")
	if hud == null:
		return
	info_toggle = Button.new()
	info_toggle.name = "InfoToggle"
	info_toggle.text = "INFO ◀"
	info_toggle.tooltip_text = "信息面板"
	info_toggle.anchor_left = 1.0
	info_toggle.anchor_right = 1.0
	info_toggle.anchor_top = 0.5
	info_toggle.anchor_bottom = 0.5
	info_toggle.offset_left = -76.0
	info_toggle.offset_right = -8.0
	info_toggle.offset_top = -36.0
	info_toggle.offset_bottom = 36.0
	BattleStyleClass.apply_hud_toggle(info_toggle, BattleStyleClass.HUD_BUTTON_INFO)
	info_toggle.pressed.connect(_on_info_toggle_pressed)
	hud.add_child(info_toggle)


func _on_info_toggle_pressed() -> void:
	if info_panel_host == null:
		return
	info_panel_host.visible = not info_panel_host.visible
	info_toggle.text = "INFO ▶" if info_panel_host.visible else "INFO ◀"
