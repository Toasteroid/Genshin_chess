class_name BattleBoardPresenter
extends RefCounted
## 表现层：把「选中 / 可走范围 / 瞄准虚线 / 探身箭头」画到 BoardView 上。
##
## 为什么单独一个模块（TECH-01）：这是**每张地图都要复用**的棋盘反馈逻辑，
## 而且它有一条硬不变量：**画出来的线必须与逻辑判定等价**（R-48：红段 ⇔ LoS 不通）。
## 独立出来才能把这条不变量守住，不被关卡逻辑埋掉。
##
## 约定：move_range 由宿主持有（测试读 scene.move_range），本模块只**接参数**、不缓存。
## 不做什么：不算公式、不改状态；`AimLine` 的几何也只在几何层算。

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")
const SlamStrikeActionClass = preload("res://scripts/core/slam_strike_action.gd")
const ThrowItemActionClass = preload("res://scripts/core/throw_item_action.gd")
const TargetingClass = preload("res://scripts/systems/combat/targeting.gd")

var host: Node2D = null
var board_view: BattleBoardView = null
var grid: GridState = null
var selection: SelectionState = null
var scenario: BattleScenario = null
var session: BattleSession = null
var balance: CombatBalance = null
var pathfinder: BattlePathfinder = null


func setup(p_host: Node2D, p_board_view: BattleBoardView, p_grid: GridState,
		p_selection: SelectionState, p_scenario: BattleScenario, p_session: BattleSession,
		p_balance: CombatBalance, p_pathfinder: BattlePathfinder) -> void:
	host = p_host
	board_view = p_board_view
	grid = p_grid
	selection = p_selection
	scenario = p_scenario
	session = p_session
	balance = p_balance
	pathfinder = p_pathfinder


## 按单位当前 AP / SPEED 算这一次能走的格子与 AP 分档。
func recompute_move_range(unit: UnitState) -> MoveRange:
	if unit == null or pathfinder == null or grid == null:
		return null
	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED)
	return MoveRange.compute(
		pathfinder, grid.get_cell_of(unit.unit_id), speed, unit.get_ap(),
		unit.is_flying(), grid, unit.side)


## 把选中 / 范围 / 瞄准线一次性刷到棋盘上。
func sync_view(move_range: MoveRange) -> void:
	if board_view == null:
		return
	var show_range: bool = selection.mode == SelectionState.Mode.UNIT and move_range != null
	# 传入本单位所站格：描边要把它一起包住（只影响绘制集合）
	board_view.set_move_range(move_range if show_range else null,
		host._cell_of_unit(selection.selected_unit_id))
	board_view.set_selected(host._cell_of_unit(selection.selected_unit_id))
	host._set_selection_marker(host._cell_of_unit(selection.selected_unit_id))
	board_view.set_skill_direction_cells(_skill_direction_cells())
	board_view.set_skill_candidate_cells(_skill_candidate_cells_for_selection())
	board_view.set_target(host._cell_of_unit(selection.target_unit_id))
	# UI-12-B：锁着敌人时拉一条瞄准虚线；阻挡段交给几何层算。
	# **起点**：探身射击时用「探身格」（枪是从那里打出去的），否则用实际站位。
	# 用户 2026-11-21 纠正：之前固定用站位，导致线从人身上出发、与探身箭头各画各的。
	var from_cell: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	var to_cell: Vector2i = host._cell_of_unit(selection.target_unit_id)
	if selection.mode == SelectionState.Mode.ATTACK_TARGET \
			and from_cell != BoardInteraction.OUT_OF_BOUNDS \
			and to_cell != BoardInteraction.OUT_OF_BOUNDS:
		var origin: Vector2i = aim_line_origin(preview_for_selection(), from_cell)
		set_aim_line(origin, to_cell)
	else:
		set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)


## 技能候选格（绿虚线）总入口：枭首的敌人尸体格 + 抱起的倒地友方格。
## 两者共用同一份渲染（board_view.set_skill_candidate_cells），颜色语义一致。
func _skill_candidate_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.append_array(_corpse_cells_for_selection())
	out.append_array(_carry_cells_for_selection())
	out.append_array(_enemy_skill_target_cells_for_selection())
	out.append_array(_orth_enemy_cells_for_selection())
	out.append_array(_taunt_cells_for_selection())
	out.append_array(_endpoint_cells_for_selection())
	out.append_array(_slam_landing_cells_for_selection())
	out.append_array(_gear_target_cells_for_selection())
	out.append_array(_prop_target_cells_for_selection())
	return out


## 可破坏道具选格技能候选格（第六章【狂野打击】）：绿虚线高亮射程内所有靶子/高价值物品格。
## 与 ClickRouter / TargetDestroyAction 同口径（切比雪夫距离 ≤ pending_skill_range）。
func _prop_target_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if scenario == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET or not selection.pending_skill_allow_prop:
		return out
	if scenario.targets == null:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var reach: int = selection.pending_skill_range
	for raw_cell: Variant in scenario.targets.cells():
		var cell: Vector2i = raw_cell as Vector2i
		if reach >= 0 and BoardMetrics.chebyshev(origin, cell) > reach:
			continue
		out.append(cell)
	return out


