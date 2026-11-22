class_name BattleSceneInnertest
extends Node2D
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
@export_file("*.json") var scenario_path: String = "res://data/battles/skirmish_3v3_arena.json"
@export var player_color: Color = Color(0.35, 0.62, 0.95)
@export var enemy_color: Color = Color(0.92, 0.42, 0.35)

var terrain: TileMapLayer = null
var props_wall: TileMapLayer = null
var props_furniture: TileMapLayer = null
var props_plant: TileMapLayer = null
var board_view: BattleBoardView = null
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
var skill_bar: SkillBar = null
var skill_panel: Control = null
## 上方当前操控角色栏（UI-09）：头像框 + 大头照 + HP/WILL 双条
## 上方角色栏的头像边长（96 × 1.8 ≈ 172；用户 2026-11-21 要求放大 80%）。
## 面板高度在 .tscn 里同步放大到 200，否则会顶出面板。
const AVATAR_SIDE: float = 172.0
## 双条区宽度
const VITALS_WIDTH: float = 360.0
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
var _undo_record: Dictionary = {}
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
var vitals_bars: VitalsBars = null
var top_bar: Control = null

var _unit_views: Dictionary = {}
var _nodes: Dictionary = {}


func _ready() -> void:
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
		push_error("BattleSceneInnertest: 约定节点缺失 %s（见 TASKS_BATTLE §1 / A-26）" % str(missing))
		return

	# 上方角色栏：在 BattleHUD/TopBar 里建头像 + 双条（.tscn 只提供 Panel 与 Hint）
	_build_top_bar()

	# 右方信息面板（UI-10）
	_build_info_panel()

	# 战斗反馈层（UI-12）：挂在 FxLayer 下
	_build_fx()

	# 左方行动轴（UI-13）
	_build_turn_order_bar()

	# 回合/阶段横幅（UI-14）
	_build_turn_banner()

	# 技能栏：挂在 BattleHUD/SkillBar 这个 Panel 下（节点由 .tscn 提供）
	skill_panel = get_node_or_null(^"BattleHUD/SkillBar") as Control
	if skill_panel != null:
		skill_bar = SkillBar.new()
		skill_bar.name = "SkillButtons"
		skill_panel.add_child(skill_bar)
		skill_bar.anchor_left = 0.0
		skill_bar.anchor_top = 0.0
		skill_bar.anchor_right = 1.0
		skill_bar.anchor_bottom = 1.0
		skill_bar.offset_left = 12.0
		skill_bar.offset_top = 34.0
		skill_bar.offset_right = -12.0
		skill_bar.offset_bottom = -8.0
		skill_bar.skill_pressed.connect(_on_skill_pressed)
		# 悔棋按钮：排在技能按钮之后（36×36，图标 undo.png）
		undo_button = BattleUndoButton.new()
		undo_button.name = "UndoButton"
		undo_button.undo_pressed.connect(_on_undo_pressed)
		skill_bar.add_child(undo_button)

	# ① 棋盘：地表层 + 三层物件一次性读成 GridState（类型与占格来自 asset_declarations.json）
	grid = TileMapBoardBuilder.build_layers([terrain, props_wall, props_furniture, props_plant])
	# Hediff 定义表（蹲伏用；数据在 data/hediffs/*.json）
	hediff_registry = HediffRegistry.new()
	if not hediff_registry.load_all():
		push_error("BattleSceneInnertest: Hediff 定义加载失败")
	if grid == null:
		push_error("BattleSceneInnertest: 从 Terrain 读不出棋盘")
		return

	# ② 部队 + 会话 + 寻路
	balance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	scenario = BattleScenario.from_json(scenario_path, balance, registry)
	if scenario == null or scenario.has_errors():
		push_error("BattleSceneInnertest: 部队装配失败 %s" % str(scenario.errors if scenario != null else "null"))
		return
	if not scenario.adopt_grid(grid):
		push_error("BattleSceneInnertest: 出生格不合法 %s" % str(scenario.errors))
		return
	session = scenario.make_session()
	pathfinder = scenario.make_pathfinder()

	# ③ 行动来源：我方由玩家点，敌方由 AI
	player_source = PlayerActionSource.new()
	ai_source = AiActionSource.new(AiDriver.new(balance))

	# ④ 视图
	_spawn_unit_views()
	_sync_view()
	print("[Innertest] 场景树就绪：%d 个约定节点全部命中" % _nodes.size())
	print("[Innertest] 棋盘 %d×%d" % [grid.get_grid_size().x, grid.get_grid_size().y])

	# ⑤ 推进到我方第一个可操作回合（`auto_advance=false` 时留给测试手动驱动）
	if auto_advance:
		_advance_until_player_turn()


# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
	if session == null:
		return
	if event is InputEventMouseMotion:
		var cell: Vector2i = BoardInteraction.cell_of(_world_of(event.position))
		selection.set_hover(cell)
		if board_view != null:
			board_view.set_hover(cell)
		return
	# 右键 / Esc = 结束当前单位回合（放弃剩余 AP）。
	# 技能栏（UI-08）做好前必须有这个入口：否则单位还剩 1 AP 时走完一步就无事可做 == 卡死。
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_RIGHT:
		_request_end_turn()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		_request_end_turn()
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_on_click(BoardInteraction.cell_of(_world_of(event.position)))


func _world_of(screen_pos: Vector2) -> Vector2:
	if camera == null:
		return screen_pos
	return BoardInteraction.screen_to_world(screen_pos, camera.get_canvas_transform())


