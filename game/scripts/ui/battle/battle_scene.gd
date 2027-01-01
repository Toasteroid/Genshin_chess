class_name BattleScene
extends Node2D

const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const StoryBeaconClass = preload("res://scripts/ui/battle/story_beacon.gd")
const StoryEscortClass = preload("res://scripts/ui/battle/story_escort_controller.gd")
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")
const EnemyIntentPresenterClass = preload("res://scripts/ui/battle/enemy_intent_presenter.gd")
const EnemyIntentDetailPanelClass = preload("res://scripts/ui/battle/enemy_intent_detail_panel.gd")
const AiDebugLogPanelClass = preload("res://scripts/ui/battle/ai_debug_log_panel.gd")
const InspectModeClass = preload("res://scripts/ui/battle/battle_inspect_mode.gd")
const BattleFxDirectorClass = preload("res://scripts/ui/battle/battle_fx_director.gd")
const BattleCameraDirectorClass = preload("res://scripts/ui/battle/battle_camera_director.gd")
const BattleWavePresenterClass = preload("res://scripts/ui/battle/battle_wave_presenter.gd")
const BattleRetryFlowClass = preload("res://scripts/ui/battle/battle_retry_flow.gd")
const BattleSaveCoordinatorClass = preload("res://scripts/ui/battle/battle_save_coordinator.gd")
const BattleCinematicControllerClass = preload("res://scripts/ui/battle/battle_cinematic_controller.gd")
const BattleStoryWiringClass = preload("res://scripts/ui/battle/battle_story_wiring.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const LEVEL_SELECT_SCENE: String = "res://scenes/ui/level_select.tscn"
const VolumeScopeClass = preload("res://scripts/systems/assembly/volume_scope.gd")
const AreaWarningLayerClass = preload("res://scripts/ui/battle/area_warning_layer.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const AiDashboardBridgeClass = preload("res://scripts/ui/battle/telemetry/ai_dashboard_bridge.gd")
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
## 一次「我方开火」从开始演出到行动提交完成，只允许一个（用户 2026-12-07 报「先后两枚子弹」）。
## 所有者：本场景（唯一写入点 begin_fire_presentation / end_fire_presentation）。
## 为什么不复用 input_locked：那是**剧本演出**的锁，所有者是 StoryActionPort；
## 开火演出是另一段生命周期，共用一份状态会出现「谁该解锁」的两份真相（AGENTS §14.1）。
## 手写 latch 必须能自愈：超过 FIRE_PRESENTATION_TIMEOUT_MS 仍未配对就强制复位（AGENTS §9.4）。
const FIRE_PRESENTATION_TIMEOUT_MS: int = 8000
var _fire_in_flight: bool = false
var _fire_started_ms: int = 0
## 正在跑的演出（章节重试/跳过时要取消它，并把输入锁与撤退区域收回来）

var terrain: TileMapLayer = null
var props_wall: TileMapLayer = null
var props_furniture: TileMapLayer = null
var props_plant: TileMapLayer = null
var board_view: BattleBoardView = null
## 大地图渲染层（MapRoot/MapView）；靶子被打掉时擦它的贴图
var map_view: MapView = null
## 最近一次装载的大地图数据（terrain_name_at 给脚底抹油等规则注入查询）。
var _map_data: MapData = null
## 剧本视频层（video 动作的唯一播放器实例；播完/跳过释放）。
var _story_video: StoryVideoPlayer = null
## 视频结束后保留的黑幕（防止 MV 结束到切选关之间闪回最后一张 CG；用户 2026-12-27 报障）。
var _video_cover: StoryVideoPlayer = null
## 黑幕兜底保留时长（秒）：正常路径场景切换会连同黑幕一起释放；无切场（测试）/未来视频后有剧情时到期释放。
const VIDEO_END_COVER_SECONDS: float = 2.0
## 靶子被打掉后的表现响应者（擦贴图/清家具标记）
var target_presenter: TargetPresenter = null
## 第六章作乱：打碎高价值物品的「你砸了什么」弹窗（表现层，非阻塞队列）
var riot_popup: RiotValuablePopup = null
## 技能特效层（Spine / 帧回退）
var effect_layer: SkillEffectLayer = null
## 冬之凯风：每回合最多判定一次
var _winter_wind_round: int = -1
## 剧本动作执行端口（spawn/move/remove/camera/scene_change）
var story_port: StoryActionPort = null
## BGM 播放器（表现层唯一所有者）：剧本 bgm 动作通过端口信号驱动它
var bgm_player: BgmPlayer = null
var unit_layer: Node2D = null
var hud_label: Label = null
var camera: Camera2D = null
## 失败重试「当前章节」：跨场景传递的快照/章节/关卡（同进程内 change_scene）
static var retry_snapshot: Dictionary = {}
static var retry_chapter: String = ""
static var retry_level: String = ""
## 本章开始时的快照（供失败重试）
## 关卡内 ESC 菜单（等同主页菜单 + 保存）与保存槽位选择
## 自动存档节拍（每 180 帧落一次盘）
## 胜利只清一次存档快照

var _level_meta: Dictionary = {}
## 撤离区格子（第二关救援；空 = 本关没有撤离区）
var extraction_cells: Array[Vector2i] = []
## 湖面金色遮罩（关卡 JSON 的 water_overlay 开关；null = 本关没有）
var water_overlay: WaterOverlay = null
## 延迟区域轰炸的预警层（只读 UnitState.area_strike()；无 pending 时什么都不画）
var area_warning = null
## 灵能漩涡层（剧本演出：决战开场传送前摇，用户 2026-12-31；挂在 MapRoot 下 z=4 在单位脚下）
var vortex_layer: PsionicVortexLayer = null
## 关卡目标档位（救援关；空 = 本关没有成绩结算，行为不变）
var objectives: Dictionary = {}
## 结束条件的唯一判据（关卡 JSON 的 clear 段 → LevelClearRule）
var _clear_rule: LevelClearRule = null
## 结算页（唯一一份；数据驱动）
var result_layer: BattleResultLayer = null
## 测试用：关掉"重玩/继续"的切场景动作（逻辑与信号照旧，只是不真的换场景）
var result_navigation_enabled: bool = true
## 剧本宣布通关（level_clear）后，是否真的切到选关。测试置 false，只断言"请求去哪"。
var level_exit_enabled: bool = true
## 通关后请求跳转的场景（测试断言用；空 = 还没通关）
var last_level_exit: String = ""
## 是否已经把通关写进战役进度（幂等，避免重复写档）
var level_cleared_recorded: bool = false
var _result_shown: bool = false
## 选人界面带来的本方四件套（config -> loadout）；场景装配后覆盖关卡默认
var _pending_party: Array = []
## 选中格 → 四角覆盖层。表现层调用；不改变选中状态本身。
func _set_selection_marker(cell: Vector2i) -> void:
	if selection_marker != null:
		selection_marker.set_cell(cell)


## ---------------- 镜头编排（模块：battle_camera_director.gd） ----------------
var camera_director: BattleCameraDirector = null


func _ensure_camera_director() -> BattleCameraDirector:
	if camera_director == null:
		camera_director = BattleCameraDirectorClass.new()
	camera_director.setup(camera_controller, grid, scenario, session,
		func() -> bool: return pacing_enabled,
		func(delay: float) -> void:
			await get_tree().create_timer(delay).timeout
			if not is_inside_tree():
				return)
	return camera_director


func note_turn_end_side(side: int) -> void:
	_ensure_camera_director().last_turn_end_side = side


func last_turn_end_side() -> int:
	return _ensure_camera_director().last_turn_end_side


## 下一个 TURN_START 的镜头延迟：上一手是我方 -> 1 秒，否则立即
func camera_delay_for_next_turn() -> float:
	return _ensure_camera_director().delay_for_next_turn()


## 回合开始：玩家/敌人统一平滑对焦到当前行动者（可按延迟延后）。
func _focus_camera_on_turn(actor: UnitState, delay: float = 0.0) -> void:
	_ensure_camera_director().focus_on_turn(actor, delay)


## 棋盘（只读；唯一所有者是这份 GridState 自己，A-17 / R-43）
var grid: GridState = null
var scenario: BattleScenario = null
var session: BattleSession = null
var pathfinder: BattlePathfinder = null
var ai_dashboard_bridge: Node = null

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
## 飘字层（一过性文字的唯一所有者；由 BattleHud 建在 FxLayer 下）
var float_text: FloatTextLayer = null
## UI-12-B：敌方开火前准星停留时间（秒）。玩家要求「先出准星，等 1 秒再结算」。
## 测试会把它置 0 让推进保持同步（便于断言），游戏里用 1.0。
var enemy_aim_seconds: float = 1.6
## 准星出现后，隔多久才拉出敌方瞄准虚线（剩下的时间两者一起停留）
var enemy_aim_line_delay: float = 0.5
## 我方开火前的表现时长与虚线延迟（与敌方同款）
var player_shot_seconds: float = 1.6
## T-106：逐发飘字之间的间隔（三连发依次跳出来）。pacing_enabled=false 时不等待。
var shot_popup_seconds: float = 0.12
## 维萨戈【颅具链枷】每段连接特效的完整循环时长（14 帧@16fps = 0.875s）：
## 每段播放完一个完整循环后再播下一段；pacing_enabled=false 时不等待。
var flail_segment_fx_seconds: float = 0.875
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
## 查看单位模式（只读）控制器：状态唯一所有者；BattleHud / BattleIntents 只通过场景转发
var inspect_mode = null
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
## 本局的章节作用域（DEVELOPMENT.md §7.2；null = 尚未建立/测试场景）
var volume_scope = null
## 测试注入：覆盖「某个 id 属于哪一卷」（生产恒为空，走 ContentRegistry 真实归属）。
## 用于在真实场景里证明「引用链越界 → 拒绝开战」这条入口真的会生效。
var volume_owners_override: Dictionary = {}
## 开战前守卫拒绝时置位（缺归属/跨卷/内容错误）：场景**没有**可用战斗，调用方必须看它而不是干等
var startup_rejected: bool = false
var startup_reject_reason: String = ""


## 大地图：数据 → GridState（逻辑）+ MapView（表现）。失败返回 null 并 push_error。
func _build_bigmap_grid() -> GridState:
	var map_data: MapData = ContentRegistryClass.load_map_data(map_path)
	if map_data == null or not map_data.is_clean():
		push_error("BattleScene: 地图数据有误 %s" % map_path)
		return null
	_map_data = map_data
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
	_ensure_water_overlay(map_data)
	var grid: GridState = MapLoader.load_grid(map_data)
	if grid != null:
		view.bind_door_grid(grid)
		# 全身掩体被打碎（第六章【破坏打击】）：逻辑所有者发信号，MapView 只擦贴图
		grid.cover_destroyed.connect(view.erase_cover_at)
	return grid


## 湖面金色遮罩（vol2 的「金血」）：数据开关在关卡 JSON 的 water_overlay。
## 做成独立节点：流动在 shader 里（TIME 驱动），运行期不重绘任何格子。
func _ensure_water_overlay(map_data: MapData) -> void:
	if water_overlay != null and is_instance_valid(water_overlay):
		return
	if map_data == null or scenario_path.is_empty():
		return
	var level: Dictionary = ConfigLoader.read_json(scenario_path)
	var overlay: WaterOverlay = WaterOverlay.new()
	overlay.name = "WaterOverlay"
	var host: Node2D = get_node_or_null(^"MapRoot") as Node2D
	if host == null:
		push_error("BattleScene: 缺少 MapRoot，湖面遮罩挂不上去")
		overlay.queue_free()
		return
	host.add_child(overlay)
	overlay.setup(map_data, level)
	if not overlay.is_enabled():
		overlay.queue_free()
		return
	water_overlay = overlay


## 章节作用域体检：关卡必须声明 volume，且引用的单位/武器只能来自本卷 + shared。
## 返回 false = 拒绝开战（控制台 + HUD + Reject 三通道，AGENTS §11）。
func _check_volume_scope() -> bool:
	if scenario_path.is_empty() or not FileAccess.file_exists(scenario_path):
		return true   # 测试场景/内置图层：没有关卡文件，不参与章节隔离
	var level_data: Dictionary = ConfigLoader.read_json(scenario_path)
	volume_scope = VolumeScopeClass.new()
	volume_scope.owners_override = volume_owners_override.duplicate(true)
	volume_scope.setup(str(level_data.get("volume", "")))
	volume_scope.check_level(level_data)
	# 边界②（2026-12-07）：第一层之后继续走引用链（单位→技能/装备/反应/AI→Hediff），
	# 否则「vol1 关卡带一个 shared 单位、但那个单位挂了 vol2 私有技能」在运行期看不出来。
	volume_scope.check_content_chain(level_data)
	if volume_scope.violations.is_empty():
		set_meta("volume", volume_scope.volume)
		return true
	for violation: Dictionary in volume_scope.violations:
		push_error("BattleScene 章节隔离：" + str(violation.get("detail", "")))
	var first: String = str(volume_scope.violations[0].get("detail", ""))
	startup_rejected = true
	startup_reject_reason = first
	RejectClass.warn("章节隔离", "拒绝开战", first)
	if hud != null:
		hud.set_hud("拒绝开战：" + first)
	return false


## 当前关卡所属角色线（campaign.json 节点 line）；找不到/未登记回落 vodyanitsa。
func _glass_line_for_level(id: String) -> String:
	if id.is_empty():
		return BattleStyleClass.GLASS_DEFAULT_LINE
	var data: Variant = ConfigLoader.read_json("res://data/campaign/campaign.json")
	if not (data is Dictionary):
		return BattleStyleClass.GLASS_DEFAULT_LINE
	for node: Variant in ((data as Dictionary).get("nodes", []) as Array):
		if not (node is Dictionary):
			continue
		if str((node as Dictionary).get("id", "")) != id:
			continue
		var line: String = str((node as Dictionary).get("line", ""))
		if BattleStyleClass.GLASS_LINE_ORDER.has(line):
			return line
		break
	return BattleStyleClass.GLASS_DEFAULT_LINE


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
	# 2026-12-27 深色玻璃按角色线换色：旧三关均属 vodyanitsa（夜渊霜蓝）；薇斯纳/奥黛塔线素材已储备，节点出现即自动切换。
	BattleStyleClass.set_glass_line(_glass_line_for_level(level_id))
	# 进关卡 = 音乐重置（用户 2026-12-06 报障：首页 BGM 延续到关卡里，关卡曲不播）。
	# 开局 CG 必须静音；具体曲目由剧本的 bgm 动作（CG 结束后）决定。
	_ensure_bgm_player()
	if bgm_player != null:
		bgm_player.stop()
	var missing: Array[String] = []
	terrain = _bind("Terrain", terrain_path, missing) as TileMapLayer
	# P0 高清回填（2026-12-31 第一批）：内置 Terrain 若含 256 LOD，整层切到 tile_size=256、
	# 图层 scale=0.125（世界坐标仍 32/格）；逻辑占地由 asset_declarations 的 ground=single 保证 1×1。
	if terrain != null:
		MapHdLod.adapt_layer(terrain)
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

	# 章节隔离守卫（DEVELOPMENT.md §7.2 第 3 道防线）：缺归属 / 跨卷引用 → 拒绝开战，不静默跳过单位。
	if not _check_volume_scope():
		return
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
	if scenario != null:
		scenario.volume_scope = volume_scope
	if scenario == null or scenario.has_errors():
		push_error("BattleScene: 部队装配失败 %s" % str(scenario.errors if scenario != null else "null"))
		return
	scenario.hediff_lookup = Callable(hediff_registry, "get_definition")
	if _map_data != null:
		scenario.terrain_lookup = Callable(_map_data, "terrain_name_at")
	# 选人界面的主/副/护甲/小道具覆盖（关卡默认只提供基础）
	for member_raw: Dictionary in _pending_party:
		# 开发者模式关闭时：旧存档/旧请求里的开发者专属装备回退为默认装备（留痕，不静默）
		var member: Dictionary = _sanitize_dev_loadout(member_raw)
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
	objectives = MissionObjectives.from_level(level_meta)
	# 结束条件的唯一判据：关卡 JSON 的 clear 段（歼灭 / 营救 / 防御 / 生存）
	_clear_rule = LevelClearRule.from_level(level_meta)
	if not _clear_rule.is_valid():
		for message: String in _clear_rule.errors:
			push_error("BattleScene: 结束条件无效：" + message)
	# 剧本待机单位在 BattleScenario 装配期就标好了（core 一份实现，工具/测试同路径）
	# 失败重试：先回填单位状态/站位/靶子（波次在波次系统装配后回填）
	if not retry_data.is_empty():
		var snapshot_errors: Array[String] = BattleSnapshot.apply(
			retry_data, scenario, grid, null, null, Callable(hediff_registry, "get_definition"))
		for message: String in snapshot_errors:
			# 快照可能来自稍旧的版本/半截状态：回填失败要能看到，但不该把游戏卡在报错断点上
			push_warning("BattleScene: 重试快照回填失败：%s" % message)
	session = scenario.make_session()
	# 结束条件交给会话（唯一判据；场景/剧本不再自己判「什么时候算赢」）
	if session != null:
		session.set_clear(_clear_rule)
	# 第二关救援：撤离区常驻高亮（巡逻驱动在 make_session 里建好了）+ 目标栏计数。
	_show_extraction_region()
	_ensure_result_layer()
	_refresh_rescue_progress()
	# 读档继续：make_session 会 begin_round（重刷 AP/重建行动轴），
	# 必须在它之后把「存档时打到哪」写回去，否则读档回来所有人 AP 满格
	if not retry_data.is_empty():
		var turn_errors: Array[String] = BattleSnapshot.restore_turn_state(retry_data, scenario, session)
		for message: String in turn_errors:
			push_error("BattleScene: 读档回填回合态失败：" + message)
	pathfinder = scenario.make_pathfinder()
	_setup_ai_dashboard_bridge()
	# 延迟区域轰炸的预警层（燃烧羽翼等）：只读各单位的 area_strike()，每帧自动对比 pending 状态
	area_warning = AreaWarningLayerClass.new()
	area_warning.name = "AreaWarningLayer"
	var map_root_node: Node2D = get_node_or_null(^"MapRoot") as Node2D
	if map_root_node != null:
		map_root_node.add_child(area_warning)
		area_warning.z_index = 3
	else:
		push_error("BattleScene: 缺少 MapRoot，区域预警层挂不上去")
		add_child(area_warning)
	area_warning.setup(scenario.units)
	# 剧本表现层：灵能漩涡（在 MapRoot 下 z=4，区域预警 z=3 之上、单位层 z=7 之下 → 贴在小人脚下）
	vortex_layer = PsionicVortexLayer.new()
	vortex_layer.name = "PsionicVortexLayer"
	if map_root_node != null:
		map_root_node.add_child(vortex_layer)
		vortex_layer.z_index = 4
	else:
		add_child(vortex_layer)
		vortex_layer.z_index = 4
	# 技能特效层：表现层自己读 data/skill_effects.json（逻辑层不感知）
	effect_layer = SkillEffectLayer.new()
	effect_layer.name = "SkillEffectLayer"
	add_child(effect_layer)
	effect_layer.z_index = 10
	# 入场特效：薇斯纳【起飞】等（被动入场时播一次）
	play_spawn_effects.call_deferred()
	# 2026-12-27 目标轮 5：旧 CorpseView 表现层（暗块+红叉）退役 —— 阵亡叉已由 UnitView 直接画在小人身上，
	# 再叠一层会在尸体脚下多出一个叉/黑块（用户报障「下面的那个叉是多的，旧代码/资源残留」）。
	# 尸体逻辑数据仍在 session.corpses（枭首/与海为敌/敌军走位等规则照旧）。
	# 靶子被打掉：表现层单独一个响应者（TargetPresenter），场景只接线
	target_presenter = TargetPresenter.new()
	target_presenter.setup(map_view, grid, Callable(self, "_sync_view"))
	if scenario.targets != null:
		scenario.targets.destroyed.connect(target_presenter.on_destroyed)
		scenario.targets.added.connect(target_presenter.on_spawned)
	# 训练靶子按剧本逐章生成：初始只显示当前 TargetState 里的靶子，其余道具贴图先隐藏。
	_sync_target_visuals()
	# 第六章作乱：高价值物品弹窗（文案池+图片池；固定 seed 仅用于表现层随机，不影响战斗 RNG）
	riot_popup = RiotValuablePopup.new()
	riot_popup.setup(self, int(level_meta.get("seed", 20270101)))
	if not riot_popup.errors.is_empty():
		push_error("BattleScene: 高价值物品弹窗初始化有错误：%s" % str(riot_popup.errors))
	# ②.5 波次：关卡 JSON 的 waves → WaveDirector（纯状态机）→ WaveSpawner（装配/找格/登记）
	#   这里只放 trigger=start 的波；trigger=flow_start 要等第一个我方回合（见 _notify_flow_started）
	var level_data: Dictionary = level_meta
	var level_waves: Array = level_data.get("waves", []) if level_data.get("waves", []) is Array else []
	if not level_waves.is_empty():
		wave_director = WaveDirector.new()
		if wave_director.setup_from_waves(level_waves):
			# region_entered 波次的位置查询：与剧本 region_entered 共用同一个实现（任意我方单位 / 指定单位）
			wave_director.region_probe = Callable(self, "any_unit_on_cells")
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
		story_host.port.scripted_shots_requested.connect(_on_story_scripted_shots)
		story_host.port.video_requested.connect(_on_story_video)
		story_host.port.units_teleported.connect(_on_story_units_teleported)
	intents.on_reloaded = Callable(self, "_on_reloaded")
	_sync_view()
	# 读档是从暂停菜单跳过来的（ESC -> 读取存档）：树还停着的话，推进链整条冻住，
	# 界面就只剩「半边」—— 用户 2026-12-06 报障：头像/行动轴/大量内容全没了。
	# 暂停状态的**唯一所有者是 BattleSaveCoordinator**：场景不直接写 SceneTree.paused，
	# 而是请协调器「保证未暂停」（它内部统一处理 + 留日志）。
	_ensure_save_coordinator().force_resume("读档进入战场")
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
		if vortex_layer != null:
			story_port.bind_story_fx(vortex_layer)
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
	# 2026-12-31 全屏 AI 日志：打开期间拦截所有战斗输入（不暂停战斗），ESC 关闭并返回战场。
	if ai_debug_panel != null and ai_debug_panel.visible:
		if event.is_action_pressed("ui_cancel"):
			ai_debug_panel.close_panel()
		get_viewport().set_input_as_handled()
		return
	# 查看单位模式：Esc 先退出查看模式（不打开暂停菜单）
	if is_inspect_mode_active() and event.is_action_pressed("ui_cancel"):
		inspect_mode.exit()
		get_viewport().set_input_as_handled()
		return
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
	# 2026-12-31：敌人血条右侧三角按钮（正常/查看模式都可点；只切只读浮框，不进入战斗意图）
	if event is InputEventMouseButton:
		var intent_mb: InputEventMouseButton = event as InputEventMouseButton
		if intent_mb.pressed and intent_mb.button_index == MOUSE_BUTTON_LEFT:
			if _try_click_enemy_intent_button(intent_mb.position):
				get_viewport().set_input_as_handled()
				return
	# 查看单位模式（只读）：棋盘左键只做查看；滚轮/右键拖拽仍由 camera_controller 自己处理；
	# 其余键鼠事件一律不进入意图层（不移动/不攻击/不改正常选择/不结束回合/不换弹）。
	if is_inspect_mode_active():
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_inspect_unit_at_screen((event as InputEventMouseButton).position)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and (event as InputEventKey).pressed:
			get_viewport().set_input_as_handled()
		return
	# 地图点击/悬停：意图层负责世界坐标 → 格子 → ClickRouter
	if intents != null and camera != null:
		intents.on_input(event, camera)
## ---------------- 剧本装配与回调（模块：battle_story_wiring.gd） ----------------

## 数据声明的剧本待机单位（引导 NPC）→ UnitState 标记；缺失单位必须报错，不静默
## BGM：全场景**共用一个**常驻播放器（挂在 root 下），所以「同一首跨场景」是接着播、不重头播。
## 换曲只有一条路：剧本里的 bgm 动作（vol1 / vol2 同一模型，DECISIONS 一〇〇）。
func _ensure_bgm_player() -> BgmPlayer:
	if bgm_player != null and is_instance_valid(bgm_player):
		return bgm_player
	bgm_player = BgmPlayerClass.acquire(get_tree())
	if bgm_player != null:
		bgm_player.bind_warn(Callable(self, "_set_hud"))
	return bgm_player


func _start_story(level_data: Dictionary, start_chapter: String = "") -> void:
	if bgm_player == null:
		_ensure_bgm_player()
	if unit_views != null and story_escort == null:
		story_escort = StoryEscortClass.new()
		story_escort.setup(get_tree(), grid, scenario, unit_views)
	_story_flow_gate = true
	# 剧本关：战斗真正开始前，装饰性巡逻停在原地（第④章的红格标的就是士兵此时的位置）
	if session != null:
		session.set_patrol_enabled(false)
		# 结束判定的闸门：只有 gate=story_start 的关卡才「一开始就判」
		session.set_victory_enabled(_clear_rule != null and _clear_rule.opens_at_story_start())
	var built: Dictionary = BattleStoryWiringClass.start(level_data, session, scenario, grid,
		wave_director, self, Callable(self, "_set_hud"), {
			"scene_change": Callable(self, "_on_story_scene_change"),
			"bgm": Callable(self, "_on_story_bgm"),
			"beacon": Callable(self, "_on_story_beacon"),
			"lead": Callable(self, "_on_story_lead"),
			"ammo_refilled": func(unit_id: int) -> void:
				var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
				if hud != null:
					hud.refresh_top_bar(unit, "main"),
			"camera_input": Callable(self, "_on_story_camera_input"),
			"controlled_units": Callable(self, "_on_story_controlled_units"),
			"finished": Callable(self, "_on_story_finished"),
		}, Callable(self, "_story_battle_start"), start_chapter, unit_views, camera_controller)
	story_port = built["port"] as StoryActionPort
	story_host = built["host"] as BattleStoryHost
	if story_host == null:
		_story_flow_gate = false
		return
	story_beacon = BattleStoryWiringClass.mount_beacon(story_host, camera)


## 剧本换 BGM：交给 BgmPlayer（找不到文件由它报控制台 + HUD，不静默）。
## loop=false（仅 MV 段数据声明）：只播一遍，不循环。
func _on_story_bgm(path: String, random_paths: Array, loop: bool = true) -> void:
	var player: BgmPlayer = _ensure_bgm_player()
	var result: Dictionary = player.play_spec(BattleStoryWiringClass.bgm_spec(path, random_paths, loop))
	if not bool(result["ok"]):
		push_warning("BattleScene: bgm 播放失败（%s）" % str(result.get("reason", "")))
		if hud != null:
			hud.set_hud("音乐播放失败：%s" % str(result.get("reason", "")))


## 剧本驱动的一次性射击（训练假人 2×2 阵位）：每个射击用统一开火链 AttackAction，
## 目标 profile 覆盖为 guaranteed_hit + damage + shots=1（仍是 CombatFireService → AttackResolver → apply_damage）；
## 行动是 0 AP 免费行动，不占假人回合；全部打完（含反击结算）后写 flag 让剧本继续。
func _on_story_scripted_shots(shots: Array, flag: String) -> void:
	_run_story_scripted_shots(shots, flag)


## 剧本视频（结尾 MV）：全屏 Ogg Theora 播放，播完/跳过/失败都写 flag 让剧本继续。
## subtitles = [{from,to,cn,en}]：中英双语台词条按视频开始时刻同步叠加（不烘进视频）。
## ending = {start, fade_in, fade_out, cards:[{texture,in,out}]}：结尾报幕外挂层（同样不压进视频）。
func _on_story_video(path: String, skippable: bool, flag: String, subtitles: Array = [], ending: Dictionary = {}) -> void:
	if _story_video != null and is_instance_valid(_story_video):
		push_error("BattleScene: 已有视频在播放，拒绝重叠：%s" % path)
		Reject.warn("剧本", "已有视频在播放", path)
		return
	var layer: StoryVideoPlayer = StoryVideoPlayer.new()
	layer.name = "StoryVideoLayer"
	add_child(layer)
	_story_video = layer
	layer.finished.connect(func(_skipped: bool) -> void:
		if story_host != null and story_host.adapter != null and not flag.is_empty():
			story_host.adapter.set_flag(flag)
		_hold_video_cover(layer))
	_print_video_result(path, layer.play(path, skippable, subtitles, ending))


func _print_video_result(path: String, ok: bool) -> void:
	if not ok:
		_set_hud("视频无法播放：%s" % path)


## 视频播完/跳过：不立即释放播放层，转为黑幕继续盖住剧本背景（最后一张 CG 不再闪回）。
## 剧本 level_clear → 切选关通常在同一帧/下一帧发生，黑幕随场景一起销毁；
## 若没有切场（测试 / 未来视频后还有剧情），VIDEO_END_COVER_SECONDS 后自动释放。
func _hold_video_cover(layer: StoryVideoPlayer) -> void:
	if not is_instance_valid(layer):
		return
	layer.hold_cover()
	if _video_cover != null and _video_cover != layer and is_instance_valid(_video_cover):
		_video_cover.queue_free()
	_video_cover = layer
	if _story_video == layer:
		_story_video = null
	var timer: SceneTreeTimer = get_tree().create_timer(VIDEO_END_COVER_SECONDS)
	timer.timeout.connect(_release_video_cover.bind(layer))


func _release_video_cover(layer: StoryVideoPlayer) -> void:
	if _video_cover == layer:
		_video_cover = null
	if is_instance_valid(layer) and layer.is_inside_tree():
		layer.queue_free()


## 测试/诊断：视频结束后的黑幕是否仍盖在剧本之上（防 CG 闪回守卫）。
func has_video_cover() -> bool:
	return _video_cover != null and is_instance_valid(_video_cover) and _video_cover.is_cover_held()


func _run_story_scripted_shots(shots: Array, flag: String) -> void:
	if scenario == null or session == null or grid == null or balance == null:
		push_error("BattleScene: scripted_shot 战斗未装配")
		Reject.warn("剧本", "scripted_shot 战斗未装配", "")
		return
	for raw: Variant in shots:
		var shot: Dictionary = raw as Dictionary
		var attacker: UnitState = scenario.unit_by_id(int(shot.get("unit", -1)))
		var defender: UnitState = scenario.unit_by_id(int(shot.get("target", -1)))
		if attacker == null or defender == null:
			push_error("BattleScene: scripted_shot 单位不存在：%s" % str(shot))
			Reject.warn("剧本", "scripted_shot 单位不存在", str(shot))
			_set_hud("训练射击失败：单位不存在")
			return
		var weapon: WeaponState = scenario.main_weapon_of(attacker.unit_id)
		if weapon == null:
			push_error("BattleScene: scripted_shot 射击者没有主武器：u%d" % attacker.unit_id)
			Reject.warn("剧本", "scripted_shot 射击者没有主武器", "u%d" % attacker.unit_id)
			_set_hud("训练射击失败：没有武器")
			return
		var force_miss: bool = bool(shot.get("force_miss", false))
		var profile: Dictionary = {
			"kind": "unit", "guaranteed_hit": not force_miss,
			"force_miss": force_miss,
			"damage": float(shot.get("damage", 1.0)),
			"shots": maxi(1, int(shot.get("shots", 1))),
		}
		var action: AttackAction = AttackAction.new(
			attacker, defender, weapon,
			grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id), true,
			Callable(grid, "cell_kind_at"), balance, session.rng, session.event_sink(),
			ApEconomy.free_action(), false, profile)
		if not session.submit(action):
			push_error("BattleScene: scripted_shot 提交失败（u%d → u%d）" % [attacker.unit_id, defender.unit_id])
			Reject.warn("剧本", "scripted_shot 提交失败", "u%d" % attacker.unit_id)
			_set_hud("训练射击失败：无法提交行动")
			return
		# 推进：AttackAction 结算后，BattleSession 会在停在等待输入前先把
		# 以牙还牙反击入栈并跑完，所以一次推进即完成「射击 + 反击」。
		await _advance_until_player_turn()
	if story_host != null and story_host.adapter != null and not flag.is_empty():
		story_host.adapter.set_flag(flag)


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
	# 开战 = 巡逻开始 + 结束判定放行（与上面「剧本关先冻结巡逻 / 先关掉判定」配对）
	if session != null:
		session.set_patrol_enabled(true)
		if _clear_rule != null and _clear_rule.opens_at_battle_start():
			session.set_victory_enabled(true)
	_notify_flow_started()
	# 第④章的「红色格子标记」用的是同一块撤退区域渲染（region 原语），收掉时会把撤离区一起清掉；
	# 战斗真正开始时把撤离区按关卡数据重新点亮（唯一数据源仍是 scenario.extraction_cells）。
	_show_extraction_region()
	_set_hud("号角响起：敌人来了！")


## 可走范围自愈（用户 2026-12-31）：剧本动作（灵能传送 / move_unit / stage_walk）改了当前我方单位的格位后，
## 如果 move_range.origin 还停在旧格（没经过 _on_story_units_teleported 的普通剧本移动、或传送前遗留下来的），
## 每帧幂等地按 actor 实际格重算并同步棋盘 —— 否则玩家点合法新落点会被拒（全流程 bot 在 round41/round42 抓到）。
## 只在玩家 UNIT 选择模式且推进器停着时做，避免覆盖技能瞄准/翔坠落点等特殊选择模式。
func _refresh_stale_move_range() -> void:
	if session == null or scenario == null or grid == null or session.is_over() or input_locked:
		return
	if driver != null and driver.is_running():
		return
	if selection == null or selection.mode != SelectionState.Mode.UNIT:
		return
	# 靶场瞄准/探身预览进行中不抢刷新（_sync_view 会重设瞄准线把预览清掉 —— test_target_peek_preview_click 抓到）
	if intents != null and intents.target_intents != null:
		var ti: BattleTargetIntents = intents.target_intents
		if not ti.armed_slot.is_empty() or ti.aimed_target_cell != BoardInteraction.OUT_OF_BOUNDS:
			return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER or actor.is_gone():
		return
	var cell: Vector2i = grid.get_cell_of(actor.unit_id)
	if cell.x < 0 or cell.y < 0:
		return
	if move_range == null or move_range.origin != cell:
		_recompute_move_range(actor)
		_sync_view()


## 剧本灵能传送完成（用户 2026-12-31）：格位/视图已由 StoryActionPort 改完，这里把「轮到玩家」的
## 交互态同步到新位置——选中 actor、重算可走范围、刷新棋盘提示/技能栏/信息栏/顶栏/悔棋记录。
## 漏了这一步：move_range.origin 仍是传送前的旧格 → 玩家点合法新落点被拒（全流程 bot 在 round41 抓到）。
func _on_story_units_teleported(_moved: Array) -> void:
	if session == null or scenario == null or grid == null:
		return
	if undo != null:
		undo.clear()
	if unit_views != null:
		for unit: UnitState in scenario.units:
			if unit != null:
				unit_views.refresh(unit.unit_id)
	var actor: UnitState = session.current_unit()
	var player_turn: bool = actor != null and actor.side == UnitState.Side.PLAYER \
		and not actor.is_gone() and not session.is_over() and not input_locked
	if player_turn and selection != null and board != null:
		selection.pick_unit(actor)
		_recompute_move_range(actor)
		_refresh_skill_bar(actor)
		_refresh_top_bar(actor)
		_refresh_info_panel()
		_refresh_undo_button()
		_sync_view()
		_set_hud("我方 u%d 的回合，AP %d，速度 %d（灵能传送后已更新站位）" % [
			actor.unit_id, actor.get_ap(), actor.attributes.get_final_int(AttributeSet.SPEED)])
	else:
		if player_turn:
			_recompute_move_range(actor)
		else:
			move_range = null
		_sync_view()
	_refresh_turn_order_bar()
	if hud != null and hud.boss_bars != null:
		hud.boss_bars.refresh()


## 剧本全部跑完：临时交回「清空波次 = 胜利」的常规判定
func _on_story_finished() -> void:
	if story_beacon != null:
		story_beacon.clear()
	if story_escort != null:
		story_escort.stop()
	# gate=story_end 的关卡（歼灭型 vol1）：剧本跑完才允许判「敌人全灭 = 通过」
	if _clear_rule != null and _clear_rule.opens_at_story_end():
		BattleStoryWiringClass.enable_victory(session, _story_flow_gate)
	# level_clear = 本关通过：记进度 + 结算退出（用户报障 2026-12-13：播到「——完——」后卡住出不去）
	if story_runner != null and story_runner.level_cleared:
		# 剧本宣布通关 = 战斗以胜利收束（仍走会话的唯一状态出口）：尾声演出可能已让我方退场
		#（players_active=0；vol5 bug 10 尾声小队走向地图中侧下方消失）——不在这里结束的话，
		# 下一轮 advance 会先命中「我方全灭」判负 / 或者停在空回合等 inactive 单位（bot 实测卡死）。
		if session != null and not session.is_over():
			session.force_over("victory")
		_complete_level_and_exit()


## 通关：写战役进度（解锁下一关）→ 回选关。
## 失败必须留痕（控制台 + HUD + Reject），禁止静默；测试用 level_exit_enabled=false 拦住真正的切场景。
func _complete_level_and_exit() -> void:
	if level_cleared_recorded:
		return
	level_cleared_recorded = true
	if level_id.is_empty():
		push_warning("BattleScene: 通关了但没有 level_id，记不了进度")
		Reject.warn("通关", "缺少 level_id，进度没记", "关卡必须由 level_id 进入")
	else:
		# 解锁名单 + 写盘 + 回读验证全部在 Save.mark_cleared（唯一入口；场景只报结果）
		var save_service: Node = get_node_or_null("/root/Save")
		if save_service != null:
			save_service.ensure()
			var result: Dictionary = save_service.mark_cleared(level_id)
			if bool(result.get("ok", false)):
				print("[通关] %s 已记录并回读确认" % level_id)
			else:
				var reason: String = str(result.get("reason", ""))
				push_error("BattleScene: 通关进度写入失败：%s" % reason)
				Reject.warn("通关", "进度写入失败：%s" % reason, level_id)
		else:
			# 没有存档服务就**不许**自己 new 进度对象去写（§15.5 判例表「通关落盘」）
			push_error("BattleScene: 没有 /root/Save，通关无法落盘")
			Reject.warn("通关", "没有存档服务，通关没记", level_id)
	last_level_exit = LEVEL_SELECT_SCENE
	_set_hud("剧情完结：返回选关")
	if level_exit_enabled:
		get_tree().change_scene_to_file(LEVEL_SELECT_SCENE)


## 抱人关系的视图同步（唯一出口：关系所有者是 UnitState，视图只是渲染）
func sync_carry_views() -> void:
	if unit_views != null and scenario != null:
		unit_views.sync_carry(scenario)


func _on_shot_fired(unit_id: int, slot: String) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_weapon_fired(unit_id, slot)


func _on_moved(unit_id: int, ap_cost: int) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_move(unit_id, ap_cost)
	_try_extract_survivor(unit_id)


## 撤离区常驻高亮（第二关救援）：格子来自关卡 JSON 的 extraction，剧本可以另外再开/收。
func _show_extraction_region() -> void:
	if scenario == null:
		return
	var cells: Array[Vector2i] = scenario.extraction_cells()
	if cells.is_empty():
		return
	extraction_cells = cells
	show_exit_region(cells, true)


## 结算页（唯一一份）：建一次，信号各接一次（幂等）。
func _ensure_result_layer() -> void:
	if result_layer != null:
		return
	result_layer = BattleResultLayer.new()
	result_layer.setup(self)
	result_layer.build_ui()
	result_layer.retry_pressed.connect(_on_result_retry)
	result_layer.continue_pressed.connect(_on_result_continue)


## 目标栏实时计数（救援关）：已救 X + 三档阈值。没有目标档位时什么都不做。
func _refresh_rescue_progress() -> void:
	if objectives.is_empty() or session == null:
		return
	if story_host == null or story_host.view == null:
		return
	story_host.view.show_objective_progress(objectives, SurvivorTimer.rescued(session.units))


## 战斗结束的表现**按结束条件类型分派**（唯一入口，BattlePresenter 在 BATTLE_OVER 时调它）：
##   rescue → 结算页（成绩 / 评价 / 继续 / 重玩）——这是 vol2 唯一的出口，缺了它就会卡在胜利横幅上；
##   其它类型（annihilation 等）→ 返回 false，由调用方弹胜负横幅。
## 2026-12-13 真机报障：营救满 9 人后只剩「胜利」横幅、点不动也进不了后续剧情。
func _present_clear_result() -> bool:
	if _clear_rule != null and _clear_rule.type == LevelClearRule.RIOT:
		return _present_riot_result()
	if _clear_rule == null or _clear_rule.type != LevelClearRule.RESCUE:
		return false
	if objectives.is_empty() or session == null:
		return false
	_evaluate_rescue_result()
	return true


## 高价值物品被摧毁（表现层响应 BattleEvent.VALUABLE_DESTROYED）：按品级弹「你砸了什么」。
func _on_valuable_destroyed(event: BattleEvent) -> void:
	if event == null or event.text.is_empty():
		return
	if riot_popup != null:
		riot_popup.queue_for_tier(event.text)
	if hud != null and hud.riot_clock != null:
		hud.riot_clock.refresh()
	_set_hud("砸毁 %s 级高价值物品：+%d 分" % [event.text, int(event.amount)])


## 作乱结算（第六章）：分数 >= target_score 判胜；回合耗尽强制结算，不足判负。
## 与营救共用同一份 BattleResultLayer；胜利给「继续」（置 battle_result_continue 让战后剧本继续），失败只给重玩。
func _present_riot_result() -> bool:
	if _result_shown or session == null:
		return true
	if not session.is_over():
		return false
	_result_shown = true
	var score: int = session.score()
	var target: int = _clear_rule.target_score
	var passed: bool = score >= target
	var used_rounds: int = mini(session.round_number(), _clear_rule.rounds)
	if result_layer == null:
		_ensure_result_layer()
	if result_layer != null:
		result_layer.show_custom_result(
			"作乱成功" if passed else "作乱结束",
			"砸毁价值 %d / %d 分" % [score, target],
			"用时 %d / %d 回合" % [used_rounds, _clear_rule.rounds],
			passed, passed)
	var msg: String = "作乱结束：%d / %d 分" % [score, target]
	_set_hud(msg)
	print("[作乱] 结算：%s（score=%d target=%d rounds=%d）" % [msg, score, target, used_rounds])
	return true


## 救援结算判定（唯一入口）：幸存者全部解决 或 救满最高档 → 结束战斗 + 出结算页。
## 由「撤离成功」「新大回合」两处调用；重复调用安全（_result_shown 只置一次）。
func _evaluate_rescue_result() -> void:
	if _result_shown or objectives.is_empty() or session == null:
		return
	_refresh_rescue_progress()
	# 「什么时候结束」由会话按 clear 规则判定（唯一判据）；场景只负责**呈现**结算页。
	if not session.is_over():
		return
	_result_shown = true
	var rescued: int = session.rescued_count()
	if result_layer == null:
		_ensure_result_layer()
	if result_layer != null:
		result_layer.show_result(rescued, objectives)
	_set_hud("营救结束：救出 %d 名幸存者" % rescued)


## 结算页「重玩」：**打完一次再挑战本关**（不是失败重试）。
## 与 BattleRetryFlow（战败后从第 1 回合重开、保留本轮状态）是两条不同用途的通道，用户 2026-12-13 确认保留。
func _on_result_retry() -> void:
	if not result_navigation_enabled:
		_set_hud("[结算] 重玩（测试已拦截）")
		return
	# 走选人请求那条既有链路，不新开第二套换场景逻辑
	BattleRequestClass.set_pending(level_id, "", [], {})
	if result_layer != null:
		result_layer.hide()
	get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


## 结算页「继续」：交给剧本（vol2 的第⑥章就是等这个 flag），场景不自己推进剧情。
func _on_result_continue() -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.set_flag("battle_result_continue")
	else:
		push_warning("BattleScene: 没有剧本宿主，继续按钮无处可去")
	if result_layer != null:
		result_layer.hide()
	_set_hud("继续：进入战后剧情")


## 抱着幸存者走进撤离区：幸存者自动撤走（唯一判定在 core/extraction_zone.gd）。
func _try_extract_survivor(unit_id: int) -> void:
	if session == null or scenario == null or extraction_cells.is_empty() or grid == null:
		return
	var carrier: UnitState = scenario.unit_by_id(unit_id)
	if carrier == null:
		return
	var rescued: int = ExtractionZone.try_extract(
		carrier, session.units, extraction_cells, grid.get_cell_of(unit_id))
	if rescued < 0:
		return
	# 计数**只有一个口径**：由单位状态派生（session.rescued_count → SurvivorTimer.rescued）。
	# 以前这里 += 一个 extracted_count，读档后会归零，和进度条/结算页对不上（用户 2026-12-13 同类报障）。
	_set_hud("救出 %d 名幸存者" % session.rescued_count())
	if unit_views != null:
		unit_views.sync_carry(scenario)
		unit_views.sync_gone(scenario)
	_evaluate_rescue_result()


func _on_reloaded(unit_id: int) -> void:
	if story_host != null and story_host.adapter != null:
		story_host.adapter.note_reload(unit_id)


## 剧本要求切场景（例如走进薇斯纳家）：由场景执行，端口/剧本都不碰 SceneTree
func _on_story_scene_change(path: String) -> void:
	last_story_scene_change = path
	if not story_scene_change_enabled:
		_set_hud("[剧本] 切场景：%s（测试已拦截）" % path)
		return
	var check: Dictionary = BattleStoryWiringClass.scene_change_check(path)
	if not bool(check["ok"]):
		push_error("BattleScene: 剧本要切的场景有问题：%s" % str(check["reason"]))
		Reject.warn("剧本", str(check["reason"]), path)
		_set_hud("[剧本] %s" % str(check["reason"]))
		return
	get_tree().change_scene_to_file(path)


## ---------------- 敌人意图图标（模块：enemy_intent_presenter.gd） ----------------
## 只显示「下一手」，生命周期见该模块文件头；这里是场景侧的转发壳（测试/表现层照旧用这些名字）。
var intent_presenter: EnemyIntentPresenter = null
## P4.2：敌人定位与意图详情面板 / AI 决策日志调试面板（表现层只读；由场景装配到 BattleHUD）
var enemy_intent_detail: EnemyIntentDetailPanel = null
var ai_debug_panel: AiDebugLogPanel = null


func _ensure_intent_presenter() -> EnemyIntentPresenter:
	if intent_presenter == null:
		intent_presenter = EnemyIntentPresenterClass.new()
	intent_presenter.bind(scenario, session, pathfinder, balance, unit_views,
		ai_source.driver if ai_source != null else null)
	return intent_presenter


## 大回合开始：给所有能行动的敌人各算一个「下一手」图标。
func _refresh_enemy_intent_icons() -> void:
	_ensure_intent_presenter().refresh_all()
	_close_enemy_intent_panel()


## 重算一个敌人的「下一手」图标并推给视图；若该敌人的浮框正开着，保留位置并刷新内容。
func _update_enemy_intent_icon(unit_id: int) -> void:
	_ensure_intent_presenter().update(unit_id)
	if enemy_intent_detail == null or not enemy_intent_detail.visible:
		return
	if enemy_intent_detail.current_unit_id() != unit_id:
		return
	if intent_presenter == null or intent_presenter.intent_of(unit_id).is_empty():
		_close_enemy_intent_panel()
	else:
		enemy_intent_detail.refresh_current()


## 每 0.5 秒补一次缺的图标（波次新刷出来的敌人也能立刻看到预判）。
func _ensure_enemy_intent_icons() -> void:
	_ensure_intent_presenter().ensure_missing()


## 清掉一个敌人的意图图标（回合结束 / 死亡 / 离场 / 算不出来）。
func _clear_enemy_intent_icon(unit_id: int) -> void:
	if enemy_intent_detail != null and enemy_intent_detail.visible \
			and enemy_intent_detail.current_unit_id() == unit_id:
		_close_enemy_intent_panel()
	_ensure_intent_presenter().clear(unit_id)


## 只读查询（测试 / 调试用）：这个单位现在的图标；空串 = 没有。
func enemy_intent_icon_of(unit_id: int) -> StringName:
	return _ensure_intent_presenter().icon_of(unit_id)


## 意图图标的输入（和 AiDriver 同一批；测试也用它算期望值）。
func _preview_inputs_of(unit: UnitState) -> Dictionary:
	return _ensure_intent_presenter().preview_inputs_of(unit)


## P4.2：只读查询该敌人的意图预告快照（深拷贝；无则 {}）。
func enemy_intent_of(unit_id: int) -> Dictionary:
	return _ensure_intent_presenter().intent_of(unit_id)


func _ensure_intent_detail_panel() -> void:
	if enemy_intent_detail != null or intent_presenter == null:
		return
	var hud_root: Node = get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	enemy_intent_detail = EnemyIntentDetailPanelClass.new()
	enemy_intent_detail.setup(self, intent_presenter)
	hud_root.add_child(enemy_intent_detail)
	enemy_intent_detail.visible = false


## 关掉敌人意图浮框并让对应三角按钮恢复「向右（收起）」。
func _close_enemy_intent_panel() -> void:
	if enemy_intent_detail == null:
		return
	var old_id: int = enemy_intent_detail.current_unit_id()
	enemy_intent_detail.hide_panel()
	if old_id >= 0 and unit_views != null:
		unit_views.set_intent_panel_open(old_id, false)


## 点击三角按钮：同敌人切换开/关；另一敌人则切换内容并保持用户拖动过的位置。
func toggle_enemy_intent_panel(unit_id: int) -> bool:
	_ensure_intent_detail_panel()
	if enemy_intent_detail == null or intent_presenter == null or scenario == null:
		return false
	var unit: UnitState = scenario.unit_by_id(unit_id)
	if unit == null or unit.side != UnitState.Side.ENEMY or not unit.is_active() \
			or unit.is_scripted_idle() or intent_presenter.intent_of(unit_id).is_empty():
		return false
	if enemy_intent_detail.visible and enemy_intent_detail.current_unit_id() == unit_id:
		_close_enemy_intent_panel()
		return true
	if enemy_intent_detail.visible:
		var old_id: int = enemy_intent_detail.current_unit_id()
		if old_id >= 0 and unit_views != null:
			unit_views.set_intent_panel_open(old_id, false)
	enemy_intent_detail.show_for_unit(unit_id, true, enemy_intent_button_screen_rect(unit_id))
	if unit_views != null:
		unit_views.set_intent_panel_open(unit_id, true)
	return true


## 某敌人三角按钮的世界矩形（命中与锚定共用；没有按钮返回空 Rect2）。
func _enemy_intent_button_world_rect(unit_id: int) -> Rect2:
	if scenario == null or unit_views == null:
		return Rect2()
	var unit: UnitState = scenario.unit_by_id(unit_id)
	if unit == null:
		return Rect2()
	var view: UnitView = unit_views.view_of(unit_id)
	if view == null or not is_instance_valid(view) or not view.has_intent_button():
		return Rect2()
	var local_rect: Rect2 = view.intent_button_rect_now()
	if local_rect.size.x <= 0.0 or local_rect.size.y <= 0.0:
		return Rect2()
	var tl: Vector2 = view.to_global(local_rect.position)
	var br: Vector2 = view.to_global(local_rect.end)
	return Rect2(tl, br - tl)


## 某敌人三角按钮的屏幕矩形（BattleHUD 子节点同坐标系；用于锚定浮框与测试）。
func enemy_intent_button_screen_rect(unit_id: int) -> Rect2:
	if camera == null:
		return Rect2()
	var world_rect: Rect2 = _enemy_intent_button_world_rect(unit_id)
	if world_rect.size.x <= 0.0:
		return Rect2()
	var xform: Transform2D = camera.get_canvas_transform()
	var tl: Vector2 = BoardInteraction.world_to_screen(world_rect.position, xform)
	var br: Vector2 = BoardInteraction.world_to_screen(world_rect.end, xform)
	return Rect2(tl, br - tl)


func enemy_intent_button_screen_center(unit_id: int) -> Vector2:
	var r: Rect2 = enemy_intent_button_screen_rect(unit_id)
	return r.get_center() if r.size.x > 0.0 else Vector2(-1.0, -1.0)


## 点击命中三角按钮（只认按钮矩形；不吞棋盘点击）。
func _try_click_enemy_intent_button(screen_pos: Vector2) -> bool:
	if scenario == null or grid == null or unit_views == null or camera == null or intent_presenter == null:
		return false
	var world_pos: Vector2 = BoardInteraction.screen_to_world(screen_pos, camera.get_canvas_transform())
	for raw: Variant in scenario.units:
		var unit: UnitState = raw as UnitState
		if unit == null or unit.side != UnitState.Side.ENEMY:
			continue
		var rect: Rect2 = _enemy_intent_button_world_rect(unit.unit_id)
		if rect.size.x > 0.0 and rect.has_point(world_pos):
			return toggle_enemy_intent_panel(unit.unit_id)
	return false


func _ensure_ai_debug_panel() -> void:
	if ai_debug_panel != null:
		return
	var hud_root: Node = get_node_or_null(^"BattleHUD")
	if hud_root == null:
		return
	ai_debug_panel = AiDebugLogPanelClass.new()
	ai_debug_panel.setup(self)
	ai_debug_panel.closed.connect(_on_ai_debug_panel_closed)
	hud_root.add_child(ai_debug_panel)
	ai_debug_panel.visible = false


func _on_ai_log_toggle_pressed() -> void:
	_ensure_ai_debug_panel()
	if ai_debug_panel == null:
		return
	if not ai_debug_panel.visible:
		_close_enemy_intent_panel()
	ai_debug_panel.toggle()
	if hud != null:
		hud.set_ai_log_open(ai_debug_panel.visible)


func _on_ai_debug_panel_closed() -> void:
	if hud != null:
		hud.set_ai_log_open(false)


## 玩家意图（点击 / 技能 / 结束回合 / 悔棋）：实现在 battle_intents.gd（TECH-01）。
## 场景保留同名入口 —— 输入分发与场景级测试都走这里，行为与拆分前一致。

## ---------------- 演出编排（模块：battle_cinematic_controller.gd） ----------------
var cinematic: BattleCinematicController = null


func _ensure_cinematic() -> BattleCinematicController:
	if cinematic == null:
		cinematic = BattleCinematicControllerClass.new()
		cinematic.bind_host(self)
		cinematic.bind_callbacks(Callable(self, "_play_events"),
			Callable(self, "play_skill_effect"),
			# 中止演出 = 解锁输入（set_input_locked 需要一个参数，所以这里包一层）
			func() -> void: set_input_locked(false),
			Callable(self, "_refresh_turn_order_bar"), Callable(self, "_refresh_wave_hud"))
	cinematic.bind(session, scenario, grid, pathfinder, balance, driver, hud, board_view,
		unit_views, _unit_views, story_host)
	return cinematic


## 演出施法：走真实动作链（ControlAction / SeaSuicideAction），效果与玩家真放技能一致。
func cinematic_cast(unit_id: int, skill_id: StringName, target_ids: Array,
		effect_on: String = "caster") -> bool:
	return await _ensure_cinematic().cast(unit_id, skill_id, target_ids, effect_on)


## 演出：显示/收起撤退区域（红色发光框线），并在屏幕边缘给绿色三角指引。
func show_exit_region(cells: Array[Vector2i], on: bool = true) -> void:
	_ensure_cinematic().show_exit_region(cells, on)


func exit_region_cells() -> Array[Vector2i]:
	return _ensure_cinematic().exit_region_cells()


## 演出：给定单位里，有没有人站在给定格子上（"走进框线之后"的判定）。
func any_unit_on_cells(unit_ids: Array, cells: Array) -> bool:
	return _ensure_cinematic().any_unit_on_cells(unit_ids, cells)


## 剧本跳过某波：把该波还活着的敌人撤场，再标记为已清空。
func _on_story_wave_force_clear(wave_id: int) -> void:
	_ensure_cinematic().force_wave_clear(wave_id, wave_spawner)




## 演出编排：把剧本给的「原语序列」交给 CinematicRunner 顺序执行（异步，不阻塞主线程）。
func _run_cinematic(sequence_id: String, steps: Array) -> void:
	await _ensure_cinematic().run(sequence_id, steps)


## 章节被跳过/重试：取消演出、解锁输入、收起撤退区域。
func abort_cinematic() -> void:
	_ensure_cinematic().abort()


## 登记「正在跑的演出」（测试/诊断用；abort 会取消它）
func set_running_cinematic(runner: CinematicRunner) -> void:
	_ensure_cinematic().running = runner


func running_cinematic() -> CinematicRunner:
	return _ensure_cinematic().running


# ---------------------------------------------------------------- 开火演出门禁

## 开火演出开始。返回 false = 已经有一枪在演出（调用方必须**明确拒绝**，不许静默 return）。
## 只有真的一次开火才允许占用：每一条弹道都必须落在某个 begin/end 配对里。
func begin_fire_presentation(scope: String) -> bool:
	if _fire_in_flight:
		Reject.warn("开火演出", "上一枪还在演出中，%s没有生效" % scope,
			"已演出 %d ms" % (Time.get_ticks_msec() - _fire_started_ms))
		if hud != null:
			hud.set_hud("上一枪还在演出中：等子弹打完再操作")
		return false
	_fire_in_flight = true
	_fire_started_ms = Time.get_ticks_msec()
	return true


## 开火演出结束（行动已提交/已拒绝）。必须与 begin 配对。
func end_fire_presentation() -> void:
	_fire_in_flight = false
	_fire_started_ms = 0


## 是否正处在一次我方开火演出里（输入层据此拒绝新的玩家意图）。
func is_fire_in_flight() -> bool:
	return _fire_in_flight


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


func _on_undo_pressed() -> void:
	# 查看单位模式只读：悔棋同样不得执行（与结束回合/技能一致，双通道留痕）
	if is_inspect_mode_active():
		Reject.warn("查看模式", "查看模式下只读，不能执行悔棋")
		if hud != null:
			hud.set_hud("查看单位：只读查看中（Esc 或再点「查看单位」退出后继续操作）")
		return
	undo.on_undo_pressed()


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
func _setup_ai_dashboard_bridge() -> void:
	if ai_dashboard_bridge != null or scenario == null or session == null or pathfinder == null or balance == null:
		return
	ai_dashboard_bridge = AiDashboardBridgeClass.new()
	ai_dashboard_bridge.name = "AiDashboardBridge"
	add_child(ai_dashboard_bridge)
	var level_id: String = str(scenario.id)
	var title: String = level_id
	if _level_meta is Dictionary:
		level_id = str(_level_meta.get("id", level_id))
		title = str(_level_meta.get("name", title))
	ai_dashboard_bridge.setup(scenario, session, balance, pathfinder, {"level_id": level_id, "title": title})


func _advance_until_player_turn() -> void:
	# 场景没起起来（守卫拒绝/内容错误）时，任何「推进到玩家回合」都必须立刻返回：
	# 否则测试会在这里无限等待 —— 2026-12-06 三个套件卡死的直接原因。
	if driver == null or scenario == null or session == null:
		push_warning("BattleScene: 战斗未装配（startup_rejected=%s），跳过推进" % str(startup_rejected))
		return
	await driver.kick_and_wait()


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


## 开发者专属装备只允许在开发者模式下使用：关闭时把请求里的 dev_only 槽位回退为
## 单位配置的默认装备（保留其它槽位），并走 Reject + 控制台双通道留痕。
func _equip_id(raw: Variant) -> String:
	return "" if raw == null else str(raw)


func _sanitize_dev_loadout(member: Dictionary) -> Dictionary:
	if DevModeClass.is_enabled():
		return member
	var config: String = str(member.get("config", ""))
	var unit_data: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % config)
	var equipment: Dictionary = unit_data.get("equipment", {}) as Dictionary
	var defaults: Dictionary = {
		"main_weapon": _equip_id(equipment.get("main", null)),
		"side_weapon": _equip_id(equipment.get("side", null)),
		"armor": _equip_id(equipment.get("armor", null)),
		"gear": _equip_id(equipment.get("gear", null)),
	}
	var slots: Array = [
		["main_weapon", "weapons"], ["side_weapon", "weapons"],
		["armor", "equipments"], ["gear", "equipments"],
	]
	var out: Dictionary = member.duplicate(true)
	for pair: Array in slots:
		var key: String = str(pair[0])
		var item_id: String = str(out.get(key, ""))
		if item_id.is_empty():
			continue
		var path: String = "res://data/%s/%s.json" % [str(pair[1]), item_id]
		var data: Dictionary = ConfigLoader.read_json(path)
		if not bool(data.get("dev_only", false)):
			continue
		var fallback: String = str(defaults.get(key, ""))
		out[key] = fallback
		var message: String = "%s 的开发者专属装备 %s 已忽略（未开启开发者模式），回退为默认 %s" % [config, item_id, fallback]
		push_warning("BattleScene: " + message)
		RejectClass.warn("装配", "开发者专属装备需要开发者模式", message)
	return out


