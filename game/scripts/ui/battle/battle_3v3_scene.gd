class_name Battle3v3Scene
extends Node2D
## 表现层：3 对 3 的自动演示战斗（AI 对 AI），把逻辑层的战斗画在手绘地图上。
##
## 数据流（全部单向，A-05 / §8.1）：
##   TileMapLayer(美术) --一次性读取--> GridState（棋盘状态唯一所有者）
##   JSON 部队配置 --BattleScenario--> UnitState / WeaponState
##   BattleSession + AiDriver --BattleFlow(--> BattleEvent)--> 本场景画表现
##
## 本脚本不修改任何逻辑状态：只读 GridState / UnitState，位置与血量变化都靠事件触发刷新。

const PLAYER_COLOR: Color = Color(0.35, 0.62, 0.95)
const ENEMY_COLOR: Color = Color(0.92, 0.42, 0.35)

# 依赖用 NodePath 显式指定（§8.4：@export 优先，禁止 "get_parent().get_parent()" 猜结构）。
# 注意：直接 @export 一个 Node 类型时，本版本中子场景实例化不会自动解析 NodePath，
# 所以在 _ready 里自己 get_node_or_null 一次 —— 路径仍来自编辑器，不是硬编码。
@export var terrain_path: NodePath = ^"Terrain"
## 物件层（墙 / 沙袋 / 家具 / 植物）。地表只提供地基，掩体与障碍在这些层（A-31）。
@export var props_wall_path: NodePath = ^"PropsWall"
@export var props_furniture_path: NodePath = ^"PropsFurniture"
@export var props_plant_path: NodePath = ^"PropsPlant"
@export var unit_layer_path: NodePath = ^"UnitLayer"
@export var hud_path: NodePath = ^"BattleHUD/Info"
@export_file("*.json") var scenario_path: String = "res://data/battles/skirmish_3v3_arena.json"
@export var step_delay: float = 0.05

var terrain_layer: TileMapLayer = null
var unit_layer: Node2D = null
var hud_label: Label = null

var grid: GridState = null
var scenario: BattleScenario = null
var session: BattleSession = null
var pathfinder: BattlePathfinder = null

var _unit_views: Dictionary = {}
var _flow: BattleFlow = null


func _ready() -> void:
	terrain_layer = get_node_or_null(terrain_path) as TileMapLayer
	unit_layer = get_node_or_null(unit_layer_path) as Node2D
	hud_label = get_node_or_null(hud_path) as Label
	if terrain_layer == null or unit_layer == null:
		push_error("Battle3v3Scene: terrain_layer / unit_layer 未绑定（检查 terrain_path / unit_layer_path）")
		return

	# ① 棋盘：从美术手绘的 TileMapLayer 读出唯一事实来源（地表层 + 三层物件）
	var props_layers: Array = []
	for path: NodePath in [props_wall_path, props_furniture_path, props_plant_path]:
		props_layers.append(get_node_or_null(path) as TileMapLayer)
	grid = TileMapBoardBuilder.build_layers([terrain_layer] + props_layers)
	var kinds: Dictionary = TileMapBoardBuilder.source_kinds_of(terrain_layer)

	# ② 部队：配置装配后，改用这块棋盘（出生格按配置里的 cell 重新落格）
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	scenario = BattleScenario.from_json(scenario_path, balance, registry)
	if scenario == null or scenario.has_errors():
		push_error("Battle3v3Scene: 部队装配失败 %s" % str(scenario.errors if scenario != null else "null"))
		return
	if not scenario.adopt_grid(grid):
		push_error("Battle3v3Scene: 出生格不合法 %s" % str(scenario.errors))

	# ③ 会话 / 寻路 / AI
	session = scenario.make_session()
	pathfinder = scenario.make_pathfinder()

	# ④ 视图（单位只读状态）
	_spawn_unit_views()

	# ⑤ 驱动
	# 用 AiActionSource 包一层：BattleFlow 不再认识 AiDriver（UI-01 插口）
	var ai: AiDriver = AiDriver.new(balance)
	_flow = BattleFlow.new()
	_flow.step_delay = step_delay
	_flow.setup(session, scenario, pathfinder, AiActionSource.new(ai))
	_flow.event_played.connect(_on_event)
	_flow.finished.connect(_on_finished)
	_flow.failed.connect(_on_failed)
	add_child(_flow)
	_update_hud("战斗开始")
	_flow.run()