func _on_click(cell: Vector2i) -> void:
	var result: ClickRouter.Result = ClickRouter.decide(cell, grid, scenario, selection, move_range)
	match result.pick:
		ClickRouter.Pick.SELECT_UNIT:
			var unit: UnitState = scenario.unit_by_id(result.unit_id)
			if selection.pick_unit(unit):
				_recompute_move_range(unit)
				_set_hud("选中 u%d（AP %d）" % [unit.unit_id, unit.get_ap()])
			_sync_view()
		ClickRouter.Pick.TARGET_ENEMY:
			var enemy: UnitState = scenario.unit_by_id(result.unit_id)
			if selection.pick_enemy(enemy):
				move_range = null
				_show_attack_preview(enemy)
			_refresh_info_panel()
			_sync_view()
		ClickRouter.Pick.CONFIRM_TARGET:
			# 再点一次同一个敌人 = 确认开火（临时交互；正式按钮在技能栏 UI-08）
			var enemy2: UnitState = scenario.unit_by_id(result.unit_id)
			var actor_now: UnitState = session.current_unit()
			var weapon_now: WeaponState = null
			if actor_now != null:
				weapon_now = scenario.main_weapon_of(actor_now.unit_id)
			_try_attack(enemy2, weapon_now)
		ClickRouter.Pick.MOVE_TO:
			_try_move(cell)
		_:
			_clear_selection()


## 选中敌人时把命中/伤害预判显示到 HUD（正式排版在 UI-10 的信息面板）。
func _show_attack_preview(enemy: UnitState) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or balance == null or enemy == null:
		return
	var preview: AttackPreview = AttackPreview.compute(
		actor, enemy, scenario.main_weapon_of(actor.unit_id), grid, balance)
	# 探身箭头（R-46）：把「往哪个方向探出身」画在棋盘上
	_set_peek_arrow(preview)
	var lines: PackedStringArray = preview.describe()
	var head: String = lines[0] if lines.size() > 0 else "-"
	_set_hud("目标 u%d｜%s" % [enemy.unit_id, head])
	print("[Innertest] 预判 u%d -> u%d：%s" % [actor.unit_id, enemy.unit_id, ", ".join(lines)])


## 确认开火：先过一遍预判（不合法就只报原因、不提交），再构造 AttackAction 交给玩家来源。
## 放弃剩余 AP、结束当前单位回合。（临时入口：右键 / Esc；正式按钮在 UI-08 技能栏）
func _request_end_turn() -> void:
	if session == null or session.is_over():
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	player_source.request_end_turn()
	_clear_selection()
	_advance_until_player_turn()


# ---------------------------------------------------------------- 技能栏分发（UI-08）

func _on_skill_pressed(id: StringName) -> void:
	if session == null or session.is_over():
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	match id:
		SkillCatalog.END_TURN:
			_request_end_turn()
		SkillCatalog.WAIT:
			_do_wait()
		SkillCatalog.RELOAD:
			_do_skill_action(SkillCommit.build_reload(
				actor, scenario.main_weapon_of(actor.unit_id), session.event_sink()))
		SkillCatalog.OVERWATCH:
			_do_skill_action(SkillCommit.build_overwatch(
				actor, scenario.main_weapon_of(actor.unit_id), grid, balance,
				session.rng, scenario.lookup(), session.register_reaction, session.event_sink()))
		SkillCatalog.MAIN_FIRE:
			_try_attack_selected(scenario.main_weapon_of(actor.unit_id))
		SkillCatalog.MELEE_FIRE:
			_try_attack_selected(_melee_weapon_of(actor))
		SkillCatalog.SUB_FIRE:
			# 副武器射击：1 AP、不结束回合（R-27 / UI-22）
			_try_attack_selected(scenario.side_weapon_of(actor.unit_id), ApEconomy.minor_action_cost())
		SkillCatalog.CROUCH:
			_do_skill_action(SkillCommit.build_crouch(
				actor, scenario.main_weapon_of(actor.unit_id), hediff_registry, session.event_sink()))
		SkillCatalog.RESCUE:
			_do_assist_retreat(actor)
		SkillCatalog.MOVE:
			_begin_player_turn(actor)
		_:
			push_warning("[Innertest] 技能 %s 未接线" % id)


## 把玩家提交的技能行动交给 session，然后推到我方下一个回合。
func _do_skill_action(action: BattleAction) -> void:
	if action == null:
		_set_hud("技能不可用")
		return
	player_source.push_action(action)
	_clear_selection()
	_advance_until_player_turn()


## 等待：0 AP，把自己推到本大回合行动轴末端（R-28）。
func _do_wait() -> void:
	if not session.wait_current():
		_set_hud("现在不能等待")
		return
	_clear_selection()
	_advance_until_player_turn()


## 技能栏的「开火」需要先选定目标（左键点敌人）。
func _try_attack_selected(weapon: WeaponState, cost: ApEconomy.Cost = null) -> void:
	if selection.mode != SelectionState.Mode.ATTACK_TARGET or selection.target_unit_id < 0:
		_set_hud("先用左键点一个敌人选定目标")
		return
	var enemy: UnitState = scenario.unit_by_id(selection.target_unit_id)
	if enemy == null:
		_set_hud("目标已不在了")
		return
	_try_attack(enemy, weapon, cost)


## 协助撤退（UI-21）：找相邻 8 格内**倒地的队友**，把人撤走。
func _do_assist_retreat(actor: UnitState) -> void:
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var target: UnitState = null
	var downed_total: int = 0
	var nearest_distance: int = 9999
	var off_board: int = 0
	for unit: UnitState in scenario.units:
		if unit.side != actor.side or unit.unit_id == actor.unit_id:
			continue
		if not unit.is_downed():
			continue
		downed_total += 1
		if not grid.has_unit(unit.unit_id):
			off_board += 1
			continue
		var distance: int = BoardMetrics.chebyshev(actor_cell, grid.get_cell_of(unit.unit_id))
		nearest_distance = mini(nearest_distance, distance)
		print("[Innertest] 倒地队友 u%d 在 %s，与 u%d 相距 %d 格" % [
			unit.unit_id, str(grid.get_cell_of(unit.unit_id)), actor.unit_id, distance])
		if target == null and distance <= 1:
			target = unit
	if target == null:
		# 把「为什么不行」说清楚：没有倒地者 / 不在棋盘上 / 只是不相邻
		var reason: String = "暂无倒地的队友"
		if downed_total > 0 and off_board == downed_total:
			reason = "倒地的队友不在棋盘上"
		elif downed_total > 0 and nearest_distance != 9999:
			reason = "最近的倒地队友在 %d 格外（需相邻 8 格）" % nearest_distance
		_set_hud("不能协助撤退：%s" % reason)
		print("[Innertest] 协助撤退被拒：%s（倒地 %d 人，棋盘外 %d 人）" % [
			reason, downed_total, off_board])
		return
	_do_skill_action(SkillCommit.build_assist_retreat(actor, target, grid, session.event_sink()))