func _frame_initial_camera() -> void:
	_ensure_camera_director().frame_initial()


func _begin_player_turn(actor: UnitState) -> void:
	if intents != null:
		intents.reset_clicked_actor()
	presenter.begin_player_turn(actor)
	# 第一次我方回合：开场双人取景后平滑移到当前操作单位（细节在 camera_director）
	_ensure_camera_director().begin_player_turn(actor)


## 翔坠二段：进入落点选择（绿色虚线 = 半径内可站立空格；必须选格，不可取消）。
func _begin_slam_landing(actor: UnitState) -> void:
	if actor == null or selection == null:
		return
	var pending: Dictionary = actor.delayed_strike()
	var radius: float = float(pending.get("radius", 0.0))
	selection.begin_skill_landing(actor.unit_id, StringName(str(pending.get("label", ""))), radius)
	move_range = null
	_set_peek_arrow(null)
	_set_selection_marker(_cell_of_unit(actor.unit_id))
	_refresh_skill_bar(actor)
	_refresh_top_bar(actor)
	_refresh_info_panel()
	_refresh_undo_button()
	_set_hud("翔坠：点击绿色虚线格选择落点（半径 %.2f 内的空格）——移动后自动攻击周围相邻8格的所有单位与靶标" % radius)
	_sync_view()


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


