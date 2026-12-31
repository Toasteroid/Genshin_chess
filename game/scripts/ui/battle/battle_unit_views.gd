class_name BattleUnitViews
extends RefCounted
## 表现层：每个单位一个 UnitView —— 创建、位置同步、离场（撤退）与 「>>」 标记。
##
## 为什么单独一个模块（TECH-01）：任何一张地图都要「把小人的逻辑位置同步到画面」，
## 这段逻辑与关卡无关；而且它有**唯一一个必须被 await 的位置同步入口**（sync_positions），
## 独立出来才能一眼看清「哪里等动画、哪里不等」。
##
## 约定：节奏参数（pacing_enabled / move_seconds）与 presentation_log 都从 host 现读，
## 不缓存副本 —— 测试中途把 scene.pacing_enabled 置 false 会立刻生效。
##
## 不做什么：不改逻辑状态（位置的唯一所有者是 GridState）；只画。

var host: Node2D = null
var unit_layer: Node2D = null
var grid: GridState = null
var pathfinder: BattlePathfinder = null
var scenario: BattleScenario = null
## 视图表**由宿主持有**（测试会直接读 scene._unit_views），这里只借用同一个 Dictionary 实例。
var views: Dictionary = {}
## 「>>」标记数组同样由宿主持有。
var markers: Array[Node2D] = []
var player_color: Color = Color(0.35, 0.62, 0.95)
var enemy_color: Color = Color(0.92, 0.42, 0.35)


func setup(p_host: Node2D, p_unit_layer: Node2D, p_grid: GridState,
		p_pathfinder: BattlePathfinder, p_scenario: BattleScenario,
		p_views: Dictionary, p_markers: Array[Node2D],
		p_player_color: Color, p_enemy_color: Color) -> void:
	host = p_host
	unit_layer = p_unit_layer
	grid = p_grid
	pathfinder = p_pathfinder
	scenario = p_scenario
	views = p_views
	markers = p_markers
	player_color = p_player_color
	enemy_color = p_enemy_color


# ---------------------------------------------------------------- 创建 / 同步

func spawn_all(scenario: BattleScenario) -> void:
	if scenario == null or unit_layer == null:
		return
	for unit: UnitState in scenario.units:
		spawn_unit(unit)


## 单个单位视图（波次运行中生成时用；重复调用同一 id 不重复建）。
func spawn_unit(unit: UnitState) -> void:
	if unit == null or unit_layer == null or not grid.has_unit(unit.unit_id):
		return
	if views.has(unit.unit_id):
		var existing: UnitView = views.get(unit.unit_id, null) as UnitView
		if existing != null and is_instance_valid(existing) and existing.unit == unit:
			return
		# 陈旧视图（旧快照/旧 id 的另一单位）：不能直接 return，否则新单位会沿用旧贴图
		# （用户 2026-12-31 bug 3：阿廖莎被旧线列军视图冒名）。只换视图，不动 grid 上的新单位。
		if existing != null and is_instance_valid(existing):
			existing.queue_free()
		views.erase(unit.unit_id)
	var view: UnitView = UnitView.new()
	view.configure(unit, player_color if unit.side == UnitState.Side.PLAYER else enemy_color)
	view.snap_to(BoardInteraction.cell_center(grid.get_cell_of(unit.unit_id)))
	unit_layer.add_child(view)
	views[unit.unit_id] = view


## 把场景里**还没有视图**的单位补上（波次 / 剧本 / 召唤动作新生成的单位共用；已存在的 id 不重复建）。
## 与 spawn_unit 同为幂等 —— 表现层每次推进后调一次就够。
func sync_new_units(p_scenario: BattleScenario = null) -> void:
	var src: BattleScenario = p_scenario if p_scenario != null else scenario
	if src == null or unit_layer == null:
		return
	for unit: UnitState in src.units:
		if unit != null and not views.has(unit.unit_id):
			spawn_unit(unit)


