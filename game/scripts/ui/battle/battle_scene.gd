class_name BattleScene
extends Node2D

const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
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
@export_file("*.json") var scenario_path: String = "res://data/maps/skirmish_3v3_arena.json"
@export var player_color: Color = Color(0.35, 0.62, 0.95)
@export var enemy_color: Color = Color(0.92, 0.42, 0.35)

var terrain: TileMapLayer = null
var props_wall: TileMapLayer = null
var props_furniture: TileMapLayer = null
var props_plant: TileMapLayer = null
var board_view: BattleBoardView = null
## 大地图渲染层（MapRoot/MapView）；靶子被打掉时擦它的贴图
var map_view: MapView = null
var unit_layer: Node2D = null
var hud_label: Label = null
var camera: Camera2D = null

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
## 剧本（P0-4）：纯逻辑 runner + 世界适配器 + 表现层；三者只在场景里接线
var story_runner: StoryRunner = null
var story_adapter: StoryWorldAdapter = null
var story_def: ScriptDefinition = null
var story_view: StoryView = null
var _story_layer: CanvasLayer = null
## 关卡里 unit_id → config（F 交互要对上「vodyanitsa」这种名字）
var _unit_config: Dictionary = {}
## 战斗流程是否已开始（保证 battle_flow_started 只发一次）
var _flow_started: bool = false