func _sync_gone_units() -> void:
	# 召唤 / 波次新生成的单位先补视图，再清离场单位（两者都幂等）
	unit_views.sync_new_units(scenario)
	unit_views.sync_gone(scenario)


## 位置同步 / 单视图走位：实现在 battle_unit_views.gd（会 await 补间，调用方必须 await）。
func _sync_unit_positions() -> void: await unit_views.sync_positions()


## ---------------- 关卡内存档与暂停（模块：battle_save_coordinator.gd） ----------------
var save_coordinator: BattleSaveCoordinator = null


func _ensure_save_coordinator() -> BattleSaveCoordinator:
	if save_coordinator == null:
		save_coordinator = BattleSaveCoordinatorClass.new()
		save_coordinator.setup(self,
			func() -> Dictionary: return {
				"session": session, "scenario": scenario, "grid": grid,
				"director": wave_director, "spawner": wave_spawner,
				"chapter": _ensure_retry_flow().last_chapter, "story_host": story_host,
			},
			func() -> Dictionary: return {
				"level_id": level_id, "map_path": map_path, "pending_party": _pending_party,
			})
		_after_save_coordinator_ready(save_coordinator)
	return save_coordinator


## 场景侧补一刀：hud 的存档提示需要场景的 toast（模块不直接碰 hud）
func _after_save_coordinator_ready(_coordinator: BattleSaveCoordinator) -> void:
	pass


