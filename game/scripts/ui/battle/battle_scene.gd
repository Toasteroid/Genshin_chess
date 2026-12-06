class_name BattleScene
extends Node2D

const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const PauseMenuClass = preload("res://scripts/ui/battle/pause_menu.gd")
const SaveSlotPickerClass = preload("res://scripts/ui/battle/save_slot_picker.gd")
const StoryBeaconClass = preload("res://scripts/ui/battle/story_beacon.gd")
const StoryEscortClass = preload("res://scripts/ui/battle/story_escort_controller.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
## 表现层：战斗场景骨架 + 玩家操作（UI-02/03/04/04b）。
##
## 依据：TASKS_BATTLE §1 + A-26（三栏归 BattleHUD）+ A-28（这是正式测试场景）。
##
## 本脚本只做**装配与转发**：
##   Terrain --TileMapBoardBuilder--> GridState（棋盘唯一所有者，R-43）
##   JSON  --BattleScenario--> UnitState / WeaponState
##   点击 --BoardInteraction--> 格子 --ClickRouter--> SelectionState / MoveRange
##   MoveCommit --> PlayerActionSource --> BattleSession
##
## 不做什么：不算公式、不改逻辑状态、不 await 逻辑层（A-05）。

## 预留信号：**进入战斗流程**（第一个我方回合开始）。第 1 波（trigger=flow_start）靠它触发，
## 之后的剧情演出/WAVE3 剧本也可以挂在这里，不必知道波次实现细节。
signal battle_flow_started

@export var terrain_path: NodePath = ^"Terrain"
## 物件层（墙 / 沙袋 / 家具 / 植物）。地表层只提供地基，掩体与障碍一律在这些层（A-31）。
## 三层各用一份 TileSet（墙 128 源 / 家具 112 源 / 植物 55 源），避免单一调色板过长。
@export var props_wall_path: NodePath = ^"PropsWall"
@export var props_furniture_path: NodePath = ^"PropsFurniture"
@export var props_plant_path: NodePath = ^"PropsPlant"
@export var board_view_path: NodePath = ^"BoardView"
@export var unit_view_layer_path: NodePath = ^"UnitViewLayer"
@export var fx_layer_path: NodePath = ^"FxLayer"
@export var bubble_layer_path: NodePath = ^"BubbleLayer"
@export var hud_path: NodePath = ^"BattleHUD/TopBar/Hint"
## 关卡 id。**生产入口用它**：剧情/选关只需要给一个 id。
## 单文件关卡：`level_id` 直接就是 `data/maps/<id>.json`（地图 + 单位 + 波次 + 剧本同一份文件）。
## 留空则退回 `scenario_path`（测试与调试用）。
@export var level_id: String = ""
## 大地图入口（P3）：非空则用地图 JSON 建棋盘，隐藏内置 TileMapLayer；
## 为空则保持旧路径（16×10 手绘图），旧关卡行为不变（C-2）。
@export var map_path: String = ""
## 仅测试/调试显式传；生产入口必须提供 level_id 或 map_path。
## 不要在正式场景里写死测试关卡，否则每张地图都会继承这个真相入口。
@export_file("*.json") var scenario_path: String = ""
@export var player_color: Color = Color(0.35, 0.62, 0.95)
@export var enemy_color: Color = Color(0.92, 0.42, 0.35)
## 测试/演示：玩家侧也使用同一套 AI（不是另写假玩家 AI）。
@export var ai_controls_player: bool = false
## 演出输入锁（用户口径 2026-12-05）：演出期间玩家只能看着，不能操作。
## 只挡「玩家的操作入口」；AI/剧本自己推进不受影响。
var input_locked: bool = false
## 正在跑的演出（章节重试/跳过时要取消它，并把输入锁与撤退区域收回来）
var _running_cinematic: CinematicRunner = null

var terrain: TileMapLayer = null
var props_wall: TileMapLayer = null
var props_furniture: TileMapLayer = null
var props_plant: TileMapLayer = null
var board_view: BattleBoardView = null
## 大地图渲染层（MapRoot/MapView）；靶子被打掉时擦它的贴图
var map_view: MapView = null
## 靶子被打掉后的表现响应者（擦贴图/清家具标记）
var target_presenter: TargetPresenter = null
## 尸体表现层（红叉）
var corpse_view: CorpseView = null
## 技能特效层（Spine / 帧回退）
var effect_layer: SkillEffectLayer = null
## 冬之凯风：每回合最多判定一次
var _winter_wind_round: int = -1
## 剧本动作执行端口（spawn/move/remove/camera/scene_change）
var story_port: StoryActionPort = null
var unit_layer: Node2D = null
var hud_label: Label = null
var camera: Camera2D = null
## 失败重试「当前章节」：跨场景传递的快照/章节/关卡（同进程内 change_scene）
static var retry_snapshot: Dictionary = {}
static var retry_chapter: String = ""
static var retry_level: String = ""
## 本章开始时的快照（供失败重试）
var _chapter_snapshot: Dictionary = {}
## 关卡内 ESC 菜单（等同主页菜单 + 保存）与保存槽位选择
var _pause_menu = null
var _slot_picker = null
## 自动存档节拍（每 180 帧落一次盘）
var _autosave_tick: int = 0
## 胜利只清一次存档快照
var _victory_saved: bool = false
var _last_chapter: String = ""
var _retry_layer: CanvasLayer = null
var _retry_button: Button = null
var _level_meta: Dictionary = {}
## 选人界面带来的本方四件套（config -> loadout）；场景装配后覆盖关卡默认
var _pending_party: Array = []
## 选中格 → 四角覆盖层。表现层调用；不改变选中状态本身。
func _set_selection_marker(cell: Vector2i) -> void:
	if selection_marker != null:
		selection_marker.set_cell(cell)


## 我方行动完之后，镜头先停这么久再切到下一个人（用户 2026-12-06）
const CAMERA_TURN_DELAY: float = 1.0
## 上一手结束的阵营（TURN_END 记录；-1 = 未知）
var _last_turn_end_side: int = -1
## 已经淡出过的意图：不要被「意图补全」立刻又补回来（否则淡出等于白做）
var _intent_suppressed: Dictionary = {}


func note_turn_end_side(side: int) -> void:
	_last_turn_end_side = side


func last_turn_end_side() -> int:
	return _last_turn_end_side


## 下一个 TURN_START 的镜头延迟：上一手是我方 -> 1 秒，否则立即
func camera_delay_for_next_turn() -> float:
	return CAMERA_TURN_DELAY if _last_turn_end_side == UnitState.Side.PLAYER else 0.0


## 回合开始：玩家/敌人统一平滑对焦到当前行动者（可按延迟延后）。
func _focus_camera_on_turn(actor: UnitState, delay: float = 0.0) -> void:
	if camera_controller == null or grid == null or actor == null:
		return
	if delay <= 0.0 or not pacing_enabled:
		_focus_camera_now(actor)
		return
	_focus_camera_later(actor, delay)


func _focus_camera_now(actor: UnitState) -> void:
	if grid != null and grid.has_unit(actor.unit_id):
		camera_controller.focus_on_smooth(grid.get_cell_of(actor.unit_id))


## 延迟对焦：期间如果又换人了就放弃（交给新的一次对焦），避免镜头来回跳
func _focus_camera_later(actor: UnitState, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if not is_inside_tree() or session == null or camera_controller == null:
		return
	if session.turn_manager.current_id() != actor.unit_id:
		return
	_focus_camera_now(actor)


## 进入地图的第一次我方回合：镜头同时框住我方全部单位；之后恢复正常跟随
var _initial_camera_framed: bool = false
var _first_player_turn_started: bool = false

## 棋盘（只读；唯一所有者是这份 GridState 自己，A-17 / R-43）
var grid: GridState = null
var scenario: BattleScenario = null
var session: BattleSession = null
var pathfinder: BattlePathfinder = null

var balance: CombatBalance = null
var selection: SelectionState = SelectionState.new()
var move_range: MoveRange = null
var player_source: PlayerActionSource = null
var ai_source: AiActionSource = null
## 底部技能栏（UI-07/08）：按钮由 SkillCatalog 声明，点击在这里分发
## （这些部件由 BattleHud 建，场景只保留别名，见 _adopt_hud）
var skill_bar: SkillBar = null
var hero_portrait: HeroPortrait = null
## 右方信息面板（UI-10）
var info_panel: BattleInfoPanel = null
## 左方行动轴（UI-13）
var turn_order_bar: TurnOrderBar = null
## 回合/阶段横幅（UI-14）
var turn_banner: BattleTurnBanner = null
## 撤退标记（`>>`），按格子存；测试要断言「原地留了标记」
var _retreat_markers: Array[Node2D] = []
## Hediff 定义表（蹲伏要用）
var hediff_registry: HediffRegistry = null
## 悔棋按钮 + 「上一步移动」的记录
var undo_button: BattleUndoButton = null
## 战斗反馈层（UI-12）：伤害/破甲/倒地飘字
var fx: BattleFx = null
var fx_layer: Node2D = null
## UI-12-B：敌方开火前准星停留时间（秒）。玩家要求「先出准星，等 1 秒再结算」。
## 测试会把它置 0 让推进保持同步（便于断言），游戏里用 1.0。
var enemy_aim_seconds: float = 1.6
## 准星出现后，隔多久才拉出敌方瞄准虚线（剩下的时间两者一起停留）
var enemy_aim_line_delay: float = 0.5
## 我方开火前的表现时长与虚线延迟（与敌方同款）
var player_shot_seconds: float = 1.6
## T-106：逐发飘字之间的间隔（三连发依次跳出来）。pacing_enabled=false 时不等待。
var shot_popup_seconds: float = 0.12
## 监视开火的表现时长（用户 2026-11-24 指定 6 步，缺一不可）：
## 准星/瞄准线/OVERWATCH 出现后停留多久（`overwatch_aim_seconds`），以及线比准星晚多少出现。
var overwatch_aim_seconds: float = 1.0
var overwatch_line_delay: float = 0.35
var player_shot_line_delay: float = 0.5
## 表现节奏总开关：
##   true  = 有动画（走位补间播完才继续、敌方开火前有准星与虚线）
##   false = 全部瞬时（测试用；否则场景级断言会变成时序竞态）
var pacing_enabled: bool = true
## 走位补间时长（秒）。比我方「瞬移感」更慢一点，让人看清移动
var move_seconds: float = 0.22
## 表现步骤日志（诊断/测试用）：["enemy_aim", "enemy_aim_line", "enemy_aim_clear", ...]
var presentation_log: Array[String] = []
var _intent_check_tick: int = 0
var _intent_ensure_tick: int = 0
## 正在等结算的敌方目标（用于「打空补 MISS」）
var _pending_enemy_target: int = -1
var _pending_enemy_hit: bool = false
## T-106：这次敌方开火是否已经产生过「逐发」反馈。已经有的话就不要再补一个 MISS
## （否则三连发全打空会变成 3 个逐发 MISS + 1 个兜底 MISS）。
var _pending_enemy_shot_feedback: bool = false
var vitals_bars: VitalsBars = null
var top_bar: Control = null

var _unit_views: Dictionary = {}
var _nodes: Dictionary = {}
## 通用组件（TECH-01）：HUD 装配/刷新 + 单位视图层，见 battle_hud.gd / battle_unit_views.gd
var hud: BattleHud = null
var unit_views: BattleUnitViews = null
var board: BattleBoardPresenter = null
var presenter: BattlePresenter = null
var intents: BattleIntents = null
var undo: BattleUndoController = null
## 大地图相机（P5）：缩放 0.5~2.0 / 拖动 / 边界限制 / 跟随我方当前单位
var camera_controller: BattleCameraController = null
## P0-3 波次：数据源是同一份关卡 JSON 的 waves；适配器只负责找空格/装配/登记
var wave_director: WaveDirector = null
var wave_spawner: WaveSpawner = null
## 剧本（P0-4）：装配与分发全部在 BattleStoryHost（场景只保留一个引用 + 转 tick/输入）
var story_host: BattleStoryHost = null

## 兼容读取（测试与调试用；剧本逻辑不在这里）
var story_runner: StoryRunner:
	get:
		return story_host.runner if story_host != null else null
var story_adapter: StoryWorldAdapter:
	get:
		return story_host.adapter if story_host != null else null
var story_beacon: Control = null
var story_escort = null
## 选中四角：挂在 BoardView（地面高亮层），保证在小人/武器之下、地面高亮之上。
var selection_marker: Node2D = null
const SelectionMarkerClass = preload("res://scripts/ui/battle/selection_marker.gd")
const ContentValidatorClass = preload("res://scripts/systems/assembly/content_validator.gd")
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")
## 飞行/起飞这类持续特效：unit_id -> SkillEffectLayer 里的循环节点
var _flying_effects: Dictionary = {}
var story_view: StoryView:
	get:
		return story_host.view if story_host != null else null
## 战斗流程是否已开始（保证 battle_flow_started 只发一次）
var _flow_started: bool = false
## 剧本关的流程闸门：有剧本时先关，剧本 action battle_start 才放行
var _story_flow_gate: bool = false
var _story_flow_allowed: bool = false
## 测试可关掉真正的换场景（否则 headless 测试会把场景切走）
var story_scene_change_enabled: bool = true
## 最近一次剧本请求切到的场景（测试断言用）
var last_story_scene_change: String = ""


## 大地图：数据 → GridState（逻辑）+ MapView（表现）。失败返回 null 并 push_error。
func _build_bigmap_grid() -> GridState:
	var map_data: MapData = ContentRegistryClass.load_map_data(map_path)
	if map_data == null or not map_data.is_clean():
		push_error("BattleScene: 地图数据有误 %s" % map_path)
		return null
	# 旧的内置手绘层收起（不删除：回滚/对比时还在）
	for layer: TileMapLayer in [terrain, props_wall, props_furniture, props_plant]:
		if layer != null:
			layer.visible = false
	var map_root: Node2D = get_node_or_null(^"MapRoot") as Node2D
	if map_root == null:
		push_error("BattleScene: 缺少 MapRoot 节点（battle.tscn）")
		return null
	var view: MapView = MapView.new()
	view.name = "MapView"
	map_root.add_child(view)
	map_view = view
	if not view.build(map_data):
		push_error("BattleScene: 地图渲染失败 %s：%s" % [map_path, ", ".join(view.errors)])
		return null
	print("[大地图] %s（%s）" % [map_data.summary(), map_path])
	var grid: GridState = MapLoader.load_grid(map_data)
	if grid != null:
		view.bind_door_grid(grid)
	return grid


func _ready() -> void:
	# 内容管线入口：所有地图/单位/技能/AI profile 先过统一校验。
	var content_errors: Array[String] = ContentValidatorClass.validate_all()
	for message: String in content_errors:
		push_error("BattleScene 内容校验：" + message)
	# 失败重试：同一进程内重载本场景，先把关卡切回失败那一关
	var retry_data: Dictionary = BattleScene.retry_snapshot
	if not retry_data.is_empty() and not BattleScene.retry_level.is_empty():
		level_id = BattleScene.retry_level
	# 选人界面传来的一次性请求：覆盖本场景的关卡与地图（P2）。
	# 没有请求时行为逐字不变：level_id / map_path 仍是 @export 的值。
	if BattleRequestClass.has_pending():
		var request: Dictionary = BattleRequestClass.take()
		level_id = str(request.get("level_id", ""))
		map_path = str(request.get("map_path", ""))
		_pending_party = (request.get("party", []) as Array).duplicate(true)
		# 「继续战斗」：存档里的快照直接走进 retry_data（同一条恢复链，不是第二套）
		if retry_data.is_empty() and request.get("snapshot", {}) is Dictionary:
			retry_data = (request.get("snapshot", {}) as Dictionary).duplicate(true)
			if not retry_data.is_empty():
				print("[战斗] 从存档继续：章节 %s" % str(retry_data.get("chapter", "")))
		print("[战斗] 选人请求：关卡 %s 地图 %s 队伍 %d 人" % [level_id, map_path, _pending_party.size()])
	if level_id.is_empty() and map_path.is_empty() and scenario_path.is_empty():
		push_error("BattleScene: 未提供关卡（level_id / map_path / scenario_path）——禁止回退到测试场景")
		return
	var missing: Array[String] = []
	terrain = _bind("Terrain", terrain_path, missing) as TileMapLayer
	props_wall = _bind("PropsWall", props_wall_path, missing) as TileMapLayer
	props_furniture = _bind("PropsFurniture", props_furniture_path, missing) as TileMapLayer
	props_plant = _bind("PropsPlant", props_plant_path, missing) as TileMapLayer
	board_view = _bind("BoardView", board_view_path, missing) as BattleBoardView
	unit_layer = _bind("UnitViewLayer", unit_view_layer_path, missing) as Node2D
	fx_layer = _bind("FxLayer", fx_layer_path, missing) as Node2D
	if board_view != null:
		selection_marker = SelectionMarkerClass.new()
		selection_marker.z_index = 0
		board_view.add_child(selection_marker)
	# 层级（用户 2026-12-05：敌人意图盖住了小人）：
	#   意图画布 = 6（在 BoardView 里），小人必须压在它上面；飘字/特效再压在小人上面。
	#   地面(0) < 选中(1) < 意图(6) < 小人(7) < 尸体(8) < 飘字/枪口(9) < 技能特效(10)
	if unit_layer != null:
		unit_layer.z_index = 7
	if fx_layer != null:
		fx_layer.z_index = 9
	_bind("BubbleLayer", bubble_layer_path, missing)
	hud_label = _bind("HUD", hud_path, missing) as Label
	camera = get_node_or_null(^"Camera2D") as Camera2D
	if not missing.is_empty():
		push_error("BattleScene: 约定节点缺失 %s（见 TASKS_BATTLE §1 / A-26）" % str(missing))
		return

	# HUD（三栏 + 行动轴 + 横幅 + 技能栏 + 悔棋按钮）交给通用组件建（TECH-01）
	# 此刻 session / scenario / grid 还不存在，先把引用留空，等装配完再 setup 一次
	hud = BattleHud.new()
	hud.setup(self, null, null, selection, null, null, hud_label, fx_layer)
	hud.build_all(_on_skill_pressed, _on_undo_pressed)
	_adopt_hud()
	_build_retry_ui()

	# 关卡入口：单文件关卡 = data/maps/<id>.json（地图 + 单位 + 波次 + 剧本同一份）。
	# 兼容旧数据：若关卡里还写了 "map" 字段，仍按它走（迁移期用；新数据不再写）。
	if not level_id.is_empty():
		scenario_path = "res://data/maps/%s.json" % level_id
		if map_path.is_empty():
			var level_data: Dictionary = ConfigLoader.read_json(scenario_path)
			var level_map: String = str(level_data.get("map", ""))
			# 只有「文件里真的带地图层」时，才把关卡文件自己当地图（单文件关卡）；
			# 旧关卡（skirmish_3v3 / bigmap_demo 等）没有 layers，继续走内置 TileMapLayer，不会被当 0×0 地图。
			var is_single_file_map: bool = level_data.has("layers") and level_data.has("size")
			if not level_map.is_empty():
				map_path = level_map
			elif is_single_file_map:
				map_path = scenario_path
			else:
				map_path = ""

	# ① 棋盘：有 map_path 走大地图；否则读内置 TileMapLayer（旧路径不变）
	if not map_path.is_empty():
		grid = _build_bigmap_grid()
	else:
		# 地表层 + 三层物件一次性读成 GridState（类型与占格来自 asset_declarations.json）
		grid = TileMapBoardBuilder.build_layers([terrain, props_wall, props_furniture, props_plant])
	# Hediff 定义表（蹲伏用；数据在 data/hediffs/*.json）
	hediff_registry = HediffRegistry.new()
	if not hediff_registry.load_all():
		push_error("BattleScene: Hediff 定义加载失败")
	if grid == null:
		push_error("BattleScene: 从 Terrain 读不出棋盘")
		return

	# ② 部队 + 会话 + 寻路
	balance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	# 关卡路径在 _ready 前段已按 level_id 解析好（含关卡引用的地图）
	scenario = BattleScenario.from_json(scenario_path, balance, registry)
	if scenario == null or scenario.has_errors():
		push_error("BattleScene: 部队装配失败 %s" % str(scenario.errors if scenario != null else "null"))
		return
	scenario.hediff_lookup = Callable(hediff_registry, "get_definition")
	# 选人界面的主/副/护甲/小道具覆盖（关卡默认只提供基础）
	for member: Dictionary in _pending_party:
		var applied: int = scenario.apply_player_loadout(
			str(member.get("config", "")),
			str(member.get("main_weapon", "")),
			str(member.get("side_weapon", "")),
			str(member.get("armor", "")),
			str(member.get("gear", "")))
		if applied == 0:
			push_warning("BattleScene: 选人 loadout 没找到现场单位 %s" % str(member.get("config", "")))
	if not scenario.adopt_grid(grid):
		push_error("BattleScene: 出生格不合法 %s" % str(scenario.errors))
		return
		return
	# 剧本待机单位（引导 NPC：在场但不会占用回合）必须在 make_session（会 begin_round 建行动轴）之前标记
	var level_meta: Dictionary = ConfigLoader.read_json(scenario_path)
	_level_meta = level_meta
	_apply_script_idle_units(level_meta.get("script", {}) as Dictionary)
	# 失败重试：先回填单位状态/站位/靶子（波次在波次系统装配后回填）
	if not retry_data.is_empty():
		var snapshot_errors: Array[String] = BattleSnapshot.apply(
			retry_data, scenario, grid, null, null, Callable(hediff_registry, "get_definition"))
		for message: String in snapshot_errors:
			# 快照可能来自稍旧的版本/半截状态：回填失败要能看到，但不该把游戏卡在报错断点上
			push_warning("BattleScene: 重试快照回填失败：%s" % message)
	session = scenario.make_session()
	# 读档继续：make_session 会 begin_round（重刷 AP/重建行动轴），
	# 必须在它之后把「存档时打到哪」写回去，否则读档回来所有人 AP 满格
	if not retry_data.is_empty():
		var turn_errors: Array[String] = BattleSnapshot.restore_turn_state(retry_data, scenario, session)
		for message: String in turn_errors:
			push_error("BattleScene: 读档回填回合态失败：" + message)
	pathfinder = scenario.make_pathfinder()
	# 技能特效层：表现层自己读 data/skill_effects.json（逻辑层不感知）
	effect_layer = SkillEffectLayer.new()
	effect_layer.name = "SkillEffectLayer"
	add_child(effect_layer)
	effect_layer.z_index = 10
	# 入场特效：薇斯纳【起飞】等（被动入场时播一次）
	play_spawn_effects.call_deferred()
	# 尸体：只读 session.corpses，场景每帧同步一次（死亡→留尸，撤场不留）
	corpse_view = CorpseView.new()
	corpse_view.name = "CorpseView"
	# 尸体（暗块 + 红叉）必须压在小人上面：用户 2026-12-05「尸体的叉子跑到小人下面了」
	corpse_view.z_index = 8
	add_child(corpse_view)
	# 靶子被打掉：表现层单独一个响应者（TargetPresenter），场景只接线
	target_presenter = TargetPresenter.new()
	target_presenter.setup(map_view, grid, Callable(self, "_sync_view"))
	if scenario.targets != null:
		scenario.targets.destroyed.connect(target_presenter.on_destroyed)
	if not retry_data.is_empty():
		_restore_target_visuals()
	# ②.5 波次：关卡 JSON 的 waves → WaveDirector（纯状态机）→ WaveSpawner（装配/找格/登记）
	#   这里只放 trigger=start 的波；trigger=flow_start 要等第一个我方回合（见 _notify_flow_started）
	var level_data: Dictionary = level_meta
	var level_waves: Array = level_data.get("waves", []) if level_data.get("waves", []) is Array else []
	if not level_waves.is_empty():
		wave_director = WaveDirector.new()
		if wave_director.setup_from_waves(level_waves):
			wave_spawner = WaveSpawner.new()
			if wave_spawner.setup(wave_director, scenario, grid, session):
				wave_spawner.on_units_changed = Callable(self, "_on_wave_units_changed")
				wave_spawner.on_failed = Callable(self, "_on_wave_failed")
				var waves: Dictionary = (retry_data.get("waves", {}) as Dictionary) if not retry_data.is_empty() else {}
				if waves.has("director"):
					# 读档继续：**不能 start()**。start() 会把第一波重新刷一遍，
					# 结果就是「读档后死掉的敌人复活 + 多出一批新敌人」。
					# 直接按快照恢复导演/生成器的登记，单位本身已由 BattleSnapshot.apply 回填。
					wave_director.restore_snapshot(waves["director"] as Dictionary)
					if waves.has("spawner"):
						wave_spawner.restore_snapshot(waves["spawner"] as Dictionary)
				else:
					wave_spawner.start()
				_refresh_wave_hud()
				# 还有波没入场 → 不能因为「场上没敌人」判胜
				session.set_pending_spawns(wave_director.remaining_wave_count())
			else:
				push_error("BattleScene: 波次适配器装配失败 %s" % str(wave_spawner.errors))
		else:
			push_error("BattleScene: 波次配置非法 %s" % str(wave_director.errors))

	# ②.6 剧本（P0-4）：关卡 script → ScriptDefinition → StoryRunner → StoryView
	var story_start: String = str(retry_data.get("chapter", ""))
	_start_story(level_data, story_start)

	# ③ 行动来源：我方由玩家点，敌方由 AI
	player_source = PlayerActionSource.new()
	ai_source = AiActionSource.new(AiDriver.new(balance))

	# ④ 通用组件拿到真实引用：HUD 重挂一次（此时才有 session/scenario/grid）
	hud.setup(self, session, scenario, selection, grid, balance, hud_label, fx_layer)
	unit_views = BattleUnitViews.new()
	unit_views.setup(self, unit_layer, grid, pathfinder, scenario, _unit_views, _retreat_markers,
		player_color, enemy_color)
	unit_views.spawn_all(scenario)
	# ⑤ 棋盘反馈 + 推进器（两个通用组件，见 battle_board_presenter.gd / battle_presenter.gd）
	board = BattleBoardPresenter.new()
	board.setup(self, board_view, grid, selection, scenario, session, balance, pathfinder)
	presenter = BattlePresenter.new()
	driver = BattleDriver.new()
	driver.setup(
		func() -> void: await presenter.advance_once(),
		func() -> void: await get_tree().process_frame)
	presenter.setup(self, session, scenario, grid, balance, selection,
		player_source, ai_source, board, hud, unit_views)
	# ⑥ 玩家意图翻译器（点击 / 技能 / 结束回合 / 悔棋）
	undo = BattleUndoController.new()
	undo.setup(self, session, scenario, grid, pathfinder, player_source, hud)
	intents = BattleIntents.new()
	intents.setup(self, session, scenario, grid, pathfinder, balance, selection,
		player_source, board, hud, hediff_registry, undo)
	# 开火槽位上报（剧本 weapon_fired 用）：单向下报，意图层不认识剧本
	intents.on_shot_fired = Callable(self, "_on_shot_fired")
	intents.on_aim_armed = Callable(self, "_on_aim_armed")
	intents.on_moved = Callable(self, "_on_moved")
	if story_host != null and story_host.port != null:
		story_host.port.input_lock_changed.connect(set_input_locked)
		story_host.port.cinematic_requested.connect(_run_cinematic)
		story_host.adapter.region_query = Callable(self, "any_unit_on_cells")
		story_host.on_chapter_abort = Callable(self, "abort_cinematic")
		story_host.port.wave_force_clear_requested.connect(_on_story_wave_force_clear)
	intents.on_reloaded = Callable(self, "_on_reloaded")
	_sync_view()
	# 读档是从暂停菜单跳过来的（ESC -> 读取存档）：树还停着的话，推进链整条冻住，
	# 界面就只剩「半边」—— 用户 2026-12-06 报障：头像/行动轴/大量内容全没了。
	if get_tree().paused:
		get_tree().paused = false
		print("[Innertest] 读档进入战场：已解除遗留暂停")
	if not retry_data.is_empty():
		_refresh_hud_for_restored_state()
	print("[Innertest] 场景树就绪：%d 个约定节点全部命中" % _nodes.size())
	print("[Innertest] 棋盘 %d×%d" % [grid.get_grid_size().x, grid.get_grid_size().y])

	# ⑦ 相机：装配后立刻建，并跟随我方第一个可操作单位
	camera_controller = BattleCameraController.new()
	add_child(camera_controller)
	if camera_controller.setup(camera, grid, get_viewport_rect().size):
		# 滚轮在信息栏/技能面板里时只滚面板，不缩放地图
		if hud != null:
			camera_controller.set_scroll_guard(Callable(hud, "is_point_over_scroll_panel"))
		get_viewport().size_changed.connect(func() -> void: camera_controller.set_view_size(get_viewport_rect().size))
		# 进入地图立刻同时框住阿廖莎和沃雅妮莎，而不是先贴到某一个人身上
		_frame_initial_camera()
	else:
		push_warning("BattleScene: 相机装配失败 %s" % str(camera_controller.errors))
	# 剧本端口创建时 unit_views 还没建（_start_story 在 ③ 之前），这里补绑一次；
	# 否则波次 spawn 的维萨戈/帕拉萨提只有逻辑单位、没有 UnitView。
	if story_port != null:
		story_port.bind_views(unit_views, camera_controller)
	# 剧本端口现在可以拿到单位视图与相机了（此前建端口时它们还不存在）

	# ⑧ 推进到我方第一个可操作回合（`auto_advance=false` 时留给测试手动驱动）
	if auto_advance:
		_advance_until_player_turn()
	if not retry_data.is_empty():
		BattleScene.retry_snapshot = {}
		BattleScene.retry_chapter = ""
		BattleScene.retry_level = ""


# ---------------------------------------------------------------- 输入

## 输入路由在 battle_intents.gd（它本来就叫「意图层」）。
func _unhandled_input(event: InputEvent) -> void:
	# ESC：关卡内菜单（等同主页菜单 + 保存）。放在最前面，对话/演出期间也能呼出。
	_ensure_pause_menu()
	if event.is_action_pressed("ui_cancel"):
		if is_save_picker_open():
			close_save_picker()
		elif is_paused_menu_open():
			resume_from_pause()
		else:
			open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	# 暂停菜单打开期间，战斗不接受任何输入（菜单自己处理鼠标）
	if is_paused_menu_open() or is_save_picker_open():
		get_viewport().set_input_as_handled()
		return
	# 剧本对话进行中：先吃掉输入（推进/跳过由 StoryView 处理），不让玩家点棋盘
	if story_host != null and story_host.blocks_input():
		# 对话期间左键一律推进对话；右键拖动/滚轮仍交给相机
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and story_view != null:
				story_view.advance()
				get_viewport().set_input_as_handled()
				return
		if camera_controller != null and camera_controller.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_F:
		if story_host != null:
			story_host.press_interact()
		return
	# 地图点击/悬停：意图层负责世界坐标 → 格子 → ClickRouter
	if intents != null and camera != null:
		intents.on_input(event, camera)
## 数据声明的剧本待机单位（引导 NPC）→ UnitState 标记；缺失单位必须报错，不静默
func _apply_script_idle_units(script_data: Dictionary) -> void:
	if scenario == null:
		return
	for raw_id: Variant in (script_data.get("idle_units", []) as Array):
		var idle_unit: UnitState = scenario.unit_by_id(int(raw_id))
		if idle_unit == null:
			push_error("BattleScene: script.idle_units 指向不存在的单位 %s" % str(raw_id))
			continue
		idle_unit.set_scripted_idle(true)


func _start_story(level_data: Dictionary, start_chapter: String = "") -> void:
	story_port = StoryActionPort.new()
	if not story_port.setup(scenario, session, grid):
		push_error("BattleScene: 剧本执行端口装配失败")
		story_port = null
		return
	# 端口在场景后半段才创建：这里必须补绑视图/相机，否则新 spawn 的 NPC 没有 UnitView。
	story_port.bind_views(unit_views, camera_controller)
	story_port.scene_change_requested.connect(_on_story_scene_change)
	story_port.beacon_changed.connect(_on_story_beacon)
	story_port.lead_requested.connect(_on_story_lead)
	story_port.ammo_refilled.connect(func(unit_id: int) -> void:
		var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
		if hud != null:
			hud.refresh_top_bar(unit, "main"))
	if unit_views != null:
		story_escort = StoryEscortClass.new()
		story_escort.setup(get_tree(), grid, scenario, unit_views)
	_story_flow_gate = true
	story_host = BattleStoryHost.new()
	if not story_host.start(level_data, session, scenario, grid, wave_director, self,
			Callable(self, "_set_hud"), story_port, Callable(self, "_story_battle_start"), start_chapter):
		story_host = null
		_story_flow_gate = false
	else:
		story_host.finished.connect(_on_story_finished)
		if story_host.view != null:
			story_host.view.camera_input.connect(_on_story_camera_input)
			var layer: CanvasLayer = story_host.view.get_parent() as CanvasLayer
			if layer != null:
				story_beacon = StoryBeaconClass.new()
				story_beacon.name = "StoryBeacon"
				layer.add_child(story_beacon)
				story_beacon.setup(camera)


## 剧本要求切场景（例如走进薇斯纳家）：由场景执行，端口/剧本都不碰 SceneTree
## 通用带领：Vody 走一段，等玩家跟上，再走一段（不瞬移）。
func _on_story_lead(unit_id: int, target: Vector2i, follower_id: int, max_gap: int) -> void:
	if story_escort == null and unit_views != null:
		story_escort = StoryEscortClass.new()
		story_escort.setup(get_tree(), grid, scenario, unit_views)
	if story_escort != null:
		story_escort.lead(unit_id, target, follower_id, max_gap)


## 剧情导航箭头：目标格在画面外时画边缘绿色箭头。
func _on_story_beacon(cell: Vector2i, active: bool) -> void:
	if story_beacon == null:
		return
	if active:
		story_beacon.set_target(BoardInteraction.cell_center(cell))
	else:
		story_beacon.clear()


## 剧本要求开始战斗（号角 / 第一波入场）：放行流程闸门并立刻触发一次
func _story_battle_start() -> void:
	_story_flow_allowed = true
	_notify_flow_started()
	_set_hud("号角响起：敌人来了！")


## 剧本全部跑完：临时交回「清空波次 = 胜利」的常规判定
## （等第三波演出章节做出来后，改成由剧本 level_clear 收尾）
func _on_story_finished() -> void:
	if story_beacon != null:
		story_beacon.clear()
	if story_escort != null:
		story_escort.stop()
	if _story_flow_gate:
		session.set_victory_enabled(true)


func _on_shot_fired(unit_id: int, slot: String) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_weapon_fired(unit_id, slot)


## 敌人意图公示（Into the Breach 式）：每大回合开始时算一次，画在棋盘上。
## 每个单位最多两步（第一 AP 蓝、第二 AP 黄）；只读预览，真正的执行仍在敌人回合里
## 由 AiDriver 重新决策（同一世界状态 => 同一结果）。
func _refresh_enemy_intents() -> void:
	if board_view == null or scenario == null or session == null or pathfinder == null:
		return
	# 新回合/整盘刷新：解除「淡出后别补」的抑制
	_intent_suppressed.clear()
	var entries: Dictionary = AiIntentBoard.preview_all(
		scenario, session, pathfinder, balance, UnitState.Side.ENEMY,
		Callable(self, "_preview_inputs_of"))
	# 不再整体 clear（那会让所有意图同一帧消失）：多出来的单位淡出，其余原地替换
	for raw_existing: Variant in board_view.intents().unit_ids():
		if not entries.has(int(raw_existing)):
			board_view.intents().fade_out(int(raw_existing))
	for unit_id: Variant in entries.keys():
		board_view.intents().set_intent(int(unit_id), entries[unit_id] as Array)


## 意图补全自愈：**每个能行动的敌人都必须有意图**。
## 为什么需要：意图是在几个不同事件里增量维护的（回合开始 / 轮到自己 / 行动完 / 走位落格），
## 任何一条路径漏掉（例如轮到自己时 current_unit 还没切过来、或走位中途被锚点对账清掉），
## 这个敌人就再也没有意图了 —— 真机表现就是「少数敌人不显示意图」。
## 代价很小（现在一次预览约 4ms，且只补缺失的那些），每 0.5 秒补一次。
func _ensure_enemy_intents() -> void:
	if board_view == null or scenario == null or session == null or pathfinder == null:
		return
	var current: UnitState = session.current_unit()
	var current_id: int = current.unit_id if current != null else -1
	for unit: UnitState in scenario.units:
		if not unit.is_active() or unit.side != UnitState.Side.ENEMY:
			continue
		if _intent_suppressed.has(unit.unit_id):
			continue
		if not board_view.intents().intent_of(unit.unit_id).is_empty():
			continue
		# 当前行动者 AP 用完 = 这一回合做完了，不必再补
		if unit.unit_id == current_id and unit.get_ap() <= 0:
			continue
		var steps: Array = _preview_steps_for(unit)
		if not steps.is_empty():
			board_view.intents().set_intent(unit.unit_id, steps)


## 小人**视觉上**所在的格子（读视图位置；没有视图时退回逻辑格）。
## 逻辑格由动作在「执行那一刻」直接跳到终点，视觉格要等补间真的走过去；
## 意图线必须跟着玩家看到的小人走，所以这里以视觉为准。
func _visual_cell_of(unit_id: int) -> Vector2i:
	if unit_views != null:
		var view: UnitView = unit_views.views.get(unit_id, null)
		if view != null and is_instance_valid(view):
			return BoardInteraction.cell_of(view.position)
	return grid.get_cell_of(unit_id)


## 意图锚点自愈：屏幕上任何一条意图虚线都必须从**它现在所在的格子**出发。
## 为什么需要（2026-12-05 真机）：AI 的 MOVED 事件是在【入队时】就发出来的，
## 真正落格要等 driver 执行 MoveAction；两者之间会被处理一次，于是会出现
## 「意图从旧格子出发」的一小段（截图里虚线起点飘在敌人上方）。
## 与其去猜某个事件时序，不如每几帧对账一次：错的就重算，不可行动就清掉。
func _prune_misplaced_intents() -> void:
	if board_view == null or grid == null:
		return
	for raw_id: Variant in board_view.intents().unit_ids():
		var unit_id: int = int(raw_id)
		var steps: Array = board_view.intents().intent_of(unit_id)
		if steps.is_empty():
			continue
		# 用**小人脚下**的格子，而不是逻辑格：逻辑格在动作执行那一刻就已经跳到终点，
		# 拿它剪意图线会让「身后那段」在小人还没迈步时整条消失；口径 2 要的是「一边走一边消失」。
		# 视觉格跟着走位补间前进，剪断就自然逐格发生（没有视图时退回逻辑格）。
		var current_cell: Vector2i = _visual_cell_of(unit_id)
		if (steps[0] as Dictionary).get("from_cell") == current_cell:
			continue
		# 用户口径（2026-12-06）：按意图走就「身后那段消失、身前不动」，所以这里是**剪**不是清；
		# 不在路径上 = 偏离意图 -> 记实际轨迹（红虚线），原来的意图线留到行动结束再淡出。
		if board_view.intents().trim_at(unit_id, current_cell):
			continue
		# 只有「正在行动的这个人」才画红虚线：别人（还没轮到的）意图对不上只是数据过期，
		# 不能给它画实际轨迹，否则红虚线会在场上残留（用户 2026-12-06 截图）
		# 谁在行动以 TurnManager 为准（session.current_unit() 是流程缓存，回合边界上会过期）
		var acting_id: int = session.turn_manager.current_id() \
			if session != null and session.turn_manager != null else -1
		if acting_id == unit_id:
			_record_actual_to(unit_id, current_cell)


## 敌人走完一步（MOVED + 动画播完）：按意图走就剪掉身后那段；偏离就记红虚线。
## 不在这里重算意图 —— 重算会让整条线「闪一下再出现」（用户 2026-12-06 报障）。
func _on_enemy_step_done(unit_id: int) -> void:
	if board_view == null or grid == null:
		return
	var cell: Vector2i = grid.get_cell_of(unit_id)
	if board_view.intents().trim_at(unit_id, cell):
		return
	# 偏离意图：把实际走过的路线**逐格**补进去（走 A* 路线，不画「起点到终点」的直斜线）
	var actual: Array = board_view.intents().actual_path_of(unit_id)
	var from_cell: Vector2i = cell
	if not actual.is_empty():
		var last_cell: Variant = actual[actual.size() - 1]
		if last_cell is Vector2i:
			from_cell = last_cell
	else:
		var steps: Array = board_view.intents().intent_of(unit_id)
		if not steps.is_empty() and steps[0] is Dictionary:
			var raw_from: Variant = (steps[0] as Dictionary).get("from_cell", cell)
			if raw_from is Vector2i:
				from_cell = raw_from
	_append_actual_route(unit_id, from_cell, cell)


## 把 from -> to 的实际路线逐格写进红虚线（优先按寻路路线；寻不到就直线补齐相邻格）
## 从「已经记下的最后一格」补路线到 to_cell（没有历史则直接从 to_cell 起）
func _record_actual_to(unit_id: int, to_cell: Vector2i) -> void:
	var actual: Array = board_view.intents().actual_path_of(unit_id)
	var from_cell: Vector2i = to_cell
	if not actual.is_empty():
		var last_raw: Variant = actual[actual.size() - 1]
		if last_raw is Vector2i:
			from_cell = last_raw
	_append_actual_route(unit_id, from_cell, to_cell)


func _append_actual_route(unit_id: int, from_cell: Vector2i, to_cell: Vector2i) -> void:
	if from_cell == BoardInteraction.OUT_OF_BOUNDS or to_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	if from_cell != to_cell:
		var route: Array[Vector2i] = []
		if pathfinder != null and pathfinder.is_ready():
			route = pathfinder.find_path(from_cell, to_cell, true)
		if route.is_empty():
			route = _straight_route(from_cell, to_cell)
		for step_cell: Vector2i in route:
			board_view.intents().add_actual_cell(unit_id, step_cell)
		return
	board_view.intents().add_actual_cell(unit_id, to_cell)


## 寻路失败时的兜底：沿差值逐轴推进，保证每一段都是相邻格（不出现跨格斜线）
func _straight_route(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cursor: Vector2i = from_cell
	var guard: int = 0
	while cursor != to_cell and guard < 512:
		guard += 1
		if cursor.x != to_cell.x:
			cursor.x += signi(to_cell.x - cursor.x)
		elif cursor.y != to_cell.y:
			cursor.y += signi(to_cell.y - cursor.y)
		out.append(cursor)
	return out


## 一个动作做完了：只收掉**它自己那一段**意图（蓝段走完 -> 黄段还在）。
## 用户 2026-12-06 追加口径：黄段和蓝段完全同等 —— 身后消失、走出路线留红段；
## 只有「这一段是最后一段」才整条收掉并抑制本回合的补全。
func _consume_enemy_intent_step(unit_id: int) -> void:
	if board_view == null:
		return
	var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
	# AP 已经用完 / 人已经倒下：剩下的段落地执行不了，不能继续挂在场上骗人
	var can_continue: bool = unit != null and unit.is_active() and unit.get_ap() > 0
	var consumed_index: int = _first_step_ap_index(unit_id)
	var has_next: bool = board_view.intents().consume_first_step(unit_id)
	if has_next and can_continue:
		# 还有下一段：不抑制，并按**当前**局面把它刷新一次
		# （上一手可能给自己上了 Hediff / 打死了原本要打的目标，旧的黄段会挂错位置）
		_intent_suppressed.erase(unit_id)
		_refresh_remaining_segment(unit_id, consumed_index + 1)
		return
	if has_next:
		board_view.intents().clear_intent(unit_id)
	_intent_suppressed[unit_id] = true


func _first_step_ap_index(unit_id: int) -> int:
	var steps: Array = board_view.intents().intent_of(unit_id)
	if steps.is_empty():
		return 0
	return int((steps[0] as Dictionary).get("ap_index", 1))


## 把「还剩下的段」按当前局面重算一遍，并给它正确的 AP 序号（= 刚消耗掉的段 + 1）。
## 颜色口径（用户 2026-12-06）：第一 AP 蓝、第二 AP 黄；蓝段走完 -> 剩下的是第二 AP -> 黄。
## 为什么必须重算：第二 AP 的计划是在第一手**之前**预览的，而第一手可能改变局面
## （精确瞄准给自己加 Hediff、目标被打死、敌人走位）—— 不重算就会挂着一条假线。
func _refresh_remaining_segment(unit_id: int, p_next_ap_index: int) -> void:
	_update_enemy_intent(unit_id, true)
	var fresh: Array = board_view.intents().intent_of(unit_id)
	if fresh.is_empty():
		return
	# 屏幕上只保留「下一手」这一段（用户口径：蓝 = 第一 AP，黄 = 第二 AP，最多两条线）：
	# 0 AP 技能（如精确瞄准）也占一次动作，不截断就会出现第三条线（ap_index 3）。
	var next_steps: Array = [fresh[0]]
	(next_steps[0] as Dictionary)["ap_index"] = 2
	board_view.intents().set_intent(unit_id, next_steps)


## 意图清掉（回合结束 / 失效）：**立刻**消失，并记下抑制，等它下次轮到自己/新回合再出现。
## 用户 2026-12-06：每个敌人行动完之后，它的意图线（含偏离时的红虚线）就必须立刻消失。
func _clear_enemy_intent_live(unit_id: int) -> void:
	if board_view == null:
		return
	_intent_suppressed[unit_id] = true
	board_view.intents().clear_intent(unit_id)


## 兼容旧调用名（淡出语义已废弃）
func _fade_enemy_intent(unit_id: int) -> void:
	_clear_enemy_intent_live(unit_id)


## 只重算一个单位的意图（它刚行动完 / 它的目标失效）。空 steps 会顺手清掉它。
## p_is_current_turn：由 TURN_START 事件传 true —— 事件本身就是「轮到它了」的权威，
## 此时不该再用 current_id() 去质疑它（回合边界上两者可能差一拍，一质疑就整轮不重算）。
func _update_enemy_intent(unit_id: int, p_is_current_turn: bool = false) -> void:
	if board_view == null or scenario == null or session == null or pathfinder == null:
		return
	# 轮到它了 / 明确重算：允许重新出现意图
	_intent_suppressed.erase(unit_id)
	var unit: UnitState = scenario.unit_by_id(unit_id)
	# 「谁在行动」以 TurnManager 为准：session.current_unit() 是流程缓存，回合边界上会过期。
	# 真机 2026-12-06：轮到自己时缓存还指着上一个人 -> 这里把自己的意图清掉 -> 整轮显示
	# ROUND_START 的旧计划，和实际走位差好几格。
	var acting_id: int = -1
	if session.turn_manager != null:
		acting_id = session.turn_manager.current_id()
	if unit == null or not unit.is_active() or unit.side != UnitState.Side.ENEMY \
			or (not p_is_current_turn and acting_id >= 0 and acting_id != unit_id):
		_fade_enemy_intent(unit_id)
		return
	# AP 用完不是「清空意图」的理由：它这一手做过的事要一直显示到回合结束
	# （用户 2026-12-05：意图会一闪而过然后消失）
	if unit.get_ap() <= 0:
		return
	var steps: Array = _preview_steps_for(unit)
	if steps.size() > 0 and (steps[0] as Dictionary).get("from_cell") != grid.get_cell_of(unit_id):
		push_warning("意图起点与单位格子不一致：u%d intent=%s actual=%s（刚重算就错）" % [
			unit_id, str((steps[0] as Dictionary).get("from_cell")), str(grid.get_cell_of(unit_id))])
	board_view.intents().set_intent(unit_id, steps)


## 清掉某个单位的意图（死亡 / 回合结束 / 离场）。
func _clear_enemy_intent(unit_id: int) -> int:
	if board_view == null:
		return 0
	_fade_enemy_intent(unit_id)
	return board_view.intents().count()


## 玩家行动后：只重算「目标已经失效」的那几个敌人（整盘重算太贵）。
func _refresh_stale_enemy_intents() -> void:
	if board_view == null or scenario == null:
		return
	for unit_id: Variant in board_view.intents().unit_ids():
		var steps: Array = board_view.intents().intent_of(int(unit_id))
		if _intent_still_valid(steps):
			continue
		_update_enemy_intent(int(unit_id))


## 意图是否还有效：它要打的目标还活着、还在原来那格。
func _intent_still_valid(steps: Array) -> bool:
	for raw: Variant in steps:
		var step: Dictionary = raw as Dictionary
		var target_id: int = int(step.get("target_unit_id", -1))
		if target_id < 0:
			continue
		var target: UnitState = scenario.unit_by_id(target_id)
		if target == null or not target.is_active():
			return false
		if bool(step.get("fire", false)) \
				and scenario.grid.get_cell_of(target_id) != step.get("target_cell", Vector2i(-1, -1)):
			return false
	return true


## 意图公示的输入：**和 AiDriver 执行时同一批**（目标/友军/威胁图/路线场/战略乘数）。
## 为什么必须同源（2026-12-06 真机）：旧口径自己另建威胁图、且不传战略乘数与路线场，
## 于是「公示的移动路线」和「真正执行的移动路线」能差好几格 —— 意图线整条挂在敌人旧位置，
## 玩家看到的意图是假的。现在唯一来源是 AiDriver 的按回合缓存。
func _preview_inputs_of(unit: UnitState) -> Dictionary:
	if ai_source == null or ai_source.driver == null or unit == null:
		return {}
	if session == null or scenario == null or pathfinder == null:
		return {}
	return ai_source.driver.preview_inputs(session, scenario, unit, pathfinder)


## 一个单位的完整意图（最多两步）；输入与执行器同源（见 _preview_inputs_of）。
func _preview_steps_for(unit: UnitState, max_steps: int = 2) -> Array:
	if unit == null or scenario == null or session == null or pathfinder == null:
		return []
	var inputs: Dictionary = _preview_inputs_of(unit)
	return AiIntentBoard.preview_steps(unit, scenario, session, pathfinder, balance,
		inputs.get("danger", null) as AiDangerMap, max_steps,
		inputs.get("field", null) as AiPathField,
		inputs.get("intent_mult", {}),
		inputs.get("targets", []),
		inputs.get("allies", []))

func _on_moved(unit_id: int, ap_cost: int) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_move(unit_id, ap_cost)


func _on_reloaded(unit_id: int) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_reload(unit_id)


func _on_story_scene_change(path: String) -> void:
	last_story_scene_change = path
	if not story_scene_change_enabled:
		_set_hud("[剧本] 切场景：%s（测试已拦截）" % path)
		return
	if path.is_empty() or not ResourceLoader.exists(path):
		push_error("BattleScene: 剧本要切的场景不存在：%s" % path)
		Reject.warn("剧本", "场景不存在：%s" % path, "")
		_set_hud("[剧本] 场景不存在：%s" % path)
		return
	get_tree().change_scene_to_file(path)


## 玩家意图（点击 / 技能 / 结束回合 / 悔棋）：实现在 battle_intents.gd（TECH-01）。
## 场景保留同名入口 —— 输入分发与场景级测试都走这里，行为与拆分前一致。
## 演出施法：不消耗玩家回合、不经过玩家输入，但**走真实动作链**（ControlAction / SeaSuicideAction），
## 所以控制 Hediff、留尸、飘字、技能特效全部和玩家真放技能一致（AGENTS §12.4 单一战斗真相）。
func cinematic_cast(unit_id: int, skill_id: StringName, target_ids: Array,
		effect_on: String = "caster") -> bool:
	if scenario == null or session == null:
		return false
	var actor: UnitState = scenario.unit_by_id(unit_id)
	if actor == null or not actor.is_active():
		push_error("演出施法：单位不存在或已离场 u%d" % unit_id)
		return false
	var skill: CharacterSkill = null
	for raw: Variant in scenario.character_skills_of(unit_id):
		var candidate: CharacterSkill = raw as CharacterSkill
		if candidate != null and candidate.id == skill_id:
			skill = candidate
			break
	if skill == null:
		push_error("演出施法：技能不存在 %s（u%d）" % [str(skill_id), unit_id])
		Reject.warn("演出", "技能不存在：%s" % str(skill_id), "")
		return false
	var targets: Array = []
	for raw_id: Variant in target_ids:
		var target: UnitState = scenario.unit_by_id(int(raw_id))
		if target != null and not target.is_gone():
			targets.append(target)
	var action: BattleAction = null
	match str(skill.effect):
		"control":
			if targets.is_empty():
				push_error("演出施法：control 技能没有目标 %s" % str(skill_id))
				return false
			var servant: HediffDefinition = scenario.hediff_lookup.call("control_servant") as HediffDefinition
			var crown: HediffDefinition = scenario.hediff_lookup.call("control_crown") as HediffDefinition
			action = ControlAction.new(actor, targets, balance, session.rng, servant, crown,
				session.event_sink())
		"sea_suicide":
			var suicide: SeaSuicideAction = SeaSuicideAction.new(
				actor, &"vodyanitsa_charm", "control_crown", session.event_sink())
			suicide.units = session.units
			action = suicide
		_:
			push_error("演出施法：暂不支持 effect=%s" % str(skill.effect))
			return false
	if action == null:
		return false
	# 导演口径：演出里的施法不受行动点限制（她本来就不在回合序里）。
	# 缺 AP 就补到够用 —— 不补的话 ControlAction 会以 no_ap 被拒，演出直接断。
	if actor.get_ap() <= 0:
		actor.set_ap(2)
	print("[演出施法] %s u%d targets=%s（效果 %s）" % [
		str(skill_id), unit_id, str(target_ids), str(skill.effect)])
	var is_control: bool = str(skill.effect) == "control"
	var attempts: int = 0
	while true:
		attempts += 1
		# effect_on：caster（默认，特效在施法者身上）/ targets（打在被施法者身上）/ both。
		# 心控这类「效果发生在目标身上」的技能必须让玩家在目标那里看见，否则镜头里什么都没有。
		if effect_on != "targets":
			play_skill_effect(str(skill_id), grid.get_cell_of(unit_id), Vector2i.ZERO)
		if effect_on == "targets" or effect_on == "both":
			for raw: Variant in targets:
				var fx_unit: UnitState = raw as UnitState
				if fx_unit != null and fx_unit.is_active():
					play_skill_effect(str(skill_id), grid.get_cell_of(fx_unit.unit_id),
						Vector2i.ZERO)
		# 正常路径：入队，由 driver 统一推进（和 AI/玩家同一条真相链）。
		# 有些时刻会话没有「正在行动的单位」（演出期间回合可能刚好断在这），
		# 这时直接执行同一个动作对象——仍然是同一个 Action 实现，不另开战斗逻辑。
		if not session.submit(action):
			push_warning("演出施法：%s 无法入队（没有活动回合），改为直接执行" % str(skill_id))
			action.step()
			session.sync_deaths()
			await _play_events()
			for frame: int in 2:
				await get_tree().process_frame
		else:
			# 唯一合法的推进入口是 driver（A-43）：kick_and_wait 会把这手动作真正结算完
			if driver != null:
				await driver.kick_and_wait()
			# 死亡 -> 尸体 的同步在 advance() 的**下一轮**才发生；演出这里没有下一轮，
			# 不显式同步的话「与海为敌」自杀了却看不到尸体（真机 2026-12-05 实测）。
			session.sync_deaths()
			for frame: int in 4:
				await get_tree().process_frame
		print("[演出施法] %s 结算：rejected=%s" % [str(skill_id),
			action.rejected_reason if action.rejected_reason != "" else "ok"])
		if not action.rejected_reason.is_empty():
			push_error("演出施法：%s 被拒（%s）" % [str(skill_id), action.rejected_reason])
			Reject.warn("演出", "施法被拒：%s" % action.rejected_reason, str(skill_id))
			return false
		# 控制类技能按命中率结算（115% - WILL）。演出要「三名纵火者都被控制」的画面，
		# 所以没控住的就再唱一次（最多 3 次），否则后面的自杀会少死几个、画面崩掉。
		if not is_control:
			return true
		var uncontrolled: int = 0
		for raw: Variant in targets:
			var unit: UnitState = raw as UnitState
			if unit != null and unit.is_active() and not unit.is_controlled():
				uncontrolled += 1
		if uncontrolled == 0:
			return true
		if attempts >= 3:
			push_error("演出施法：%s 重试 %d 次仍有 %d 个目标未被控制" % [str(skill_id), attempts, uncontrolled])
			return false
		actor.set_ap(2)
		var retry_targets: Array = []
		for raw: Variant in targets:
			var unit: UnitState = raw as UnitState
			if unit != null and unit.is_active() and not unit.is_controlled():
				retry_targets.append(unit)
		if retry_targets.is_empty():
			return true
		var servant_retry: HediffDefinition = scenario.hediff_lookup.call("control_servant") as HediffDefinition
		var crown_retry: HediffDefinition = scenario.hediff_lookup.call("control_crown") as HediffDefinition
		action = ControlAction.new(actor, retry_targets, balance, session.rng, servant_retry, crown_retry,
			session.event_sink())
	return true

## 演出：显示/收起撤退区域（红色发光框线），并在屏幕边缘给绿色三角指引。
func show_exit_region(cells: Array[Vector2i], on: bool = true) -> void:
	if board_view == null:
		return
	if on:
		board_view.set_exit_region(cells)
		if story_host != null and story_host.port != null and not cells.is_empty():
			story_host.port.show_beacon(_region_center(cells), true)
	else:
		board_view.clear_exit_region()
		if story_host != null and story_host.port != null:
			story_host.port.show_beacon(Vector2i(-1, -1), false)


func exit_region_cells() -> Array[Vector2i]:
	return board_view.exit_region_cells() if board_view != null else ([] as Array[Vector2i])


func _region_center(cells: Array[Vector2i]) -> Vector2i:
	var total: Vector2i = Vector2i.ZERO
	for cell: Vector2i in cells:
		total += cell
	return Vector2i(total.x / cells.size(), total.y / cells.size())


## 演出：给定单位里，有没有人站在给定格子上（"走进框线之后"的判定）。
func any_unit_on_cells(unit_ids: Array, cells: Array) -> bool:
	if scenario == null or grid == null:
		return false
	var wanted: Dictionary = {}
	for raw: Variant in unit_ids:
		wanted[int(raw)] = true
	# 空列表 = "任意我方单位"（剧本不该硬编码动态分配的 unit_id）
	if wanted.is_empty() and scenario != null:
		for unit: UnitState in scenario.units:
			if unit.side == UnitState.Side.PLAYER and unit.is_active():
				wanted[unit.unit_id] = true
	var region: Dictionary = {}
	for raw: Variant in cells:
		if raw is Array and (raw as Array).size() == 2:
			region[Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))] = true
	for unit_id: Variant in wanted.keys():
		if region.has(grid.get_cell_of(int(unit_id))):
			return true
	return false


## 剧本跳过某波：把该波还活着的敌人撤场（不留尸、不计击杀），再标记为已清空。
## 这样后续波（trigger=wave_cleared）仍会正常刷新 —— 跳过战斗章节不再是死结。
func _on_story_wave_force_clear(wave_id: int) -> void:
	if wave_spawner == null or story_port == null:
		push_error("BattleScene: 跳过波次缺少 wave_spawner / story_port（wave=%d）" % wave_id)
		return
	print("[跳过波次] wave=%d 撤场 id=%s" % [wave_id, str(wave_spawner.unit_ids_of(wave_id))])
	for raw: Variant in wave_spawner.unit_ids_of(wave_id):
		var unit: UnitState = scenario.unit_by_id(int(raw)) if scenario != null else null
		if unit == null or unit.is_dead() or unit.is_gone():
			continue
		story_port.remove_unit(int(raw))
	wave_spawner.mark_cleared(wave_id)
	_refresh_turn_order_bar()
	_refresh_wave_hud()


## 演出编排：把剧本给的「原语序列」交给 CinematicRunner 顺序执行（异步，不阻塞主线程）。
## 完成标志 cine_<id>_done 由引擎自己写；剧本用 wait type=flag 等它。
func _run_cinematic(sequence_id: String, steps: Array) -> void:
	var runner: CinematicRunner = CinematicRunner.new()
	runner.setup(self, grid, scenario, _unit_views, pathfinder, story_host.port,
		story_host.adapter, Callable(unit_views, "sync_positions"))
	_running_cinematic = runner
	await runner.run(sequence_id, steps)
	if _running_cinematic == runner:
		_running_cinematic = null


## 章节被跳过/重试：取消演出、解锁输入、收起撤退区域。
## 不做这三件事的话，玩家会卡在「演出中不能操作」——比演出没播完严重得多。
func abort_cinematic() -> void:
	if _running_cinematic != null:
		_running_cinematic.cancel()
		_running_cinematic = null
	set_input_locked(false)
	show_exit_region([] as Array[Vector2i], false)


## 演出开关：上锁时清掉选中/范围、收起技能栏，并给出可见提示（禁止静默失败）。
func set_input_locked(value: bool) -> void:
	if input_locked == value:
		return
	input_locked = value
	if hud.skill_bar != null:
		hud.skill_bar.visible = not value
	if value:
		selection.clear()
		move_range = null
		if board_view != null:
			# 清掉棋盘上的所有玩家侧提示（范围/瞄准/技能方向都在 clear_all 里）
			board_view.clear_all()
		hud.set_hud("演出中：现在只能看着")
	else:
		# 解锁后必须把「轮到你了」的状态还回去：选中 + 行棋范围 + 技能栏
		# （只把布尔翻回来是不够的 —— 清掉的选中不会自己回来，玩家会发现点不动）
		var actor: UnitState = session.current_unit() if session != null else null
		if actor != null and actor.side == UnitState.Side.PLAYER and not session.is_over():
			_begin_player_turn(actor)
		else:
			_refresh_skill_bar(actor)
		hud.set_hud("轮到你了")


func _on_click(cell: Vector2i) -> void: intents.on_click(cell)


func _on_skill_pressed(id: StringName) -> void: intents.on_skill_pressed(id)


func _request_end_turn() -> void: intents.request_end_turn()


func _on_undo_pressed() -> void: undo.on_undo_pressed()


func can_undo() -> bool: return undo.can_undo()


func undo_blocked_reason() -> String: return undo.undo_blocked_reason()


func _try_undo() -> void: undo.try_undo()
func _refresh_undo_button() -> void: hud.refresh_undo_button(can_undo(), undo_blocked_reason())


# ---------------------------------------------------------------- 推进（表现层驱动）

## 推进循环是否正在跑（测试需要等它停下来，避免手动调表现层的用例被插队）。
## **界面当前正在等输入的那个单位**（-1 = 没有在等）。
## 玩家点「结束回合」时绑定到它，而不是 session.current_unit()：
## 过渡动画期间逻辑可能已经切到下一个单位了，但画面上玩家看到的还是这个单位。
var input_unit_id: int = -1
## 推进的唯一入口（A-43）：谁想推进都只调 scene._advance_until_player_turn()，它转给 driver.kick()
var driver: BattleDriver = null
## 只读镜像：推进是否正在跑（UI / 测试读取；**不再可写**，写请用 driver.force_busy_for_test）
var advance_busy: bool:
	get:
		return driver != null and driver.is_running()
## 进场是否自动开跑推进循环。测试要「手动驱动表现层」时置 false，
## 否则场景自己的推进会插进来，污染展示顺序（踩过一次）。
var auto_advance: bool = true


## 一直推进到「轮到某个我方单位且等输入」为止。
## 实现在 battle_presenter.gd（TECH-01）：**全项目唯一集中 await 的地方**（A-05）。
func _advance_until_player_turn() -> void: await driver.kick_and_wait()


## 事件播放 / 开火时间轴 / 我方回合开始：全部在 battle_presenter.gd。
func _play_events() -> void: await presenter.play_events()


func _present_player_shot(target: UnitState, preview: AttackPreview = null) -> void: await presenter.present_player_shot(target, preview)


## 点选单位后按过主/副武器开火：告诉剧本「已进入目标选择」（只上报，不反向驱动 UI）。
func _on_aim_armed(unit_id: int, slot: String) -> void:
	if story_adapter != null:
		story_adapter.note_aim_armed(unit_id, slot)


## 对话期间 StoryView 把右键/滚轮转给相机；只消费相机真正处理了的事件。
func _on_story_camera_input(event: InputEvent) -> void:
	if camera_controller != null and camera_controller.handle_input(event):
		get_viewport().set_input_as_handled()


func _present_enemy_shot() -> void: await presenter.present_enemy_shot()


func _finish_enemy_shot(hit: bool) -> void: presenter.finish_enemy_shot(hit)


func _frame_initial_camera() -> void:
	if camera_controller == null or grid == null:
		return
	var player_cells: Array[Vector2i] = []
	if scenario != null:
		for unit: UnitState in scenario.units:
			if unit.side == UnitState.Side.PLAYER and grid.has_unit(unit.unit_id):
				player_cells.append(grid.get_cell_of(unit.unit_id))
	if player_cells.size() >= 2:
		camera_controller.focus_on_cells(player_cells)
		_initial_camera_framed = true


func _begin_player_turn(actor: UnitState) -> void:
	if intents != null:
		intents.reset_clicked_actor()
	presenter.begin_player_turn(actor)
	if camera_controller != null and grid != null:
		if not _first_player_turn_started:
			# 第一次我方回合：开场双人取景后，平滑移到当前操作单位
			_first_player_turn_started = true
			if not _initial_camera_framed:
				_frame_initial_camera()
		camera_controller.focus_on_smooth(grid.get_cell_of(actor.unit_id))


## 表现步骤日志（诊断/测试用）：验证「准星 → 虚线 → 飘字」的时间轴顺序。
## 日志数组住在场景上（测试读 scene.presentation_log），所以这个 helper 留在场景。
func _log_step(step: String) -> void:
	presentation_log.append(step)
	if presentation_log.size() > 32:
		presentation_log.remove_at(0)


# ---------------------------------------------------------------- 瞄准线（转发到棋盘反馈组件）

## 当前选中局面下的开火预判（锁定敌人时才有）。
func _preview_for_selection() -> AttackPreview: return board.preview_for_selection()


func aim_line_origin(preview: AttackPreview, attacker_cell: Vector2i) -> Vector2i: return board.aim_line_origin(preview, attacker_cell)


func aim_line_target(preview: AttackPreview, defender_cell: Vector2i) -> Vector2i: return board.aim_line_target(preview, defender_cell)


# ---------------------------------------------------------------- 视图

## 以下「视图层」方法都是**转发**：实现在 battle_unit_views.gd（TECH-01）。
## 保留同名方法是为了让内部调用与场景级测试继续走同一个入口。
func _spawn_unit_views() -> void: unit_views.spawn_all(scenario)


func _remove_gone_unit(unit_id: int) -> void: unit_views.remove_gone(unit_id)


func _spawn_retreat_marker(cell: Vector2i) -> void: unit_views.spawn_marker(cell)


## 该格是否有撤退标记（测试用）。
func has_retreat_marker_at(cell: Vector2i) -> bool: return unit_views.has_marker_at(cell)


func retreat_marker_count() -> int: return unit_views.marker_count()


func _remove_retreat_marker_at(cell: Vector2i) -> void: unit_views.remove_marker_at(cell)


func _sync_gone_units() -> void: unit_views.sync_gone(scenario)


## 位置同步 / 单视图走位：实现在 battle_unit_views.gd（会 await 补间，调用方必须 await）。
func _sync_unit_positions() -> void: await unit_views.sync_positions()


## 关卡内 ESC 菜单：懒创建（测试场景也要有，所以不塞进某个特定构建函数）
func _ensure_pause_menu() -> void:
	var pause_layer: CanvasLayer = get_node_or_null("PauseLayer") as CanvasLayer
	if pause_layer == null:
		pause_layer = CanvasLayer.new()
		pause_layer.name = "PauseLayer"
		# 60 曾被故事层/底部条盖住（用户 2026-12-06 截图：对话框压住保存面板）：直接拉到最上面
		pause_layer.layer = 1000
		add_child(pause_layer)
	if _pause_menu == null or not is_instance_valid(_pause_menu):
		_pause_menu = PauseMenuClass.new()
		_pause_menu.name = "PauseMenu"
		pause_layer.add_child(_pause_menu)
		_pause_menu.resume_requested.connect(resume_from_pause)
		_pause_menu.save_requested.connect(open_save_picker)
		_pause_menu.action_requested.connect(_on_pause_action)
	if _slot_picker == null or not is_instance_valid(_slot_picker):
		_slot_picker = SaveSlotPickerClass.new()
		_slot_picker.name = "SaveSlotPicker"
		pause_layer.add_child(_slot_picker)
		_slot_picker.slot_chosen.connect(_on_save_slot_chosen)
		_slot_picker.cancelled.connect(close_save_picker)


func is_paused_menu_open() -> bool:
	return _pause_menu != null and _pause_menu.visible


func is_save_picker_open() -> bool:
	return _slot_picker != null and _slot_picker.visible


## 打开 ESC 菜单（暂停整棵树）
func open_pause_menu() -> void:
	_ensure_pause_menu()
	_pause_menu.visible = true
	_slot_picker.visible = false
	get_tree().paused = true


## 关闭菜单，回到战斗
func resume_from_pause() -> void:
	if _slot_picker != null and _slot_picker.visible:
		_slot_picker.visible = false
	if _pause_menu != null:
		_pause_menu.visible = false
	get_tree().paused = false


## 保存：选槽位
func open_save_picker() -> void:
	_ensure_pause_menu()
	var service: Node = _save_service()
	if service == null:
		return
	_slot_picker.open(service.store, "")
	_pause_menu.visible = false


func close_save_picker() -> void:
	if _slot_picker != null:
		_slot_picker.visible = false
	if _pause_menu != null:
		_pause_menu.visible = true


## 当前局面 -> 存档快照（保存用；没有在战斗就返回空）
func build_save_snapshot() -> Dictionary:
	if session == null or scenario == null or grid == null:
		return {}
	return BattleSnapshot.capture(scenario, grid, wave_director, wave_spawner,
		_last_chapter, session)


func _on_save_slot_chosen(slot: int) -> void:
	var service: Node = _save_service()
	if service == null:
		Reject.warn("保存", "存档服务未启动", "")
		return
	var snapshot: Dictionary = build_save_snapshot()
	if snapshot.is_empty():
		Reject.warn("保存", "当前不在战斗中，没有可保存的局面", "")
		return
	# 存档必须知道「这是哪一关」：直接进战斗（没有经过选人页）时由战场补上
	if str(service.data.level_id).is_empty():
		service.data.level_id = level_id
		service.data.map_path = map_path
		if (service.data.party as Array).is_empty():
			for member: Variant in _pending_party:
				service.data.party.append((member as Dictionary).duplicate(true))
	var result: Dictionary = service.save_to_slot(slot, snapshot, _slot_picker.typed_name())
	if bool(result.get("ok", false)):
		_slot_picker.visible = false
		_pause_menu.visible = true
		_pause_menu.show_toast("已保存到存档 %02d" % slot)
	else:
		Reject.warn("保存", "写档失败：%s" % str(result.get("reason", "")), "")


func _on_pause_action(action_id: String) -> void:
	match action_id:
		"load_save":
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/ui/saves.tscn")
		"new_game":
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/ui/level_select.tscn")
		"settings":
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/ui/settings.tscn")
		"codex":
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/ui/codex.tscn")
		"quit":
			get_tree().paused = false
			get_tree().quit()
		_:
			Reject.warn("菜单", "关卡内菜单暂不支持该动作：%s" % action_id, "")


func _exit_tree() -> void:
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false


func _move_view(unit_id: int) -> void: await unit_views.move_view(unit_id)


func _refresh_view(unit_id: int) -> void: unit_views.refresh(unit_id)


## 可走范围 / 棋盘反馈：实现在 battle_board_presenter.gd（TECH-01），这里是转发。
func _recompute_move_range(unit: UnitState) -> void: move_range = board.recompute_move_range(unit)


func _sync_view() -> void:
	# board 是在 _ready 后段才建出来的；读档回填靶子视觉时 _ready 还没走到那一步，
	# 这里必须容忍为空（真机读档时踩到过：Nonexistent function 'sync_view' in base 'Nil'）
	if board == null:
		return
	board.sync_view(move_range)


func _cell_of_unit(unit_id: int) -> Vector2i: return unit_views.cell_of(unit_id)


## 以下 HUD 方法都是**转发**：装配与刷新实现在 battle_hud.gd（TECH-01）。
func _refresh_turn_order_bar() -> void: hud.refresh_turn_order_bar()


func _world_pos_of(unit_id: int) -> Vector2: return unit_views.world_pos(unit_id)
## 枪口世界坐标（UI-18：子弹必须从枪口出发，用户 2026-11-24 要求）
func _muzzle_pos_of(unit_id: int) -> Vector2: return unit_views.muzzle_pos(unit_id)


func _refresh_info_panel() -> void: hud.refresh_info_panel()


func _refresh_top_bar(actor: UnitState, slot: String = "main") -> void: hud.refresh_top_bar(actor, slot)


## 读档后的界面补齐：状态是**直接回填**的，没有任何 TURN_START / ROUND_START 事件会来刷 HUD。
## 用户 2026-12-06：从存档读取后发现头像没了、行动轴没了、大量内容缺失。
func _refresh_hud_for_restored_state() -> void:
	if hud == null or session == null or scenario == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER or actor.is_gone():
		# 存档可能停在敌方回合/剧本中：顶部信息栏与技能栏按**我方第一个可用单位**补齐，
		# 否则头像位（按单位配置取）和技能栏都会是空的
		actor = null
		for unit: UnitState in scenario.units:
			if unit.side == UnitState.Side.PLAYER and not unit.is_dead() and not unit.is_gone():
				actor = unit
				break
	_refresh_turn_order_bar()
	_refresh_top_bar(actor)
	if actor != null:
		_refresh_skill_bar(actor)
		selection.pick_unit(actor)
		_recompute_move_range(actor)
		_focus_camera_on_turn(actor)
	_refresh_info_panel()
	_refresh_wave_hud()
	_refresh_undo_button()
	hud.set_hud("读档：ROUND %d，轮到 u%d" % [session.round_number(), actor.unit_id if actor != null else -1])


## 进入战斗流程：由 BattlePresenter.begin_player_turn 调用（第一个我方回合）。
## 幂等 —— 每个我方回合都会进来，但只会触发一次；battle_flow_started 是留给后续剧本的挂点。
func _notify_flow_started() -> void:
	if _flow_started:
		return
	# 剧本关：进入战斗流程由剧本 battle_start 决定（教学期间不许刷第一波）
	if _story_flow_gate and not _story_flow_allowed:
		return
	_flow_started = true
	battle_flow_started.emit()
	if wave_spawner != null and session != null:
		wave_spawner.notify_flow_started(session.round_number())
		_refresh_wave_hud()


## 波次单位生成后刷新单位视图与棋盘
## 波次生成失败：控制台（Reject）+ HUD 双通道，波次不推进（A-39 / §11）



func _on_wave_failed(message: String) -> void:
	Reject.warn("波次", message)
	_set_hud("[波次] " + message)


## 波次 HUD：第 N / M 波 · 本波剩几个 · 全场剩几个（数据全部来自 director/spawner 的只读接口）
func _refresh_wave_hud() -> void:
	if hud == null or wave_director == null or session == null:
		return
	var current: int = wave_director.current_wave_id()
	var total: int = wave_director.waves.size()
	var in_wave: int = wave_spawner.alive_in_wave(current) if wave_spawner != null else 0
	var total_alive: int = 0
	for unit: UnitState in session.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead() and not unit.is_retreating():
			total_alive += 1
	hud.set_wave_info(current, total, in_wave, total_alive)


func _on_wave_units_changed() -> void:
	if session != null and wave_director != null:
		session.set_pending_spawns(wave_director.remaining_wave_count())
	_refresh_wave_hud()
	if unit_views != null and scenario != null:
		for unit: UnitState in scenario.units:
			unit_views.spawn_unit(unit)
	_sync_view()
	if hud != null and session != null:
		# 必须走带「门」信息的包装：直接调 hud.refresh_skill_bar(actor) 会把
		# door_adjacent 默认成 false，于是**刷波次之后开门按钮就消失了**
		# （真机 2026-12-05：u1 明明贴着 (48,44) 的闭门，door 槽却 visible=false）。
		_refresh_skill_bar(session.current_unit())


## 入场被动特效（薇斯纳【起飞】）：持续循环特效由 _sync_flying_effects 统一维护。
func play_spawn_effects() -> void:
	_sync_flying_effects()


## 飞行状态的特效必须“跟着人持续播放”，而不是放一次 0.75s 的帧动画。
## 数据来源：flying_on_spawn → vesna_takeoff；角色技能 effect=high_ground → 技能 id。
func _flying_effect_id(unit: UnitState) -> String:
	if unit == null:
		return ""
	if unit.has_passive("flying_on_spawn"):
		return "vesna_takeoff"
	if scenario != null:
		for skill: CharacterSkill in scenario.character_skills_of(unit.unit_id):
			if skill.effect == "high_ground":
				return str(skill.id)
	return ""


func _sync_flying_effects() -> void:
	if effect_layer == null or scenario == null or grid == null:
		return
	var alive: Dictionary = {}
	for unit: UnitState in scenario.units:
		if unit == null or not unit.is_flying() or not grid.has_unit(unit.unit_id):
			continue
		var effect_id: String = _flying_effect_id(unit)
		if effect_id.is_empty():
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		var node: Node = _flying_effects.get(unit.unit_id, null)
		if node == null or not is_instance_valid(node):
			node = effect_layer.play_loop(effect_id, cell)
			if node != null:
				_flying_effects[unit.unit_id] = node
		if node != null and is_instance_valid(node):
			# 用视图当前动画位置，不能直接用逻辑格中心：否则走位补间时
			# 特效会先跳到目的地，看起来“特效先动、人后动”。
			var visual: Vector2 = unit_views.visual_position(unit.unit_id) if unit_views != null else BoardInteraction.cell_center(cell)
			node.global_position = visual
			alive[unit.unit_id] = node
	for unit_id: int in _flying_effects.keys():
		if not alive.has(unit_id):
			effect_layer.stop_loop(_flying_effects[unit_id])
			_flying_effects.erase(unit_id)


## 冬之凯风：轮到薇斯纳时，若最近两次非等待行动包含冰+风友方 → +4 伤害（一次性）
func _maybe_apply_winter_wind() -> void:
	if session == null or session.is_over() or hediff_registry == null:
		return
	var round_no: int = session.turn_manager.round_number()
	if _winter_wind_round == round_no:
		return
	var actor: UnitState = session.current_unit()
	if actor == null or not actor.has_passive("winter_wind") or actor.has_hediff("vesna_winter_wind"):
		return
	if not WinterWind.should_activate(actor, session.turn_manager.recent_units()):
		return
	var definition: HediffDefinition = hediff_registry.get_definition("vesna_winter_wind")
	if definition == null:
		push_error("BattleScene: 缺少 Hediff 定义 vesna_winter_wind")
		return
	actor.apply_hediff(definition)
	_winter_wind_round = round_no
	if hud != null:
		hud.set_hud("冬之凯风：薇斯纳下一次攻击伤害 +4")


## 技能施放的表现入口（由意图层调用；只做播特效，不改战斗状态）
func play_skill_effect(skill_id: String, cell: Vector2i, direction: Vector2i = Vector2i.ZERO) -> void:
	# 飞行类技能由 _sync_flying_effects 维持循环，不再播一次性闪帧。
	if skill_id == "alyosha_high_ground" or skill_id == "vesna_takeoff":
		return
	if effect_layer != null:
		effect_layer.play(skill_id, cell, direction)
	# 表现层断言用：玩家真的在哪一格看到了这个技能特效（宿主的对话与技能栏无关）
	_log_step("skill_fx:%s@%s" % [skill_id, str(cell)])


func _process(delta: float) -> void:
	if session != null:
		# 任何死法都要留尸（战死 / 强杀 force_death / 剧本处决）：
		# 事件驱动的同步会漏掉「不经过事件」的死法，这里每帧幂等收口（内部按 unit_id 去重）
		session.sync_deaths()
	if corpse_view != null and session != null:
		corpse_view.sync_from(session.corpses)
	if unit_views != null and scenario != null:
		# 尸体不显示血条：不依赖事件刷新，每帧按状态收口（幂等）
		unit_views.sync_dead_views(scenario)
	_maybe_apply_winter_wind()
	_sync_flying_effects()
	_ensure_pause_menu()
	_track_chapter_snapshot()
	_maybe_autosave()
	_maybe_clear_saved_battle()
	_maybe_show_retry()
	_sync_story_destination()
	# 每帧对账（13 个单位的两次整数比较，成本可忽略）：走位一开始那一条计划当帧就消失，
	# 不会出现「虚线落在小人后面」的中间帧。
	_prune_misplaced_intents()
	_intent_ensure_tick += 1
	if _intent_ensure_tick % 30 == 0:
		_ensure_enemy_intents()
	if story_host != null:
		story_host.tick(delta)
	# 用户口径：有对话框时隐藏技能栏，没有对话框再显示
	if hud != null and story_view != null:
		hud.set_skill_bar_visible(not story_view.is_busy())
	# 波次推进：不在播放/推进中时检查「波次清空 / 回合触发」
	if wave_spawner != null and driver != null and not driver.is_running() and session != null:
		wave_spawner.tick(session.round_number())
		session.set_pending_spawns(wave_director.remaining_wave_count())
		_refresh_wave_hud()


## 剧情目标格：cell_reached 且落点是可站空地时，棋盘画红色发光圆角框线。
func _sync_story_destination() -> void:
	if board_view == null or grid == null:
		return
	var destination: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var wait: Dictionary = story_runner.current_wait() if story_runner != null else {}
	if str(wait.get("type", "")) == "cell_reached":
		var raw_cell: Variant = wait.get("cell", null)
		if raw_cell is Array and (raw_cell as Array).size() == 2:
			destination = Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1]))
			if not grid.is_inside(destination) or not grid.is_terrain_walkable(destination) 					or grid.get_occupant(destination) != -1:
				# 目标格被 NPC 占着（例如「走到沃雅妮莎身边」）时不画，避免误导
				destination = BoardInteraction.OUT_OF_BOUNDS
	board_view.set_destination(destination)