## 投掷小道具候选落点（绿色虚线）：与动作层共用 ThrowItemAction.target_cells（几何唯一来源）。
func _gear_target_cells_for_selection() -> Array[Vector2i]:
	if selection == null or grid == null:
		return []
	if selection.mode != SelectionState.Mode.GEAR_TARGET:
		return []
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return []
	return ThrowItemActionClass.target_cells(origin, float(selection.pending_skill_radius), grid)


## 翔坠落点候选格（绿色虚线）：与动作层共用 SlamStrikeAction.landing_cells（几何唯一来源）
func _slam_landing_cells_for_selection() -> Array[Vector2i]:
	if scenario == null or selection == null or grid == null:
		return []
	if selection.mode != SelectionState.Mode.SKILL_LANDING:
		return []
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return []
	return SlamStrikeActionClass.landing_cells(origin, selection.pending_skill_radius, grid, scenario.targets)


## 大风车终点候选格（绿虚线）：几何与动作层同源（SkillGeometry.endpoint_cells）
func _endpoint_cells_for_selection() -> Array[Vector2i]:
	if scenario == null or selection == null or grid == null:
		return []
	if selection.mode != SelectionState.Mode.SKILL_ENDPOINT:
		return []
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return []
	return SkillGeometryClass.endpoint_cells(origin, float(maxi(1, selection.pending_skill_range)), grid)


## 角色技能选目标（通用）：绿虚线高亮「射程内可被施放技能的敌人」。
## 分裂人 / 颅具链枷 / 掷网 / 劫越 / 来去无踪等目标为敌方单位、且未设置特殊标志的技能走这里
## （正交/尸体/倒地/敌我都可的技能由各自分支负责，避免重叠）。射程口径与 ClickRouter 一致：
## 默认切比雪夫距离 ≤ pending_skill_range；pending_skill_range < 0 = 不限。
func _enemy_skill_target_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if scenario == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET:
		return out
	if selection.pending_skill_allow_corpse or selection.pending_skill_allow_downed \
			or selection.pending_skill_allow_ally or selection.pending_skill_orthogonal:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var reach: int = selection.pending_skill_range
	for unit: UnitState in scenario.units:
		if unit == null or not SelectionState.can_attack(unit):
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		if reach >= 0:
			if selection.pending_skill_euclidean:
				if BoardMetrics.euclidean_tiles(origin, cell) > reach:
					continue
			elif BoardMetrics.chebyshev(origin, cell) > reach:
				continue
		if selection.pending_skill_requires_los \
				and not TargetingClass.can_be_targeted(origin, cell, Callable(grid, "cell_kind_at")):
			continue
		out.append(cell)
	return out


## 撬棍打击：正交相邻 4 格内的敌人候选格
func _orth_enemy_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if scenario == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET or not selection.pending_skill_orthogonal:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	for unit: UnitState in scenario.units:
		if unit == null or not SelectionState.can_attack(unit):
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		if absi(cell.x - origin.x) + absi(cell.y - origin.y) == 1:
			out.append(cell)
	return out


## 竖中指：敌我均可（不含自己）且位于副武器欧氏射程内的候选格
func _taunt_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if scenario == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET or not selection.pending_skill_allow_ally:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var caster: UnitState = scenario.unit_by_id(selection.selected_unit_id)
	var reach: int = selection.pending_skill_range
	for unit: UnitState in scenario.units:
		if unit == null or not unit.is_active() or unit.unit_id == selection.selected_unit_id:
			continue
		var same_side: bool = caster != null and unit.side == caster.side
		if not same_side and not SelectionState.can_attack(unit):
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		if reach >= 0 and BoardMetrics.euclidean_tiles(origin, cell) > reach:
			continue
		out.append(cell)
	return out


## 抱起候选格：技能已武装且允许倒地友方时，把**正上/下/左/右**射程内的幸存者格交出去
## （地图.md：选中抱起技能时用绿色边线高亮所有可以施放的格子）。
func _carry_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if scenario == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET or not selection.pending_skill_allow_downed:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var radius: int = maxi(1, selection.pending_skill_range)
	for unit: UnitState in scenario.units:
		if not SelectionState.can_carry_target(unit, UnitState.Side.PLAYER):
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var distance: int = CarryAction.orth_distance(origin, cell)
		if distance < 0 or distance > radius:
			continue
		out.append(cell)
	return out