func _ensure_pause_menu() -> void: _ensure_save_coordinator().ensure_pause_menu()
func is_paused_menu_open() -> bool: return _ensure_save_coordinator().is_pause_open()
func is_save_picker_open() -> bool: return _ensure_save_coordinator().is_picker_open()
func open_pause_menu() -> void: _ensure_save_coordinator().open_pause_menu()
func resume_from_pause() -> void: _ensure_save_coordinator().resume_from_pause()
func open_save_picker() -> void: _ensure_save_coordinator().open_save_picker()
func close_save_picker() -> void: _ensure_save_coordinator().close_save_picker()
func _on_save_slot_chosen(slot: int) -> void: _ensure_save_coordinator().on_slot_chosen(slot)
func _on_pause_action(action_id: String) -> void: _ensure_save_coordinator().handle_pause_action(action_id)
func build_save_snapshot() -> Dictionary: return _ensure_save_coordinator().build_snapshot()
func _maybe_autosave() -> void: _ensure_save_coordinator().maybe_autosave()
func _maybe_clear_saved_battle() -> void: _ensure_save_coordinator().maybe_clear_saved_battle()
func _save_service() -> Node: return _ensure_save_coordinator().save_service()
func story_host_active() -> bool: return _ensure_save_coordinator().story_active()