## 把「逻辑位置」同步到视图。**会 await 走位补间**，所以调用方必须 await 它。
##
## 为什么必须靠它而不是只靠 MOVED 事件：**MoveAction 自己不产出 MOVED**
## （只有 AiDriver 在提交后补发一条），玩家走位根本收不到任何信号。
## 上一版把它写成不等补间，于是逻辑已经到敌方开火、视图还在原地，
## 造成「先准星+虚线+飘字，最后小人瞬移过去」——就是用户 2026-11-21 报的那个 bug。
func sync_positions() -> void:
	for unit_id: int in views.keys():
		# **必须用 get 而不是直接 views[unit_id]**：本循环里会 await 走位补间（move_along_path），
		# 等待期间其它单位可能离场/被移除（views.erase）——快照里的 key 到恢复时可能已经不在字典里。
		# 直接下标会报 Key 不存在（2026-12-30 实机：薇斯纳【翔风剑】落弹时 u28 被移除 → 崩在 sync_positions）。
		var view: UnitView = views.get(unit_id, null)
		if view == null or not is_instance_valid(view) or not grid.has_unit(unit_id):
			continue
		# 被抱着的单位：位置归抱人者（每帧贴在武器锚点上），同步绝不能碰他 ——
		# 否则会把被抱者拖向自己的格子（用户 2026-12-06 报：放下后回到原本的位置）。
		if view.is_carried():
			continue
		# 剧本演出走位进行中（StoryActionPort.stage_walk）：位置/落格由演出接管，
		# 每帧同步绝不能把它拽回逻辑格（否则开演瞬间瞬移回原位/直接弹到终点）。
		if view.is_stage_walking():
			continue
		var target: Vector2 = BoardInteraction.cell_center(grid.get_cell_of(unit_id))
		var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
		var path: Array[Vector2i] = unit.peek_move_path() if unit != null else []
		if not path.is_empty() and path[path.size() - 1] == grid.get_cell_of(unit_id):
			unit.clear_move_path()
			if not host.pacing_enabled:
				view.snap_to(target)
				continue
			host.presentation_log.append("move_path")
			await view.move_along_path(path, host.move_seconds)
			continue
		# 比「目标位置」而不是「当前位置」：补间进行中当前位置必然不等于终点，
		# 按当前位置比较会每次推进都新建一个 tween，叠在一起互相拉扯。
		if view.target_position() == target:
			# 已经在往这里移动：必须把这段补间也等完，否则「await 了却没等」
			if host.pacing_enabled:
				await view.await_move()
			continue
		if not host.pacing_enabled:
			view.snap_to(target)
			continue
		host.presentation_log.append("move_sync")   # 走位动画开始被等待（顺序断言用）
		await view.move_to(target, host.move_seconds)


## 把单个单位视图移到它在棋盘上的格子。**有节奏时会被 await**：
## 走位动画播完才继续推进 —— 否则会出现「准星先出现在目标格、小人还在原地、然后瞬移并扣血」。
func move_view(unit_id: int) -> void:
	var view: UnitView = views.get(unit_id, null)
	if view == null or view.is_carried() or view.is_stage_walking():
		return
	var target: Vector2 = BoardInteraction.cell_center(grid.get_cell_of(unit_id))
	var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
	var path: Array[Vector2i] = unit.peek_move_path() if unit != null else []
	if not path.is_empty() and path[path.size() - 1] == grid.get_cell_of(unit_id):
		unit.clear_move_path()
		if not host.pacing_enabled:
			view.snap_to(target)
			return
		host.presentation_log.append("move_path")
		await view.move_along_path(path, host.move_seconds)
		return
	if not host.pacing_enabled:
		view.snap_to(target)
		return
	if view.target_position() == target and view.position.is_equal_approx(target):
		return
	await view.move_to(target, host.move_seconds)


## 剧本瞬移（灵能传送，用户 2026-12-31）：停掉补间/走位标志，把小人对齐到新格心。
## 位置唯一所有者仍是 GridState（StoryActionPort.psionic_teleport 已先改完格）；这里只让视图立刻跟上（无走位动画）。
func teleport_unit(unit_id: int) -> void:
	var view: UnitView = views.get(unit_id, null)
	if view == null or not is_instance_valid(view) or grid == null or not grid.has_unit(unit_id):
		return
	view.set_stage_walking(false)
	view.stop_motion()
	view.snap_to(BoardInteraction.cell_center(grid.get_cell_of(unit_id)))


## 敌人意图图标：转给对应小人的视图（数据由场景算好；空串 = 收起）。
func set_intent_icon(unit_id: int, icon: StringName) -> void:
	var view: UnitView = views.get(unit_id, null)
	if view != null and is_instance_valid(view):
		view.set_intent_icon(icon)