## ---------------------------------------------------------------- 失败重试（章节快照）

func _build_retry_ui() -> void:
	_retry_layer = CanvasLayer.new()
	_retry_layer.name = "RetryLayer"
	_retry_layer.layer = 30
	add_child(_retry_layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 120)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title: Label = Label.new()
	title.text = "战斗失败"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_retry_button = Button.new()
	_retry_button.text = "重试本章"
	_retry_button.custom_minimum_size = Vector2(200, 44)
	_retry_button.pressed.connect(_request_retry)
	column.add_child(_retry_button)
	_retry_layer.add_child(panel)
	_retry_layer.visible = false


func _track_chapter_snapshot() -> void:
	if story_runner == null or story_host == null or not story_host.active or session == null:
		return
	var chapter: String = story_runner.current_chapter()
	if chapter.is_empty() or chapter == _last_chapter:
		return
	_last_chapter = chapter
	# 延迟一拍：让本章开头的 spawn_unit/旁白先执行完，快照包含友军
	_capture_chapter_snapshot.call_deferred(chapter)


func _capture_chapter_snapshot(chapter: String) -> void:
	if session == null or session.is_over() or scenario == null or grid == null:
		return
	_chapter_snapshot = BattleSnapshot.capture(
		scenario, grid, wave_director, wave_spawner, chapter, session)