func _exit_tree() -> void:
	_ensure_save_coordinator().force_resume("离开战场")


func _move_view(unit_id: int) -> void: await unit_views.move_view(unit_id)


## 传送型移动后重建寻路缓存（翔闪 / 来去无踪）：AStarGrid2D 的占用是缓存的。
func _rebuild_pathfinder() -> void:
	if pathfinder != null and pathfinder.is_ready():
		pathfinder.rebuild()


func _refresh_view(unit_id: int) -> void:
	unit_views.refresh(unit_id)
	if hud != null and hud.boss_bars != null:
		hud.boss_bars.refresh()


## 通用事务回滚后的表现层全面同步（悔棋等）：不维护触发源清单，只按回滚后的状态刷新视图/HUD。
func _refresh_after_transaction_restore(removed_unit_ids: Array = []) -> void:
	if unit_views != null:
		for raw_id: Variant in removed_unit_ids:
			unit_views.despawn(int(raw_id))
		if scenario != null:
			unit_views.sync_new_units(scenario)
			unit_views.sync_gone(scenario)
			unit_views.sync_carry(scenario)
	await _sync_unit_positions()
	if unit_views != null and scenario != null:
		for unit: UnitState in scenario.units:
			if unit != null:
				unit_views.refresh(unit.unit_id)
		unit_views.sync_dead_views(scenario)
	var current: UnitState = session.current_unit() if session != null else null
	if hud != null:
		if current != null:
			hud.refresh_top_bar(current)
		hud.refresh_info_panel()
		if hud.boss_bars != null:
			hud.boss_bars.refresh()
	_refresh_turn_order_bar()
	_refresh_undo_button()
	_refresh_wave_hud()
	_sync_view()