# ---------------------------------------------------------------- 视图

func _spawn_unit_views() -> void:
	for unit: UnitState in scenario.units:
		var view: UnitView = UnitView.new()
		view.configure(unit, PLAYER_COLOR if unit.side == UnitState.Side.PLAYER else ENEMY_COLOR)
		view.position = BoardInteraction.cell_center(grid.get_cell_of(unit.unit_id))
		unit_layer.add_child(view)
		_unit_views[unit.unit_id] = view



func _refresh(unit_id: int) -> void:
	var view: UnitView = _unit_views.get(unit_id, null)
	if view != null:
		view.refresh()


# ---------------------------------------------------------------- 事件播放

func _on_event(event: BattleEvent) -> void:
	match event.kind:
		BattleEvent.Kind.ROUND_START:
			_update_hud("第 %d 大回合" % session.round_number())
		BattleEvent.Kind.TURN_START:
			_update_hud("轮到 u%d" % event.unit_id)
		BattleEvent.Kind.MOVED:
			_move_view(event.unit_id)
		BattleEvent.Kind.UNIT_EVACUATED, BattleEvent.Kind.UNIT_RETREATED, \
		BattleEvent.Kind.FORCED_RETREAT:
			# 已撤退/被撤走的单位从棋盘上直接消失（与 innertest 场景一致）
			_remove_gone_unit(event.unit_id)
		BattleEvent.Kind.DAMAGE_DEALT, BattleEvent.Kind.SHOT_RESOLVED, \
		BattleEvent.Kind.HEDIFF_DAMAGE, BattleEvent.Kind.SHIELD_BROKEN, \
		BattleEvent.Kind.ARMOR_PIERCED, BattleEvent.Kind.UNIT_DOWNED, \
		BattleEvent.Kind.UNIT_DIED, \
		BattleEvent.Kind.OVERWATCH_SET, BattleEvent.Kind.OVERWATCH_TRIGGERED:
			_refresh(event.unit_id)
			if event.other_id >= 0:
				_refresh(event.other_id)


## 离场单位：棋盘登记 + 寻路缓存 + 视图节点一起清掉。
func _remove_gone_unit(unit_id: int) -> void:
	if grid == null or not grid.has_unit(unit_id):
		return
	var cell: Vector2i = grid.get_cell_of(unit_id)
	grid.remove_unit(unit_id)
	if pathfinder != null:
		pathfinder.sync_cells([cell])
	var view: UnitView = _unit_views.get(unit_id, null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	_unit_views.erase(unit_id)
	# 原地留 `>>`：表示这里有人成功撤走
	var marker: RetreatMarker = RetreatMarker.new()
	marker.position = BoardInteraction.cell_center(cell)
	add_child(marker)


## 3v3 场景只观察（推进由 BattleSession 的驱动者负责），所以这里不 await：
## 补间本身就是「开着跑」的表现，不需要阻塞别的东西。
func _move_view(unit_id: int) -> void:
	var view: UnitView = _unit_views.get(unit_id, null)
	if view == null or grid == null:
		return
	view.move_to(BoardInteraction.cell_center(grid.get_cell_of(unit_id)))


func _on_finished(result_text: String) -> void:
	_update_hud("战斗结束：%s（%d 回合）" % [result_text, session.round_number()])
	print("[Battle3v3] 结束: %s, 回合 %d" % [result_text, session.round_number()])


func _on_failed(reason: String) -> void:
	_update_hud("推进失败：%s" % reason)
	push_error("[Battle3v3] %s" % reason)


func _update_hud(text: String) -> void:
	if hud_label != null:
		hud_label.text = "%s\n回合 %d｜当前 u%d" % [text, session.round_number() if session != null else 0,
			session.current_unit().unit_id if session != null and session.current_unit() != null else -1]