## 战斗自动存档：每 3 秒落一次盘（Save 内部还有 6 秒节流），玩家中途退出可以「继续战斗」。
## 只在真的在打（本回合系统已就绪、未分胜负）时存。
func _maybe_autosave() -> void:
	# headless（测试进程）不自动存档：避免污染玩家档位，也避免测试里每 3 秒拼一次快照
	if OS.has_feature("headless"):
		return
	var service: Node = _save_service()
	if service == null:
		return
	_autosave_tick += 1
	if _autosave_tick % 180 != 0:
		return
	if session == null or scenario == null or grid == null:
		return
	if session.is_over() or not story_host_active():
		return
	var snapshot: Dictionary = BattleSnapshot.capture(
		scenario, grid, wave_director, wave_spawner, _last_chapter, session)
	if snapshot.is_empty():
		return
	var result: Dictionary = service.autosave_battle(snapshot)
	if not bool(result.get("ok", true)):
		push_warning("BattleScene: 自动存档失败：%s" % str(result.get("reason", "")))


## 胜利：清掉存档里的战斗快照（再进来就是打完的关卡，而不是回到一半）
func _maybe_clear_saved_battle() -> void:
	if OS.has_feature("headless") or _victory_saved or session == null:
		return
	var service: Node = _save_service()
	if service == null:
		return
	if not session.is_over() or session.over_text() != "victory":
		return
	_victory_saved = true
	service.clear_battle()