## 可走范围 / 棋盘反馈：实现在 battle_board_presenter.gd（TECH-01），这里是转发。
func _recompute_move_range(unit: UnitState) -> void: move_range = board.recompute_move_range(unit)


func _sync_view() -> void:
	# board 是在 _ready 后段才建出来的；读档回填靶子视觉时 _ready 还没走到那一步，
	# 这里必须容忍为空（真机读档时踩到过：Nonexistent function 'sync_view' in base 'Nil'）
	if board == null:
		return
	board.sync_view(move_range)
	_sync_selection_numbers()


## 多目标技能（伴尔共沦）头顶顺序数字：派生自 SelectionState.pending_targets（唯一真相，不另存数字状态）。
## 取消某个已选目标后 pending_targets 保持点击顺序且自动前移，所以后面数字自然回退。
func _sync_selection_numbers() -> void:
	if unit_views == null or selection == null:
		return
	var numbers: Dictionary = {}
	if selection.mode == SelectionState.Mode.SKILL_TARGET:
		for i: int in selection.pending_targets.size():
			numbers[int(selection.pending_targets[i])] = i + 1
	unit_views.set_selection_numbers(numbers)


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
	_ensure_wave_presenter().notify_started()


## ---------------- 波次表现（模块：battle_wave_presenter.gd） ----------------
var wave_presenter: BattleWavePresenter = null