## 大地图：数据 → GridState（逻辑）+ MapView（表现）。失败返回 null 并 push_error。
func _build_bigmap_grid() -> GridState:
	var map_data: MapData = MapData.from_json(map_path)
	if not map_data.is_clean():
		push_error("BattleScene: 地图数据有误 %s：%s" % [map_path, ", ".join(map_data.errors)])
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
	# 选人界面传来的一次性请求：覆盖本场景的关卡与地图（P2）。
	# 没有请求时行为逐字不变：level_id / map_path 仍是 @export 的值。
	if BattleRequestClass.has_pending():
		var request: Dictionary = BattleRequestClass.take()
		level_id = str(request.get("level_id", ""))
		map_path = str(request.get("map_path", ""))
		print("[战斗] 选人请求：关卡 %s 地图 %s 队伍 %d 人" % [level_id, map_path, (request.get("party", []) as Array).size()])
	var missing: Array[String] = []
	terrain = _bind("Terrain", terrain_path, missing) as TileMapLayer
	props_wall = _bind("PropsWall", props_wall_path, missing) as TileMapLayer
	props_furniture = _bind("PropsFurniture", props_furniture_path, missing) as TileMapLayer
	props_plant = _bind("PropsPlant", props_plant_path, missing) as TileMapLayer
	board_view = _bind("BoardView", board_view_path, missing) as BattleBoardView
	unit_layer = _bind("UnitViewLayer", unit_view_layer_path, missing) as Node2D
	fx_layer = _bind("FxLayer", fx_layer_path, missing) as Node2D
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
	if not scenario.adopt_grid(grid):
		push_error("BattleScene: 出生格不合法 %s" % str(scenario.errors))
		return
		return
	session = scenario.make_session()
	pathfinder = scenario.make_pathfinder()
	# 靶子被打掉：擦贴图 + 清占格（表现层只响应逻辑层信号，不反向改状态）
	if scenario.targets != null:
		scenario.targets.destroyed.connect(_on_target_destroyed)
	# ②.5 波次：关卡 JSON 的 waves → WaveDirector（纯状态机）→ WaveSpawner（装配/找格/登记）
	#   这里只放 trigger=start 的波；trigger=flow_start 要等第一个我方回合（见 _notify_flow_started）
	var level_data: Dictionary = ConfigLoader.read_json(scenario_path)
	var level_waves: Array = level_data.get("waves", []) if level_data.get("waves", []) is Array else []
	if not level_waves.is_empty():
		wave_director = WaveDirector.new()
		if wave_director.setup_from_waves(level_waves):
			wave_spawner = WaveSpawner.new()
			if wave_spawner.setup(wave_director, scenario, grid, session):
				wave_spawner.on_units_changed = Callable(self, "_on_wave_units_changed")
				wave_spawner.on_failed = Callable(self, "_on_wave_failed")
				wave_spawner.start()
				_refresh_wave_hud()
				# 还有波没入场 → 不能因为「场上没敌人」判胜
				session.set_pending_spawns(wave_director.remaining_wave_count())
			else:
				push_error("BattleScene: 波次适配器装配失败 %s" % str(wave_spawner.errors))
		else:
			push_error("BattleScene: 波次配置非法 %s" % str(wave_director.errors))

	# ②.6 剧本（P0-4）：关卡 script → ScriptDefinition → StoryRunner → StoryView
	_start_story(level_data)

	# ③ 行动来源：我方由玩家点，敌方由 AI
	player_source = PlayerActionSource.new()
	ai_source = AiActionSource.new(AiDriver.new(balance))

	# ④ 通用组件拿到真实引用：HUD 重挂一次（此时才有 session/scenario/grid）
	hud.setup(self, session, scenario, selection, grid, balance, hud_label, fx_layer)
	unit_views = BattleUnitViews.new()
	unit_views.setup(self, unit_layer, grid, pathfinder, _unit_views, _retreat_markers,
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
	_sync_view()
	print("[Innertest] 场景树就绪：%d 个约定节点全部命中" % _nodes.size())
	print("[Innertest] 棋盘 %d×%d" % [grid.get_grid_size().x, grid.get_grid_size().y])

	# ⑦ 相机：装配后立刻建，并跟随我方第一个可操作单位
	camera_controller = BattleCameraController.new()
	add_child(camera_controller)
	if camera_controller.setup(camera, grid, get_viewport_rect().size):
		get_viewport().size_changed.connect(func() -> void: camera_controller.set_view_size(get_viewport_rect().size))
	else:
		push_warning("BattleScene: 相机装配失败 %s" % str(camera_controller.errors))

	# ⑧ 推进到我方第一个可操作回合（`auto_advance=false` 时留给测试手动驱动）
	if auto_advance:
		_advance_until_player_turn()


# ---------------------------------------------------------------- 输入

## 输入路由在 battle_intents.gd（它本来就叫「意图层」）。
func _unhandled_input(event: InputEvent) -> void:
	# 剧本对话进行中：先吃掉输入（推进/跳过由 StoryView 处理），不让玩家点棋盘
	if story_view != null and story_view.is_busy():
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_F:
		_story_press_interact()
		return
	intents.on_input(event, camera)


# ---------------------------------------------------------------- 剧本

func _start_story(level_data: Dictionary) -> void:
	var raw: Variant = level_data.get("script", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return
	story_def = ScriptDefinition.from_dict(raw)
	if not story_def.is_valid():
		push_error("BattleScene: 剧本配置非法 %s" % str(story_def.errors))
		Reject.warn("剧本", "配置非法：%s" % str(story_def.errors))
		return
	_unit_config.clear()
	for unit: Dictionary in (level_data.get("units", []) as Array):
		_unit_config[int(unit.get("unit_id", 0))] = str(unit.get("config", ""))

	story_adapter = StoryWorldAdapter.new()
	if not story_adapter.setup(session, scenario, grid, wave_director):
		push_error("BattleScene: 剧本世界接口装配失败")
		return
	story_view = StoryView.new()
	_story_layer = CanvasLayer.new()
	_story_layer.name = "StoryLayer"
	_story_layer.layer = 20
	add_child(_story_layer)
	_story_layer.add_child(story_view)
	story_view.busy_changed.connect(func(busy: bool) -> void: story_adapter.set_dialogue_busy(busy))
	story_view.skip_requested.connect(_on_story_skip)

	# 剧本关：只有在 script.victory == "script" 时才关掉「全灭即胜」（第一章没有敌人，不能一进战斗就判胜）
	if str((raw as Dictionary).get("victory", "")) == "script":
		session.set_victory_enabled(false)
	story_runner = StoryRunner.new()
	if not story_runner.setup(story_def, story_adapter):
		push_error("BattleScene: 剧本运行时装配失败")
		return
	story_runner.action_requested.connect(_on_story_action)
	story_runner.chapter_started.connect(func(_id: String) -> void:
		story_adapter.reset_chapter()
		_set_hud("章节：%s" % _id))
	story_runner.finished.connect(func() -> void: _set_hud("剧本结束"))
	story_runner.stopped.connect(func(reason: String) -> void:
		push_error("StoryRunner: " + reason)
		_set_hud("[剧本] " + reason))
	story_runner.start()


func _on_story_action(action: Dictionary) -> void:
	var op: String = str(action.get("op", ""))
	match op:
		"say":
			story_view.show_line(str(action.get("speaker", "")), str(action.get("text", "")))
		"narrate":
			story_view.show_line("", str(action.get("text", "")))
		"objective_set":
			story_view.show_objective(str(action.get("text", "")))
		"objective_clear":
			story_view.hide_objective()
		"set_background":
			story_view.show_background(str(action.get("image", "")))
		"chapter_restart":
			story_view.hide_all()
		_:
			# 尚未实现的剧本动作：绝不静默（AGENTS §11）
			push_warning("BattleScene: 剧本动作未实现 %s" % op)
			Reject.warn("剧本", "动作未实现：%s" % op)
			_set_hud("[剧本] 动作未实现：%s" % op)


func _on_story_skip() -> void:
	if story_runner == null:
		return
	story_runner.skip_chapter()


## F 交互：把按键转成剧本能查询的「某单位与某目标的交互请求」
func _story_press_interact() -> void:
	if story_adapter == null or session == null or grid == null:
		return
	for from_unit: UnitState in session.units:
		if from_unit.side != UnitState.Side.PLAYER or from_unit.is_dead():
			continue
		var from_cell: Vector2i = grid.get_cell_of(from_unit.unit_id)
		for to_unit: UnitState in session.units:
			if to_unit.unit_id == from_unit.unit_id or to_unit.is_dead():
				continue
			var to_cell: Vector2i = grid.get_cell_of(to_unit.unit_id)
			if maxi(absi(from_cell.x - to_cell.x), absi(from_cell.y - to_cell.y)) > 2:
				continue
			story_adapter.note_interact(from_unit.unit_id, str(_unit_config.get(to_unit.unit_id, "")), "F")


## 玩家意图（点击 / 技能 / 结束回合 / 悔棋）：实现在 battle_intents.gd（TECH-01）。
## 场景保留同名入口 —— 输入分发与场景级测试都走这里，行为与拆分前一致。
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


func _present_enemy_shot() -> void: await presenter.present_enemy_shot()


func _finish_enemy_shot(hit: bool) -> void: presenter.finish_enemy_shot(hit)


func _begin_player_turn(actor: UnitState) -> void:
	presenter.begin_player_turn(actor)
	# 跟随：镜头对准当前我方单位（只在需要时才移动，见 focus_on 的钳制）
	if camera_controller != null and grid != null:
		camera_controller.focus_on(grid.get_cell_of(actor.unit_id))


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


func _move_view(unit_id: int) -> void: await unit_views.move_view(unit_id)


func _refresh_view(unit_id: int) -> void: unit_views.refresh(unit_id)


## 可走范围 / 棋盘反馈：实现在 battle_board_presenter.gd（TECH-01），这里是转发。
func _recompute_move_range(unit: UnitState) -> void: move_range = board.recompute_move_range(unit)


func _sync_view() -> void: board.sync_view(move_range)


func _cell_of_unit(unit_id: int) -> Vector2i: return unit_views.cell_of(unit_id)


## 以下 HUD 方法都是**转发**：装配与刷新实现在 battle_hud.gd（TECH-01）。
func _refresh_turn_order_bar() -> void: hud.refresh_turn_order_bar()


func _world_pos_of(unit_id: int) -> Vector2: return unit_views.world_pos(unit_id)
## 枪口世界坐标（UI-18：子弹必须从枪口出发，用户 2026-11-24 要求）
func _muzzle_pos_of(unit_id: int) -> Vector2: return unit_views.muzzle_pos(unit_id)


func _refresh_info_panel() -> void: hud.refresh_info_panel()


func _refresh_top_bar(actor: UnitState) -> void: hud.refresh_top_bar(actor)


## 进入战斗流程：由 BattlePresenter.begin_player_turn 调用（第一个我方回合）。
## 幂等 —— 每个我方回合都会进来，但只会触发一次；battle_flow_started 是留给后续剧本的挂点。
func _notify_flow_started() -> void:
	if _flow_started:
		return
	_flow_started = true
	battle_flow_started.emit()
	if wave_spawner != null and session != null:
		wave_spawner.notify_flow_started(session.round_number())
		_refresh_wave_hud()


## 波次单位生成后刷新单位视图与棋盘
## 波次生成失败：控制台（Reject）+ HUD 双通道，波次不推进（A-39 / §11）
## 靶子被打掉：逻辑层已经改了 TargetState，这里只做表现（擦贴图/清家具标记/提示）
func _on_target_destroyed(cell: Vector2i) -> void:
	if map_view != null:
		var erased: int = map_view.erase_prop_at(cell)
		if erased == 0:
			push_warning("BattleScene: 靶子 %s 没有对应贴图" % str(cell))
	if grid != null:
		grid.clear_prop(cell)
	_set_hud("靶子被打掉（还剩 %d 个）" % (scenario.targets.remaining() if scenario != null and scenario.targets != null else 0))
	_sync_view()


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
		hud.refresh_skill_bar(session.current_unit())


func _process(delta: float) -> void:
	if story_runner != null and story_adapter != null:
		story_adapter.tick(delta)
		story_runner.tick(delta)
	# 波次推进：不在播放/推进中时检查「波次清空 / 回合触发」
	if wave_spawner != null and driver != null and not driver.is_running() and session != null:
		wave_spawner.tick(session.round_number())
		session.set_pending_spawns(wave_director.remaining_wave_count())
		_refresh_wave_hud()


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
	_refresh_info_panel()
	_sync_view()


func _set_hud(text: String) -> void: hud.set_hud(text)


## 把 BattleHud 建出来的部件挂回场景字段：场景级测试会直接读 scene.hero_portrait / skill_bar 等，
## 所以这些引用**仍然公开在场景上**（单一来源仍是 hud 对象，这里只是别名）。
func _adopt_hud() -> void:
	hud.board_view = board_view
	hero_portrait = hud.hero_portrait
	vitals_bars = hud.vitals_bars
	top_bar = hud.top_bar
	info_panel = hud.info_panel
	turn_order_bar = hud.turn_order_bar
	turn_banner = hud.turn_banner
	skill_bar = hud.skill_bar
	undo_button = hud.undo_button
	fx = hud.fx


func _bind(label: String, path: NodePath, missing: Array[String]) -> Node:
	var node: Node = get_node_or_null(path)
	if node == null:
		missing.append("%s(%s)" % [label, str(path)])
	_nodes[label] = node
	return node