## 2026-12-31：把意图面板展开状态推给对应视图（只切换三角按钮朝向）。
func set_intent_panel_open(unit_id: int, open: bool) -> void:
	var view: UnitView = views.get(unit_id, null) as UnitView
	if view != null and is_instance_valid(view):
		view.set_intent_panel_open(open)

func refresh(unit_id: int) -> void:
	var view: UnitView = views.get(unit_id, null)
	if view != null:
		view.refresh()


func refresh_weapon(unit_id: int) -> void:
	var view: UnitView = views.get(unit_id, null)
	if view != null:
		view.refresh_weapon()


# ---------------------------------------------------------------- 离场

## 把一个「已经不在棋盘上」的单位彻底移除：棋盘登记 + 寻路缓存 + 视图节点 + 原地 「>>」 标记。
## 注意寻路缓存也要同步，否则那格会被当成有人占着（悔棋踩过同类坑）。
func remove_gone(unit_id: int) -> void:
	if not grid.has_unit(unit_id):
		return
	var cell: Vector2i = grid.get_cell_of(unit_id)
	grid.remove_unit(unit_id)
	if pathfinder != null:
		pathfinder.sync_cells([cell])
	var view: UnitView = views.get(unit_id, null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	views.erase(unit_id)
	spawn_marker(cell)
	print("[Innertest] u%d 已离场，从棋盘移除，%s 处留 >> 标记" % [unit_id, str(cell)])


## 回收/撤掉一个单位：移除视图 + 棋盘登记，不画「>>」离场标记（训练道具回收专用）。
func despawn(unit_id: int) -> void:
	var cell: Vector2i = grid.get_cell_of(unit_id) if grid != null and grid.has_unit(unit_id) else Vector2i(-1, -1)
	if grid != null and grid.has_unit(unit_id):
		grid.remove_unit(unit_id)
	if pathfinder != null and cell.x >= 0:
		pathfinder.sync_cells([cell])
	var view: UnitView = views.get(unit_id, null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	views.erase(unit_id)


## 兜底：任何「已撤退但还留在棋盘上」的单位都补一次移除
## （撤离不一定有事件，比如直接调用 evacuate() 的路径）。
func sync_gone(scenario: BattleScenario) -> void:
	if scenario == null:
		return
	for unit: UnitState in scenario.units:
		# **只收撤离**。死亡单位的小人必须留着（_draw 的 is_dead 分支画「压暗的躯体 + 打叉」；
		# 旧 CorpseView 已退役，阵亡标记只此一处）—— 2026-12-13 我第一次修过头，把小人也收掉了（用户报障）。
		if not unit.is_retreating():
			continue
		if grid.has_unit(unit.unit_id):
			remove_gone(unit.unit_id)
			continue
		# 被抱着撤离的单位没有棋盘格：视图也要收掉，否则会挂在抱人者身上一直飘着。
		var view: UnitView = views.get(unit.unit_id, null)
		if view != null and is_instance_valid(view):
			view.queue_free()
			views.erase(unit.unit_id)


## 抱人视图同步（唯一出口）：抱人关系由 UnitState 持有，这里只负责把它画出来。
## 幂等 —— 每帧调都安全。逻辑抱上了、画面没跟上，玩家看到的就是「隔空抬人」。
func sync_carry(scenario: BattleScenario) -> void:
	if scenario == null:
		return
	for unit: UnitState in scenario.units:
		var carrier_view: UnitView = views.get(unit.unit_id, null)
		if carrier_view == null or not is_instance_valid(carrier_view):
			continue
		var carried_id: int = unit.carrying_id()
		var want: UnitView = null
		if carried_id >= 0:
			want = views.get(carried_id, null)
			if want != null and not is_instance_valid(want):
				want = null
		if carrier_view.carry_target() == want:
			continue
		if want != null:
			carrier_view.carry(want)
		else:
			var released: UnitView = carrier_view.carry_target()
			carrier_view.release_carried()
			# 放下后立刻归位：被抱期间视图贴在武器锚点上（不等于任何格心），不归位的话
			# 他会一直挂在抱人者身边（与 2026-12-06「放下后回到原本的位置」同源问题）。
			if released != null and is_instance_valid(released):
				var released_id: int = _unit_id_of_view(released)
				if released_id >= 0 and grid.has_unit(released_id):
					move_view(released_id)


## 视图 → unit_id 反查（释放后要知道归位的是谁）
func _unit_id_of_view(view: UnitView) -> int:
	for unit_id: int in views.keys():
		if views.get(unit_id, null) == view:
			return unit_id
	return -1


## 尸体不该有血条（用户 2026-12-05：自杀的纵火者身上还挂着 8/8 的血条）。
## 由场景每帧调用：任何死法（战死 / 强杀 / 剧本处决）都收口，且幂等（真的可见才动）。
func sync_dead_views(scenario: BattleScenario) -> void:
	if scenario == null:
		return
	for unit: UnitState in scenario.units:
		if not unit.is_dead():
			continue
		var view: UnitView = views.get(unit.unit_id, null)
		if view != null:
			view.hide_health_bar()


# ---------------------------------------------------------------- 撤退标记

## 在某个格子放一个撤退标记（重复放会覆盖，不会叠）。
func spawn_marker(cell: Vector2i) -> void:
	if unit_layer == null:
		return
	remove_marker_at(cell)
	var marker: RetreatMarker = RetreatMarker.new()
	marker.name = "RetreatMarker_%d_%d" % [cell.x, cell.y]
	marker.position = BoardInteraction.cell_center(cell)
	unit_layer.add_child(marker)
	markers.append(marker)


func has_marker_at(cell: Vector2i) -> bool:
	var target: Vector2 = BoardInteraction.cell_center(cell)
	for marker: Node2D in markers:
		if is_instance_valid(marker) and marker.position.is_equal_approx(target):
			return true
	return false


func marker_count() -> int:
	var count: int = 0
	for marker: Node2D in markers:
		if is_instance_valid(marker):
			count += 1
	return count


func remove_marker_at(cell: Vector2i) -> void:
	var target: Vector2 = BoardInteraction.cell_center(cell)
	for index: int in range(markers.size() - 1, -1, -1):
		var marker: Node2D = markers[index]
		if is_instance_valid(marker) and marker.position.is_equal_approx(target):
			marker.queue_free()
			markers.remove_at(index)


# ---------------------------------------------------------------- 查询

## 开火前转向：统一走 UnitView，敌人/我方/靶场共用。
func face_toward_cell(unit_id: int, cell: Vector2i) -> void:
	var view: UnitView = view_of(unit_id)
	if view == null:
		return
	view.face_toward_world(BoardInteraction.cell_center(cell))


func view_of(unit_id: int) -> UnitView:
	return views.get(unit_id, null) as UnitView


## 多目标技能选择顺序数字：numbers = {unit_id: 1..N}；未列出的单位清 0（隐藏）。
func set_selection_numbers(numbers: Dictionary) -> void:
	for raw_uid: Variant in views.keys():
		var uid: int = int(raw_uid)
		var view: UnitView = views[raw_uid] as UnitView
		if view != null and is_instance_valid(view):
			view.set_selection_number(int(numbers.get(uid, 0)))


## 单位世界坐标（飘字用）。单位不在棋盘上时返回屏幕外，避免飘字乱飞。
func world_pos(unit_id: int) -> Vector2:
	if unit_id < 0 or grid == null or not grid.has_unit(unit_id):
		return Vector2(-9999.0, -9999.0)
	return BoardInteraction.cell_center(grid.get_cell_of(unit_id))


## 枪口世界坐标（子弹起点）。没有视图时退回单位位置。
func muzzle_pos(unit_id: int) -> Vector2:
	var view: UnitView = view_of(unit_id)
	if view == null:
		return world_pos(unit_id)
	return view.muzzle_position()


## 视图当前的**动画位置**（不是逻辑格中心）：持续特效跟随它，才不会比人先到。
func visual_position(unit_id: int) -> Vector2:
	var view: UnitView = view_of(unit_id)
	if view == null:
		return world_pos(unit_id)
	return view.global_position


func cell_of(unit_id: int) -> Vector2i:
	if unit_id < 0 or grid == null or not grid.has_unit(unit_id):
		return BoardInteraction.OUT_OF_BOUNDS
	return grid.get_cell_of(unit_id)