func _ensure_wave_presenter() -> BattleWavePresenter:
	if wave_presenter == null:
		wave_presenter = BattleWavePresenterClass.new()
	wave_presenter.setup(hud, session, scenario, wave_director, wave_spawner, unit_views,
		Callable(self, "_set_hud"), Callable(self, "_sync_view"),
		Callable(self, "_refresh_skill_bar"))
	return wave_presenter


## 波次生成失败：控制台（Reject）+ HUD 双通道，波次不推进（A-39 / §11）
func _on_wave_failed(message: String) -> void:
	_ensure_wave_presenter().on_failed(message)


## 波次 HUD：第 N / M 波 · 本波剩几个 · 全场剩几个
func _refresh_wave_hud() -> void:
	_ensure_wave_presenter().refresh_hud()


## 刷波后：待刷数 + HUD + 单位视图 + 技能栏（带门信息）
func _on_wave_units_changed() -> void:
	_ensure_wave_presenter().on_units_changed()


## ---------------- 持续型特效（模块：battle_fx_director.gd） ----------------
var fx_director: BattleFxDirector = null


func _ensure_fx_director() -> BattleFxDirector:
	if fx_director == null:
		fx_director = BattleFxDirectorClass.new()
	fx_director.setup(effect_layer, scenario, grid, unit_views, Callable(self, "_log_step"))
	return fx_director