## 该单位手上的近战武器（主/副里找），没有则 null。
func _melee_weapon_of(unit: UnitState) -> WeaponState:
	for weapon: WeaponState in [
			scenario.main_weapon_of(unit.unit_id), scenario.side_weapon_of(unit.unit_id)]:
		if weapon != null and weapon.definition != null and weapon.definition.is_melee():
			return weapon
	return null


func _try_attack(enemy: UnitState, weapon: WeaponState, cost: ApEconomy.Cost = null) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		_clear_selection()
		return
	var preview: AttackPreview = AttackPreview.compute(actor, enemy, weapon, grid, balance)
	if not preview.legal:
		_set_hud("不能开火：%s（%s，当前 %d 格）" % [
			AttackPreview.reason_text(preview.reject_reason), preview.weapon_text(), preview.grid_distance])
		print("[Innertest] 开火被拒：%s" % preview.reject_reason)
		_clear_selection()
		return
	# 我方开火前的表现（准星 + 开火线条），必须在提交行动之前播完
	await _present_player_shot(enemy, preview)
	var attack: AttackAction = AttackCommit.build(
		actor, enemy, weapon, grid, balance,
		session.rng, session.event_sink(), Callable(session, "broadcast_damage_will"), cost)
	if attack == null:
		_clear_selection()
		return
	var hp_before: int = enemy.get_hp()
	player_source.push_action(attack)
	_clear_selection()
	_advance_until_player_turn()
	# 必须把结果说给玩家听：否则「打空了」和「指令没执行」看起来一模一样
	var dealt: int = hp_before - enemy.get_hp()
	_refresh_top_bar(session.current_unit())
	_refresh_info_panel()
	if dealt > 0:
		_set_hud("命中 u%d：造成 %d 伤害，剩 %d/%d HP" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
		print("[Innertest] 开火命中 u%d：%d 伤害，剩 %d/%d" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
	else:
		if fx != null:
			fx.spawn_miss(_world_pos_of(enemy.unit_id))
		_set_hud("打空：%s 未造成伤害（AP 已用光）" % weapon.definition.display_name)
		print("[Innertest] 打空：u%d 未受伤" % enemy.unit_id)


func _try_move(cell: Vector2i) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		_clear_selection()
		return
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var path: Array[Vector2i] = pathfinder.find_path(from_cell, cell)
	var action: MoveAction = MoveCommit.build(actor, path, grid, pathfinder)
	if action == null:
		_clear_selection()
		return
	# 记录「上一步移动」，供悔棋使用（AP 取移动前的值）
	_undo_record = {
		"unit_id": actor.unit_id,
		"from_cell": from_cell,
		"to_cell": cell,
		"ap_before": actor.get_ap(),
	}
	player_source.push_action(action)
	_clear_selection()
	_advance_until_player_turn()


## 现在能不能悔棋。规则（用户 2026-11-21）：走完之后**还有 AP**（回合没结束）才可以。
func can_undo() -> bool:
	if _undo_record.is_empty() or session == null:
		return false
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return false
	if actor.unit_id != int(_undo_record["unit_id"]):
		return false   # 已经换人了（走完就结束回合的情况）
	if actor.get_ap() <= 0:
		return false   # 理论上不会再出现，留作双保险
	if grid.get_cell_of(actor.unit_id) != Vector2i(_undo_record["to_cell"]):
		return false   # 又走/动过，记录已失效
	return true


## 悔棋不可用的原因（给按钮提示与日志用）。
func undo_blocked_reason() -> String:
	if _undo_record.is_empty():
		return "还没有移动过"
	var actor: UnitState = session.current_unit()
	if actor == null:
		return "当前没有行动单位"
	if actor.unit_id != int(_undo_record["unit_id"]):
		return "那一步之后回合已结束"
	if actor.get_ap() <= 0:
		return "AP 已耗尽"
	if grid.get_cell_of(actor.unit_id) != Vector2i(_undo_record["to_cell"]):
		return "之后又行动过了"
	return ""


## 执行悔棋：放回原格 + 还原 AP，然后推进（视图会跟着走回去）。
func _try_undo() -> void:
	if not can_undo():
		_set_hud("不能悔棋：%s" % undo_blocked_reason())
		print("[Innertest] 悔棋被拒：%s" % undo_blocked_reason())
		_refresh_undo_button()
		return
	var unit_id: int = int(_undo_record["unit_id"])
	var from_cell: Vector2i = _undo_record["from_cell"]
	var to_cell: Vector2i = _undo_record["to_cell"]
	var ap_before: int = int(_undo_record["ap_before"])
	var unit: UnitState = scenario.unit_by_id(unit_id)
	# 走 MoveCommit：落格与寻路拓扑同步只有那一个入口（否则悔棋后那格不可再走）
	var action: UndoMoveAction = MoveCommit.build_undo(
		unit, from_cell, to_cell, ap_before, grid, pathfinder)
	if action == null:
		_set_hud("悔棋失败：单位不在了")
		_refresh_undo_button()
		return
	_undo_record = {}
	player_source.push_action(action)
	_clear_selection()
	_set_hud("悔棋：u%d 退回 %s（AP 还原为 %d）" % [unit_id, str(from_cell), ap_before])
	print("[Innertest] 悔棋：u%d 退回 %s，AP=%d" % [unit_id, str(from_cell), ap_before])
	_advance_until_player_turn()


func _on_undo_pressed() -> void:
	_try_undo()


## 按当前局面刷新悔棋按钮的可用性。
func _refresh_undo_button() -> void:
	if undo_button == null:
		return
	undo_button.set_availability(can_undo(), undo_blocked_reason())


# ---------------------------------------------------------------- 推进（表现层驱动）

## 推进循环是否正在跑（测试需要等它停下来，避免手动调表现层的用例被插队）。
var advance_busy: bool = false
## 进场是否自动开跑推进循环。测试要「手动驱动表现层」时置 false，
## 否则场景自己的推进会插进来，污染展示顺序（踩过一次）。
var auto_advance: bool = true


## 一直推进到「轮到某个我方单位且等输入」为止；期间 AI 单位自己行动。
## 外层包一层 `advance_busy`，让测试能可靠地「等推进结束」。
func _advance_until_player_turn() -> void:
	advance_busy = true
	await _advance_until_player_turn_impl()
	advance_busy = false


func _advance_until_player_turn_impl() -> void:
	for _i: int in 800:
		var state: int = session.advance()
		await _play_events()
		# 关键：逻辑每前进一步，都先让视图把走位动画播完再继续
		# （玩家走位没有 MOVED 事件，只能靠这一步补齐）
		_sync_gone_units()
		await _sync_unit_positions()
		# 敌方那一枪刚结算完：没打中就补 MISS（顺序上在准星/虚线之后）
		if _pending_enemy_target >= 0:
			_finish_enemy_shot(_pending_enemy_hit)
			_log_step("enemy_shot_resolved")
		if state == BattleSession.State.BATTLE_OVER:
			await _sync_unit_positions()
			_refresh_top_bar(session.current_unit())
			_set_hud("战斗结束：%s" % session.over_text())
			return
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			session.end_turn()
			continue
		if actor.side == UnitState.Side.PLAYER:
			# 玩家有排队的意图（待提交行动 / 请求结束回合）→ **必须在这里交给 session**，
			# 否则意图只会躺在 PlayerActionSource 里，单位永远不动（UI-04b 的 bug 就出在这）。
			if player_source.has_pending_action() or player_source.is_end_requested():
				var submitted: bool = player_source.submit_next(session, scenario, pathfinder)
				_clear_selection()
				if not submitted:
					session.end_turn()
				continue
			# 没有意图 → 停下来等点击
			await _sync_unit_positions()
			_begin_player_turn(actor)
			return
		# 敌方：AI 行动，没提交就结束回合
		if not ai_source.submit_next(session, scenario, pathfinder):
			session.end_turn()
			continue
		# UI-12-B 第 4 条：**先出准星、等 1 秒、再结算**。
		# 注意：行动此刻已 submit 但**尚未 advance**，所以这 1 秒是真正的「开火前」。
		await _present_enemy_shot()
		continue
	_set_hud("推进步数超限（疑似死循环）")


## 瞄准线该从哪一格画出去。
## **探身（R-46）时必须用判定格**：敌方站在掩体后、原位置没有 LoS 时会自动探身到掩体另一侧，
## 若仍从站位画线，线会显示为受阻（红），但那一枪其实是合法的 —— 用户 2026-11-21 报的
## 当前选中局面下的开火预判（锁定敌人时才有）。`_sync_view()` 用它决定线的起点。
func _preview_for_selection() -> AttackPreview:
	if selection.mode != SelectionState.Mode.ATTACK_TARGET or selection.target_unit_id < 0:
		return null
	var actor: UnitState = session.current_unit()
	if actor == null:
		return null
	var target: UnitState = scenario.unit_by_id(selection.target_unit_id)
	if target == null:
		return null
	return AttackPreview.compute(actor, target, scenario.main_weapon_of(actor.unit_id), grid, balance)


## 瞄准线该画到哪一格。**防守方在探身（R-47 监视暴露）时用它的判定位置**：
## 那一枪是冲着露出来的那格打的，画到真实站位就会「被掩体挡住」（红）却仍然命中。
func aim_line_target(preview: AttackPreview, defender_cell: Vector2i) -> Vector2i:
	if preview != null and preview.target_peeking \
			and preview.target_judgement_cell != BoardInteraction.OUT_OF_BOUNDS:
		return preview.target_judgement_cell
	return defender_cell


## 瞄准线该从哪一格画出去。
func aim_line_origin(preview: AttackPreview, attacker_cell: Vector2i) -> Vector2i:
	if preview != null and preview.used_peek \
			and preview.judgement_cell != BoardInteraction.OUT_OF_BOUNDS:
		return preview.judgement_cell
	return attacker_cell


## 我方开火**前的表现序列**（与敌方同款，用户 2026-11-21 要求）：
##   ① 准星套在**敌方**身上（图标用 `ui/button/overwatch.png` 红色十字）
##   ② 从我方站位拉一条虚线到敌方
##   ③ 停留 `player_shot_seconds` 秒
##   ④ 清掉，随后提交行动 → 结算 → 飘字落在敌方身上
##
## `pacing_enabled=false` 或 `player_shot_seconds <= 0` 时整段跳过且不 await（测试保持同步）。
func _present_player_shot(target: UnitState, preview: AttackPreview = null) -> void:
	if not pacing_enabled or player_shot_seconds <= 0.0 or fx == null:
		return
	if target == null:
		return
	var attacker: UnitState = session.current_unit()
	if attacker == null:
		return

	# ① 准星：指出「我要打谁」
	if not fx.show_player_aim(_world_pos_of(target.unit_id)):
		return
	_log_step("player_aim")

	# ② 开火线条：从我方实际站位拉向目标（阻挡段同样标红）
	var delay: float = clampf(player_shot_line_delay, 0.0, player_shot_seconds)
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var attacker_cell: Vector2i = _cell_of_unit(attacker.unit_id)
	var target_cell: Vector2i = _cell_of_unit(target.unit_id)
	var line_from: Vector2i = aim_line_origin(preview, attacker_cell)
	var line_to: Vector2i = aim_line_target(preview, target_cell)
	if board_view != null and line_from != BoardInteraction.OUT_OF_BOUNDS \
			and line_to != BoardInteraction.OUT_OF_BOUNDS:
		board_view.set_aim_line(line_from, line_to,
			AimLine.blocked_ranges(line_from, line_to, Callable(grid, "cell_kind_at")))
		if line_from != attacker_cell:
			board_view.set_peek_arrow(attacker_cell, line_from)
		_log_step("player_aim_line")
		_warn_if_legal_shot_shows_blocked(preview, line_from, line_to)

	# ③ 剩余停留
	var remain: float = player_shot_seconds - delay
	if remain > 0.0:
		await get_tree().create_timer(remain).timeout

	# ④ 收干净再提交，避免虚线残留
	if fx != null:
		fx.clear_enemy_aim()
	if board_view != null:
		board_view.set_aim_line(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS, [] as Array[Vector2])
		board_view.set_peek_arrow(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	_log_step("player_aim_clear")


## 敌方开火**前的表现序列**（用户 2026-11-21 指定的顺序）：
##   ① 准星套在被瞄准的我方单位上
##   ② 从敌方站位拉一条瞄准虚线到该单位
##   ③ 等待（总计 `enemy_aim_seconds` 秒）
##   ④ 清掉准星与虚线，随后由推进循环 `advance()` 结算 -> 飘字（第 4 步）
##
## 这些都发生在「行动已 submit、尚未 advance」之间，所以是真正的**开火前**。
## `enemy_aim_seconds <= 0` 时整段跳过且**不 await** —— 测试靠这个保持同步推进。
func _present_enemy_shot() -> void:
	if enemy_aim_seconds <= 0.0 or fx == null or ai_source == null:
		return
	var decision: AiDecision = ai_source.last_decision
	if decision == null or decision.kind != AiDecision.Kind.ATTACK:
		return
	var target_id: int = decision.target_unit_id
	var attacker: UnitState = session.current_unit()
	if attacker == null or target_id < 0:
		return

	# ① 准星：先让玩家看到「谁要被打了」
	var target_pos: Vector2 = _world_pos_of(target_id)
	if not fx.show_enemy_aim(target_pos):
		return
	_log_step("enemy_aim")
	_pending_enemy_target = target_id
	_pending_enemy_hit = false

	# ② 敌方瞄准虚线：从敌方实际站位拉到我方单位（阻挡段同样标红）
	var delay: float = clampf(enemy_aim_line_delay, 0.0, enemy_aim_seconds)
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var attacker_cell: Vector2i = _cell_of_unit(attacker.unit_id)
	var target_cell: Vector2i = _cell_of_unit(target_id)
	# 探身时线从**判定格**出发（否则会出现「红线却打中」）
	var enemy_preview: AttackPreview = null
	var target_unit: UnitState = scenario.unit_by_id(target_id)
	if target_unit != null:
		enemy_preview = AttackPreview.compute(
			attacker, target_unit, scenario.main_weapon_of(attacker.unit_id), grid, balance)
	var line_from: Vector2i = aim_line_origin(enemy_preview, attacker_cell)
	var line_to: Vector2i = aim_line_target(enemy_preview, target_cell)
	if board_view != null and line_from != BoardInteraction.OUT_OF_BOUNDS \
			and line_to != BoardInteraction.OUT_OF_BOUNDS:
		board_view.set_aim_line(line_from, line_to,
			AimLine.blocked_ranges(line_from, line_to, Callable(grid, "cell_kind_at")))
		if line_from != attacker_cell:
			# 敌方探身：用同一根箭头表示「他往哪一侧探出去打」
			board_view.set_peek_arrow(attacker_cell, line_from)
		_log_step("enemy_aim_line")
		_warn_if_legal_shot_shows_blocked(enemy_preview, line_from, line_to)

	# ③ 剩余时间：让准星与虚线一起停留，够看清
	var remain: float = enemy_aim_seconds - delay
	if remain > 0.0:
		await get_tree().create_timer(remain).timeout

	# ④ 收干净再结算（否则虚线会残留到下一段表现里）
	if fx != null:
		fx.clear_enemy_aim()
	if board_view != null:
		board_view.set_aim_line(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS, [] as Array[Vector2])
		board_view.set_peek_arrow(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	_log_step("enemy_aim_clear")


## 敌方那一枪结算完后调用：没打中（或 0 伤害）就补一个 MISS，
## 避免「准星出现了、却什么都没发生」这种更难看的情况。
func _finish_enemy_shot(hit: bool) -> void:
	if _pending_enemy_target < 0:
		return
	if not hit and fx != null:
		fx.spawn_miss(_world_pos_of(_pending_enemy_target))
	_pending_enemy_target = -1
	_pending_enemy_hit = false


## 不变量自检：**合法的一枪不该显示成「被挡住」**。
## 万一以后有人改了 LoS / 探身 / 画线起点，这里会立刻在编辑器里报警。
func _warn_if_legal_shot_shows_blocked(
	preview: AttackPreview, line_from: Vector2i, line_to: Vector2i) -> void:
	if preview == null or not preview.legal:
		return
	var red: Array[Vector2] = AimLine.blocked_ranges(
		line_from, line_to, Callable(grid, "cell_kind_at"))
	if not red.is_empty():
		push_warning("瞄准线显示受阻（%d 段红）但这一枪合法：from=%s to=%s peek(attacker)=%s peek(target)=%s" % [
			red.size(), str(line_from), str(line_to),
			str(preview.used_peek), str(preview.target_peeking)])


## 表现步骤日志（诊断/测试用）：验证「准星 → 虚线 → 飘字」的时间轴顺序。
func _log_step(step: String) -> void:
	presentation_log.append(step)
	if presentation_log.size() > 32:
		presentation_log.remove_at(0)


## 我方回合开始：自动选中当前单位并算出行棋范围（F6 打开就能看到范围）。
func _begin_player_turn(actor: UnitState) -> void:
	selection.pick_unit(actor)
	_recompute_move_range(actor)
	_refresh_skill_bar(actor)
	_refresh_top_bar(actor)
	_refresh_info_panel()
	_refresh_undo_button()
	_set_hud("我方 u%d 的回合（AP %d，速度 %d）｜左键走/点敌人开火，右键或 Esc 结束回合" % [
		actor.unit_id, actor.get_ap(), actor.attributes.get_final_int(AttributeSet.SPEED)])
	_sync_view()
	# headless 冒烟验证用：能打印出这行就说明「推进到玩家回合」这条链是通的
	print("[Innertest] 轮到我方 u%d（AP %d，可达格 %d）" % [
		actor.unit_id, actor.get_ap(), 0 if move_range == null else move_range.count()])


func _play_events() -> void:
	for event: BattleEvent in session.drain_events():
		match event.kind:
			BattleEvent.Kind.ROUND_START:
				_refresh_turn_order_bar()
				if turn_banner != null:
					turn_banner.show_round(int(round(event.amount)))
			BattleEvent.Kind.TURN_START:
				_refresh_turn_order_bar()
				var started: UnitState = scenario.unit_by_id(event.unit_id)
				if turn_banner != null and started != null:
					turn_banner.show_turn(scenario.name_of(event.unit_id), started.side)
			BattleEvent.Kind.ROUND_END, BattleEvent.Kind.TURN_END:
				_refresh_turn_order_bar()
			BattleEvent.Kind.MOVED:
				# 关键：等走位动画播完，再处理同一批里的后续事件
				await _move_view(event.unit_id)
			BattleEvent.Kind.UNIT_EVACUATED, BattleEvent.Kind.UNIT_RETREATED, \
			BattleEvent.Kind.FORCED_RETREAT:
				# 用户 2026-11-21：已撤退/被撤走的小人要从棋盘上**直接消失**
				_remove_gone_unit(event.unit_id)
				_refresh_view(event.unit_id)
			BattleEvent.Kind.DAMAGE_DEALT, BattleEvent.Kind.SHIELD_BROKEN, \
			BattleEvent.Kind.ARMOR_PIERCED, BattleEvent.Kind.UNIT_DOWNED, \
			BattleEvent.Kind.UNIT_DIED, \
			BattleEvent.Kind.OVERWATCH_SET, BattleEvent.Kind.OVERWATCH_TRIGGERED:
				_refresh_view(event.unit_id)
				if event.other_id >= 0:
					_refresh_view(event.other_id)
				# UI-12：飘字落在**受影响单位**身上（DAMAGE_DEALT 的 unit_id 是攻击者，other_id 才是目标）
				var affected: int = event.other_id if event.other_id >= 0 else event.unit_id
				if fx != null:
					fx.handle_event(event.kind, event.amount, _world_pos_of(affected))
				# 敌方那一枪到底打中没有：命中才会有正伤害事件
				if event.kind == BattleEvent.Kind.DAMAGE_DEALT and event.amount > 0.0 \
						and _pending_enemy_target >= 0 && affected == _pending_enemy_target:
					_pending_enemy_hit = true


# ---------------------------------------------------------------- 视图

func _spawn_unit_views() -> void:
	for unit: UnitState in scenario.units:
		var view: UnitView = UnitView.new()
		view.configure(unit, player_color if unit.side == UnitState.Side.PLAYER else enemy_color)
		view.snap_to(BoardInteraction.cell_center(grid.get_cell_of(unit.unit_id)))
		unit_layer.add_child(view)
		_unit_views[unit.unit_id] = view


## 把一个「已经不在棋盘上」的单位彻底移除：棋盘登记 + 寻路缓存 + 视图节点。
## 注意寻路缓存也要同步，否则那格会被当成有人占着（悔棋踩过同类坑）。
func _remove_gone_unit(unit_id: int) -> void:
	if not grid.has_unit(unit_id):
		return
	var cell: Vector2i = grid.get_cell_of(unit_id)
	grid.remove_unit(unit_id)
	if pathfinder != null:
		pathfinder.sync_cells([cell])
	var view: UnitView = _unit_views.get(unit_id, null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	_unit_views.erase(unit_id)
	# 原地留一个 `>>` 标记，表示「这里有人成功撤走」
	_spawn_retreat_marker(cell)
	print("[Innertest] u%d 已离场，从棋盘移除，%s 处留 >> 标记" % [unit_id, str(cell)])


## 在某个格子放一个撤退标记（重复放会覆盖，不会叠）。
func _spawn_retreat_marker(cell: Vector2i) -> void:
	if unit_layer == null:
		return
	_remove_retreat_marker_at(cell)
	var marker: RetreatMarker = RetreatMarker.new()
	marker.name = "RetreatMarker_%d_%d" % [cell.x, cell.y]
	marker.position = BoardInteraction.cell_center(cell)
	unit_layer.add_child(marker)
	_retreat_markers.append(marker)


## 该格是否有撤退标记（测试用）。
func has_retreat_marker_at(cell: Vector2i) -> bool:
	var target: Vector2 = BoardInteraction.cell_center(cell)
	for marker: Node2D in _retreat_markers:
		if is_instance_valid(marker) and marker.position.is_equal_approx(target):
			return true
	return false


func retreat_marker_count() -> int:
	var count: int = 0
	for marker: Node2D in _retreat_markers:
		if is_instance_valid(marker):
			count += 1
	return count


func _remove_retreat_marker_at(cell: Vector2i) -> void:
	var target: Vector2 = BoardInteraction.cell_center(cell)
	for index: int in range(_retreat_markers.size() - 1, -1, -1):
		var marker: Node2D = _retreat_markers[index]
		if is_instance_valid(marker) and marker.position.is_equal_approx(target):
			marker.queue_free()
			_retreat_markers.remove_at(index)


## 兜底：任何「已撤退但还留在棋盘上」的单位都补一次移除
## （撤离不一定有事件，比如直接调用 `evacuate()` 的路径）。
func _sync_gone_units() -> void:
	for unit: UnitState in scenario.units:
		if unit.is_retreating() and grid.has_unit(unit.unit_id):
			_remove_gone_unit(unit.unit_id)


## 把「逻辑位置」同步到视图。**会 await 走位补间**，所以调用方必须 await 它。
##
## 为什么必须靠它而不是只靠 MOVED 事件：**`MoveAction` 自己不产出 MOVED**
## （只有 `AiDriver` 在提交后补发一条），玩家走位根本收不到任何信号。
## 上一版把它写成不等补间，于是逻辑已经到敌方开火、视图还在原地，
## 造成「先准星+虚线+飘字，最后小人瞬移过去」——就是用户报的那个 bug。
func _sync_unit_positions() -> void:
	for unit_id: int in _unit_views.keys():
		var view: UnitView = _unit_views[unit_id]
		if view == null or not is_instance_valid(view) or not grid.has_unit(unit_id):
			continue
		var target: Vector2 = BoardInteraction.cell_center(grid.get_cell_of(unit_id))
		# 比「目标位置」而不是「当前位置」：补间进行中当前位置必然不等于终点，
		# 按当前位置比较会每次推进都新建一个 tween，叠在一起互相拉扯。
		if view.target_position() == target:
			# 已经在往这里移动：必须把这段补间也等完，否则「await 了却没等」
			if pacing_enabled:
				await view.await_move()
			continue
		if not pacing_enabled:
			view.snap_to(target)
			continue
		_log_step("move_sync")   # 走位动画开始被等待（顺序断言用）
		await view.move_to(target, move_seconds)


## 把单位视图移到它在棋盘上的格子。**有节奏时会被 await**：
## 走位动画播完才继续推进 —— 否则会出现「准星先出现在目标格、小人还在原地、然后瞬移并扣血」。
func _move_view(unit_id: int) -> void:
	var view: UnitView = _unit_views.get(unit_id, null)
	if view == null:
		return
	var target: Vector2 = BoardInteraction.cell_center(grid.get_cell_of(unit_id))
	if not pacing_enabled:
		view.snap_to(target)
		return
	if view.target_position() == target and view.position.is_equal_approx(target):
		return
	await view.move_to(target, move_seconds)


func _refresh_view(unit_id: int) -> void:
	var view: UnitView = _unit_views.get(unit_id, null)
	if view != null:
		view.refresh()


func _recompute_move_range(unit: UnitState) -> void:
	if unit == null:
		move_range = null
		return
	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED)
	move_range = MoveRange.compute(
		pathfinder, grid.get_cell_of(unit.unit_id), speed, unit.get_ap())


func _sync_view() -> void:
	if board_view == null:
		return
	var show_range: bool = selection.mode == SelectionState.Mode.UNIT \
			and move_range != null
	# 传入本单位所站格：描边要把它一起包住（只影响绘制集合）
	board_view.set_move_range(move_range if show_range else null,
		_cell_of_unit(selection.selected_unit_id))
	board_view.set_selected(_cell_of_unit(selection.selected_unit_id))
	board_view.set_target(_cell_of_unit(selection.target_unit_id))
	# UI-12-B：锁着敌人时拉一条瞄准虚线；阻挡段交给几何层算。
	# **起点**：探身射击时用「探身格」（枪是从那里打出去的），否则用实际站位。
	# 用户 2026-11-21 纠正：之前固定用站位，导致线从人身上出发、与探身箭头各画各的。
	var from_cell: Vector2i = _cell_of_unit(selection.selected_unit_id)
	var to_cell: Vector2i = _cell_of_unit(selection.target_unit_id)
	if selection.mode == SelectionState.Mode.ATTACK_TARGET \
			and from_cell != BoardInteraction.OUT_OF_BOUNDS \
			and to_cell != BoardInteraction.OUT_OF_BOUNDS:
		var origin: Vector2i = aim_line_origin(_preview_for_selection(), from_cell)
		board_view.set_aim_line(origin, to_cell,
			AimLine.blocked_ranges(origin, to_cell, Callable(grid, "cell_kind_at")))
	else:
		board_view.set_aim_line(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS, [] as Array[Vector2])


func _cell_of_unit(unit_id: int) -> Vector2i:
	if unit_id < 0 or grid == null or not grid.has_unit(unit_id):
		return BoardInteraction.OUT_OF_BOUNDS
	return grid.get_cell_of(unit_id)


## 上方角色栏：头像框（按定位）+ 大头照 + HP/WILL 双条。
## 布局参照《玩家操控UI.md》1.1：头像在左，双条紧贴右侧，左端压到头像下面（遮挡处理）。
func _build_top_bar() -> void:
	top_bar = get_node_or_null(^"BattleHUD/TopBar") as Control
	if top_bar == null:
		return
	var avatar_side: float = AVATAR_SIDE
	hero_portrait = HeroPortrait.new()
	hero_portrait.name = "HeroPortrait"
	hero_portrait.custom_minimum_size = Vector2(avatar_side, avatar_side)
	hero_portrait.position = Vector2(12.0, 12.0)
	hero_portrait.size = Vector2(avatar_side, avatar_side)

	vitals_bars = VitalsBars.new()
	vitals_bars.name = "VitalsBars"
	vitals_bars.position = Vector2(12.0 + avatar_side - 14.0, 34.0)
	vitals_bars.size = Vector2(VITALS_WIDTH, 74.0)
	# **渲染顺序**：双条先加、头像后加 —— 后加的兄弟在上层，
	# 于是双条左端真的被头像框挡住（不是画在框上面）。
	top_bar.add_child(vitals_bars)
	top_bar.add_child(hero_portrait)

	# 顶部那一行提示文字挪到头像右侧，避免和头像重叠
	var hint: Control = get_node_or_null(^"BattleHUD/TopBar/Hint") as Control
	if hint != null:
		hint.offset_left = 12.0 + avatar_side + VITALS_WIDTH + 8.0


## 回合/阶段横幅：全屏一层 Control（不吃鼠标），居中偏上画一条带子。
func _build_turn_banner() -> void:
	# BattleHUD 是 CanvasLayer（不是 Control），所以按 Node 取
	var hud: Node = get_node_or_null(^"BattleHUD")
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
	var panel: Control = get_node_or_null(^"BattleHUD/TurnOrderBar") as Control
	if panel == null:
		return
	var placeholder: Control = get_node_or_null(^"BattleHUD/TurnOrderBar/Hint") as Control
	if placeholder != null:
		placeholder.visible = false
	turn_order_bar = TurnOrderBar.new()
	turn_order_bar.name = "TurnOrderContent"
	turn_order_bar.anchor_left = 0.0
	turn_order_bar.anchor_top = 0.0
	turn_order_bar.anchor_right = 1.0
	turn_order_bar.anchor_bottom = 1.0
	turn_order_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(turn_order_bar)
	turn_order_bar.configure(session, scenario)


## 行动轴刷新（顺序由 TurnManager 给，本方法只重画）。
func _refresh_turn_order_bar() -> void:
	if turn_order_bar != null:
		turn_order_bar.configure(session, scenario)


## 战斗反馈层：挂在 FxLayer 下，消费事件播飘字（不改任何战斗状态）。
func _build_fx() -> void:
	if fx_layer == null:
		return
	fx = BattleFx.new()
	fx.name = "BattleFx"
	fx_layer.add_child(fx)


## 单位世界坐标（飘字用）。单位不在棋盘上时返回屏幕外，避免飘字乱飞。
func _world_pos_of(unit_id: int) -> Vector2:
	if unit_id < 0 or grid == null or not grid.has_unit(unit_id):
		return Vector2(-9999.0, -9999.0)
	return BoardInteraction.cell_center(grid.get_cell_of(unit_id))


## 右方信息面板：占据 InfoPanel 面板内部（占位 Hint 隐藏）。
func _build_info_panel() -> void:
	var panel: Control = get_node_or_null(^"BattleHUD/InfoPanel") as Control
	if panel == null:
		return
	var placeholder: Control = get_node_or_null(^"BattleHUD/InfoPanel/Hint") as Control
	if placeholder != null:
		placeholder.visible = false
	info_panel = BattleInfoPanel.new()
	info_panel.name = "InfoContent"
	info_panel.anchor_left = 0.0
	info_panel.anchor_top = 0.0
	info_panel.anchor_right = 1.0
	info_panel.anchor_bottom = 1.0
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(info_panel)


## 按「当前单位 + 选中目标 + 预判」刷新信息面板。
func _refresh_info_panel() -> void:
	if info_panel == null:
		return
	info_panel.configure(scenario)
	info_panel.set_current(session.current_unit() if session != null else null)
	var target: UnitState = null
	if selection.mode == SelectionState.Mode.ATTACK_TARGET and selection.target_unit_id >= 0:
		target = scenario.unit_by_id(selection.target_unit_id)
	info_panel.set_target(target)
	if target != null:
		var actor: UnitState = session.current_unit()
		if actor != null:
			info_panel.set_preview(AttackPreview.compute(
				actor, target, scenario.main_weapon_of(actor.unit_id), grid, balance))
		else:
			info_panel.set_preview(null)


## 按当前行动单位刷新角色栏（没有单位时清空）。
func _refresh_top_bar(actor: UnitState) -> void:
	if hero_portrait == null or vitals_bars == null:
		return
	if actor == null or scenario == null:
		hero_portrait.configure("", "")
		vitals_bars.configure(null)
		return
	hero_portrait.configure(scenario.role_of(actor.unit_id), scenario.avatar_of(actor.unit_id))
	vitals_bars.configure(actor)


## 按当前行动单位刷新技能栏的可用性（不认识规则，规则在 SkillCatalog）。
func _refresh_skill_bar(actor: UnitState) -> void:
	if skill_bar == null:
		return
	if actor == null or scenario == null:
		skill_bar.refresh(null, null, null)
		return
	skill_bar.refresh(
		actor,
		scenario.main_weapon_of(actor.unit_id),
		scenario.side_weapon_of(actor.unit_id))


## 探身时画箭头，不探身时清掉（避免残留上一条）。
func _set_peek_arrow(preview: AttackPreview) -> void:
	if board_view == null:
		return
	if preview != null and preview.used_peek:
		board_view.set_peek_arrow(preview.attack_from_cell, preview.judgement_cell)
	else:
		board_view.set_peek_arrow(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)


## 统一的「取消选中」入口：选中 / 范围 / **探身箭头** 一起清。
## 之前各调用点各写一遍，漏了箭头 —— 用户 2026-11-21 报「开火后箭头不消失」就是这个。
func _clear_selection() -> void:
	selection.clear()
	move_range = null
	_set_peek_arrow(null)
	_refresh_info_panel()
	_sync_view()


func _set_hud(text: String) -> void:
	if hud_label != null:
		hud_label.text = "%s\n第 %d 大回合｜%s" % [
			text, session.round_number() if session != null else 0, selection.mode_name()]


func _bind(label: String, path: NodePath, missing: Array[String]) -> Node:
	var node: Node = get_node_or_null(path)
	if node == null:
		missing.append("%s(%s)" % [label, str(path)])
	_nodes[label] = node
	return node