## 取存档服务（Autoload Save）。用路径取而不是全局标识符：
## 全局标识符要求编译期就能解析 autoload，headless 脚本模式下会报 "Identifier not found"。
func _save_service() -> Node:
	return get_node_or_null("/root/Save")


## 剧本是否在推进（战斗阶段的判定条件之一）
func story_host_active() -> bool:
	return story_host != null and story_host.active


func _maybe_show_retry() -> void:
	if _retry_layer == null:
		return
	var defeat: bool = session != null and session.is_over() and session.over_text() == "defeat"
	_retry_layer.visible = defeat and not _chapter_snapshot.is_empty()


func _request_retry() -> void:
	if _chapter_snapshot.is_empty():
		Reject.warn("重试", "本章没有可用快照", "")
		return
	BattleScene.retry_snapshot = _chapter_snapshot.duplicate(true)
	BattleScene.retry_chapter = str(_chapter_snapshot.get("chapter", ""))
	BattleScene.retry_level = level_id
	get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


## 重试回填后：把「快照里已经打掉」的靶子贴图再擦一次（场景是新建的，贴图已恢复）
func _restore_target_visuals() -> void:
	if target_presenter == null or scenario == null or scenario.targets == null:
		return
	var remaining: Dictionary = {}
	for cell: Vector2i in scenario.targets.cells():
		remaining[cell] = true
	for entry: Dictionary in (_level_meta.get("props", []) as Array):
		if not str(entry.get("item", "")).contains("target"):
			continue
		var cell: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		if not remaining.has(cell):
			target_presenter.on_destroyed(cell)