## 入场被动特效（薇斯纳【起飞】）：持续循环特效由 director 统一维护。
func play_spawn_effects() -> void:
	if fx_director != null or effect_layer != null:
		_ensure_fx_director().play_spawn_effects()


## 持续特效逐帧跟人（飞行/嘲讽/护盾/移动循环；走位补间时也要贴住小人）。
func _sync_flying_effects() -> void:
	if fx_director != null or effect_layer != null:
		_ensure_fx_director().sync_flying_effects()
		_ensure_fx_director().sync_status_effects()


## 战斗事件 → 数据驱动特效规则（data/skill_effects.json 的 _event_rules；只读事件）。
func _fx_on_event(event: BattleEvent) -> void:
	if fx_director != null or effect_layer != null:
		_ensure_fx_director().present_event(event)


## 移动动画播完：收掉移动期间循环的特效（例：大风车）。
func _fx_stop_travel_loop(unit_id: int) -> void:
	if fx_director != null:
		fx_director.stop_travel_loop(unit_id)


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
func play_skill_effect(skill_id: String, cell: Vector2i, direction: Vector2i = Vector2i.ZERO,
		actor_id: int = -1) -> void:
	_ensure_fx_director().play_skill_effect(skill_id, cell, direction, actor_id)


func _process(delta: float) -> void:
	# 开火演出 latch 的看门狗（AGENTS §9.4）：任何异常让 end 没跑到，都不许永久锁输入。
	# 只在**推进循环已经停下**时才判定为泄漏 —— 正常路径里门禁会一直持有到
	# `_advance_until_player_turn` 返回（敌方回合的演出可能长达十几秒），那不是泄漏。
	if _fire_in_flight and (driver == null or not driver.is_running()) \
			and Time.get_ticks_msec() - _fire_started_ms > FIRE_PRESENTATION_TIMEOUT_MS:
		push_error("BattleScene: 开火演出超过 %d ms 没有收尾，强制复位" % FIRE_PRESENTATION_TIMEOUT_MS)
		if hud != null:
			hud.set_hud("开火演出超时，已恢复操作")
		end_fire_presentation()
	if session != null:
		# 任何死法都要留尸（战死 / 强杀 force_death / 剧本处决）：
		# 事件驱动的同步会漏掉「不经过事件」的死法，这里每帧幂等收口（内部按 unit_id 去重）
		session.sync_deaths()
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
	_sync_spawn_region_hints()
	if intent_presenter != null:
		intent_presenter.tick()
	if ai_debug_panel != null:
		ai_debug_panel.tick()
	if story_host != null:
		story_host.tick(delta)
	_refresh_stale_move_range()
	# 用户口径：有对话框时隐藏技能栏，没有对话框再显示
	if hud != null and story_view != null:
		hud.set_skill_bar_visible(not story_view.is_busy())
	# 波次推进：不在播放/推进中时检查「波次清空 / 回合触发」
	if wave_spawner != null and driver != null and not driver.is_running() and session != null:
		wave_spawner.tick(session.round_number())
		session.set_pending_spawns(wave_director.remaining_wave_count())
		_refresh_wave_hud()


## 刷怪区提示（用户 2026-12-30，bug 6）：待刷的 region_entered 波次的触发带，在棋盘上画淡色虚线边框；
## 走进带里 → 该波立刻刷出 → 这一带从「待刷」列表消失（提示随之消失）。
## 只显示「当前能被触发」的带：带指定的单位列表为空（任意我方）或与当前可控我方有交集（分章白名单口径同源）。
var _spawn_region_sig: String = ""

func _pending_spawn_regions() -> Array:
	var out: Array = []
	if wave_director == null or session == null:
		return out
	for raw_wave: Variant in wave_director.waves:
		var wave: Dictionary = raw_wave as Dictionary
		if str(wave.get("trigger_type", "")) != "region_entered":
			continue
		var wave_id: int = int(wave.get("id", 0))
		if wave_director.spawned.has(wave_id):
			continue
		var trigger: Dictionary = wave.get("trigger", {}) as Dictionary
		var ids: Array = trigger.get("units", []) as Array
		var relevant: bool = ids.is_empty()
		if not relevant:
			for raw_id: Variant in ids:
				if session.is_on_turn_axis(int(raw_id)):
					relevant = true
					break
		if not relevant:
			continue
		var cells: Array = []
		for raw_cell: Variant in (trigger.get("cells", []) as Array):
			if raw_cell is Array and (raw_cell as Array).size() == 2:
				cells.append(Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1])))
		if not cells.is_empty():
			out.append(cells)
	return out


func _sync_spawn_region_hints() -> void:
	if board_view == null:
		return
	var regions: Array = _pending_spawn_regions()
	var sig_parts: PackedStringArray = []
	for raw_cells: Variant in regions:
		var cells_any: Array = raw_cells as Array
		var head: Variant = cells_any[0] if not cells_any.is_empty() else Vector2i(-1, -1)
		sig_parts.append(str(cells_any.size()) + ":" + str(head))
	var sig: String = "|".join(sig_parts)
	if sig == _spawn_region_sig:
		return
	_spawn_region_sig = sig
	board_view.set_spawn_regions(regions)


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


## ---------------- 失败重试（模块：battle_retry_flow.gd） ----------------
var retry_flow: BattleRetryFlow = null


func _ensure_retry_flow() -> BattleRetryFlow:
	if retry_flow == null:
		retry_flow = BattleRetryFlowClass.new()
		retry_flow.setup(self, func() -> String: return level_id)
	retry_flow.bind(session, scenario, grid, wave_director, wave_spawner,
		story_runner, story_host, target_presenter)
	return retry_flow


func _build_retry_ui() -> void:
	_ensure_retry_flow().build_ui()


## 章节切换时抓一份「本章开头」快照（重试要回到这里）。
func _track_chapter_snapshot() -> void:
	_ensure_retry_flow().track_chapter()


func _capture_chapter_snapshot(chapter: String) -> void:
	_ensure_retry_flow().capture_chapter(chapter)


func _maybe_show_retry() -> void:
	_ensure_retry_flow().maybe_show()


func _request_retry() -> void:
	_ensure_retry_flow().request_retry()


## 让靶子贴图与当前 TargetState 对齐：有靶子的格显示道具，没有的隐藏（训练靶子按章生成/回收）。
func _sync_target_visuals() -> void:
	if target_presenter == null or scenario == null or scenario.targets == null:
		return
	var remaining: Dictionary = {}
	for cell: Vector2i in scenario.targets.cells():
		remaining[cell] = true
	for entry: Variant in ((_level_meta.get("props", []) as Array)):
		if not (entry is Dictionary):
			continue
		var prop: Dictionary = entry as Dictionary
		if not str(prop.get("item", "")).contains("target"):
			continue
		var cell: Vector2i = Vector2i(int(prop.get("x", 0)), int(prop.get("y", 0)))
		if remaining.has(cell):
			target_presenter.on_spawned(cell)
		else:
			target_presenter.on_hidden(cell)


## 特训操作白名单变化：若当前正停在“被禁用”的我方单位回合，立刻结束它并推进到被特训者。
func _on_story_controlled_units(ids: Array) -> void:
	if session == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	if session.is_player_controlled(actor.unit_id):
		return
	if session.state() != BattleSession.State.WAITING_INPUT:
		return
	session.end_turn()
	_clear_selection()
	if driver != null:
		driver.kick()


func _refresh_skill_bar(actor: UnitState) -> void:
	# 防陈旧调用（用户 2026-12-06 报障：换人后技能栏还是上一个单位的，点一下移动才变）：
	# 技能结束回合时会 await 推进，推进完当前单位已经换人，再拿旧 actor 刷新就会把整排按钮改回上一个人。
	# 玩家看到的必须是「当前单位」的技能栏 —— 陈旧参数一律按当前单位处理，并留痕（不静默）。
	if actor != null and session != null:
		var current: UnitState = session.current_unit()
		if current != null and current.side == UnitState.Side.PLAYER and current.unit_id != actor.unit_id:
			push_warning("BattleScene: 技能栏收到陈旧单位 u%d（当前 u%d），按当前单位刷新" % [
				actor.unit_id, current.unit_id])
			actor = current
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
	inspect_mode = InspectModeClass.new()
	inspect_mode.setup(self)
	if hud.inspect_button != null:
		hud.inspect_toggle_pressed.connect(_on_inspect_toggle_pressed)
	if hud.ai_log_button != null:
		hud.ai_log_toggle_pressed.connect(_on_ai_log_toggle_pressed)
	hud.character_skill_toggled.connect(_on_character_skill_toggled)
	hero_portrait = hud.hero_portrait
	vitals_bars = hud.vitals_bars
	top_bar = hud.top_bar
	info_panel = hud.info_panel
	turn_order_bar = hud.turn_order_bar
	turn_banner = hud.turn_banner
	skill_bar = hud.skill_bar
	undo_button = hud.undo_button
	fx = hud.fx
	float_text = hud.float_text


## ---------------- 查看单位模式（只读，控制器：battle_inspect_mode.gd） ----------------

func is_inspect_mode_active() -> bool:
	return inspect_mode != null and inspect_mode.is_active()


func _on_inspect_toggle_pressed() -> void:
	if inspect_mode != null:
		inspect_mode.toggle()


func _on_character_skill_toggled(open: bool) -> void:
	if inspect_mode != null:
		inspect_mode.on_character_skill_toggled(open)


## 意图层直接调用 on_click 时也走查看语义（与鼠标路径一致）
func inspect_mode_inspect_cell(cell: Vector2i) -> bool:
	return bool(inspect_mode.inspect_cell(cell)) if inspect_mode != null else false


func _inspect_unit_at_screen(screen_pos: Vector2) -> bool:
	if inspect_mode == null or camera == null:
		return false
	var world: Vector2 = BoardInteraction.screen_to_world(screen_pos, camera.get_canvas_transform())
	return bool(inspect_mode.inspect_cell(BoardInteraction.cell_of(world)))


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