## 枭首候选尸体格：技能已武装且允许尸体目标时，把射程内的尸体格交给棋盘画绿虚线
## （用户 2026-12-06：点了技能要能看出哪些尸体可以枭首）
func _corpse_cells_for_selection() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if session == null or session.corpses == null or selection == null or grid == null:
		return out
	if selection.mode != SelectionState.Mode.SKILL_TARGET or not selection.pending_skill_allow_corpse:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var reach: int = selection.pending_skill_range
	for raw: Vector2i in session.corpses.cells():
		var distance: int = maxi(absi(raw.x - origin.x), absi(raw.y - origin.y))
		if reach < 0 or distance <= reach:
			out.append(raw)
	return out


## 方向型技能候选格：正上/下/左/右，长度由 CharacterSkill.direction_range 决定。
func _skill_direction_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid == null or selection == null or selection.mode != SelectionState.Mode.SKILL_DIRECTION:
		return out
	var origin: Vector2i = host._cell_of_unit(selection.selected_unit_id)
	if origin == BoardInteraction.OUT_OF_BOUNDS:
		return out
	var reach: int = maxi(1, selection.pending_skill_range)
	for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		for step: int in range(1, reach + 1):
			var cell: Vector2i = origin + direction * step
			if grid.is_inside(cell) and grid.is_terrain_walkable(cell):
				out.append(cell)
	return out


## 探身时画箭头，不探身时清掉（避免残留上一条）。
func set_peek_arrow(preview: AttackPreview) -> void:
	if preview != null and preview.used_peek:
		set_peek_arrow_cells(preview.attack_from_cell, preview.judgement_cell)
	else:
		set_peek_arrow_cells(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)


## 共用的探身箭头渲染入口：单位攻击预览与靶场预览都走这里。
func set_peek_arrow_cells(from_cell: Vector2i, to_cell: Vector2i) -> void:
	if board_view == null:
		return
	if from_cell == BoardInteraction.OUT_OF_BOUNDS 			or to_cell == BoardInteraction.OUT_OF_BOUNDS 			or from_cell == to_cell:
		board_view.set_peek_arrow(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
		return
	board_view.set_peek_arrow(from_cell, to_cell)


## 画/清瞄准虚线（阻挡段由 AimLine 按 cell_kind_at 算红段）。
func set_aim_line(from_cell: Vector2i, to_cell: Vector2i) -> void:
	if board_view == null:
		return
	if from_cell == BoardInteraction.OUT_OF_BOUNDS or to_cell == BoardInteraction.OUT_OF_BOUNDS:
		board_view.set_aim_line(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS, [] as Array[Vector2])
		return
	board_view.set_aim_line(from_cell, to_cell,
		AimLine.blocked_ranges(from_cell, to_cell, Callable(grid, "cell_kind_at")))


## 当前选中局面下的开火预判（锁定敌人时才有）。
func preview_for_selection() -> AttackPreview:
	if selection.mode != SelectionState.Mode.ATTACK_TARGET or selection.target_unit_id < 0:
		return null
	if session == null or scenario == null:
		return null
	var actor: UnitState = session.current_unit()
	if actor == null:
		return null
	var target: UnitState = scenario.unit_by_id(selection.target_unit_id)
	if target == null:
		return null
	return AttackPreview.compute(
		actor, target, scenario.main_weapon_of(actor.unit_id), grid, balance)


## 瞄准线该从哪一格画出去。
## **探身（R-46）时必须用判定格**：敌方站在掩体后、原位置没有 LoS 时会自动探身到掩体另一侧，
## 若仍从站位画线，线会显示为受阻（红），但那一枪其实是合法的 —— 用户 2026-11-21 报的那个 bug。
func aim_line_origin(preview: AttackPreview, attacker_cell: Vector2i) -> Vector2i:
	if preview != null and preview.used_peek \
			and preview.judgement_cell != BoardInteraction.OUT_OF_BOUNDS:
		return preview.judgement_cell
	return attacker_cell


## 瞄准线该画到哪一格。**防守方在探身（R-47 监视暴露）时用它的判定位置**：
## 那一枪是冲着露出来的那格打的，画到真实站位就会「被掩体挡住」（红）却仍然命中。
func aim_line_target(preview: AttackPreview, defender_cell: Vector2i) -> Vector2i:
	if preview != null and preview.target_peeking \
			and preview.target_judgement_cell != BoardInteraction.OUT_OF_BOUNDS:
		return preview.target_judgement_cell
	return defender_cell


## 不变量自检：**合法的一枪不该显示成「被挡住」**。
## 万一以后有人改了 LoS / 探身 / 画线起点，这里会立刻在编辑器里报警。
func warn_if_legal_shot_shows_blocked(
		preview: AttackPreview, line_from: Vector2i, line_to: Vector2i) -> void:
	if preview == null or not preview.legal:
		return
	var red: Array[Vector2] = AimLine.blocked_ranges(
		line_from, line_to, Callable(grid, "cell_kind_at"))
	if not red.is_empty():
		push_warning("瞄准线显示受阻（%d 段红）但这一枪合法：from=%s to=%s peek(attacker)=%s peek(target)=%s" % [
			red.size(), str(line_from), str(line_to),
			str(preview.used_peek), str(preview.target_peeking)])