func _refresh_skill_bar(actor: UnitState) -> void:
	var door_cell: Vector2i = DoorAction.adjacent_door(grid, actor.unit_id) if (actor != null and grid != null) else Vector2i(-1, -1)
	var has_door: bool = door_cell.x >= 0
	hud.refresh_skill_bar(actor, has_door, has_door and grid.is_door_open(door_cell))


func _set_peek_arrow(preview: AttackPreview) -> void: board.set_peek_arrow(preview)


## 统一的「取消选中」入口：选中 / 范围 / **探身箭头** 一起清。
## 之前各调用点各写一遍，漏了箭头 —— 用户 2026-11-21 报「开火后箭头不消失」就是这个。
func _clear_selection() -> void:
	selection.clear()
	move_range = null
	_set_peek_arrow(null)
	_set_selection_marker(BoardInteraction.OUT_OF_BOUNDS)
	_refresh_info_panel()
	_sync_view()


func _set_hud(text: String) -> void: hud.set_hud(text)


## 把 BattleHud 建出来的部件挂回场景字段：场景级测试会直接读 scene.hero_portrait / skill_bar 等，
## 所以这些引用**仍然公开在场景上**（单一来源仍是 hud 对象，这里只是别名）。
func _adopt_hud() -> void:
	hud.board_view = board_view
	if hud.cover_button != null:
		hud.cover_toggle_pressed.connect(_toggle_cover_overlay)
	hero_portrait = hud.hero_portrait
	vitals_bars = hud.vitals_bars
	top_bar = hud.top_bar
	info_panel = hud.info_panel
	turn_order_bar = hud.turn_order_bar
	turn_banner = hud.turn_banner
	skill_bar = hud.skill_bar
	undo_button = hud.undo_button
	fx = hud.fx


## 开/关掩体边界：数据只在打开时从 GridState 现读，显示层不改变逻辑状态。
func _toggle_cover_overlay() -> void:
	if board_view == null or grid == null:
		return
	var next: bool = not board_view.is_cover_visible()
	if next:
		var half: Array[Vector2i] = []
		var full: Array[Vector2i] = []
		var size: Vector2i = grid.get_grid_size()
		for y: int in size.y:
			for x: int in size.x:
				var cell: Vector2i = Vector2i(x, y)
				var kind: int = grid.get_cell_kind(cell)
				if kind == CellKind.Type.PASSABLE_COVER:
					half.append(cell)
				elif kind == CellKind.Type.IMPASSABLE_COVER:
					full.append(cell)
		board_view.set_cover_cells(half, full)
	board_view.set_cover_visible(next)
	if hud != null:
		hud.set_cover_checked(next)


func _bind(label: String, path: NodePath, missing: Array[String]) -> Node:
	var node: Node = get_node_or_null(path)
	if node == null:
		missing.append("%s(%s)" % [label, str(path)])
	_nodes[label] = node
	return node