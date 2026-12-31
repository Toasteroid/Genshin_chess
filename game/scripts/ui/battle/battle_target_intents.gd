class_name BattleTargetIntents
extends RefCounted
## 表现层：靶子/武器瞄准与开火意图。
## 从 BattleIntents 拆出；只做目标选择、提示、准星/弹道表现，不写战斗公式。

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var balance: CombatBalance = null
var selection: SelectionState = null
var player_source: PlayerActionSource = null
var board: BattleBoardPresenter = null
var hud: BattleHud = null
var on_shot_fired: Callable = Callable()
var armed_slot: String = ""
## 已锁定（第一个敌人点过）的目标 id；-1 = 还没锁。只有 armed 时才有效。
## 用户 2026-12-06 口径：armed 后第一次点敌人 = 锁定（三角显示 [LOCK ON]），再点同一个才开火。
var locked_unit_id: int = -1
var aimed_target_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_balance: CombatBalance, p_selection: SelectionState,
		p_player_source: PlayerActionSource, p_board: BattleBoardPresenter, p_hud: BattleHud) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	balance = p_balance
	selection = p_selection
	player_source = p_player_source
	board = p_board
	hud = p_hud


## 第一次左键：只瞄准靶心（显示准星和瞄准线），不扣 AP、不销毁靶子。
## 第二次点同一个靶子：才真正开火。
func interact_target(cell: Vector2i, secondary: bool = false, slot_override: String = "") -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER 			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("靶场", "没有选中我方单位", str(cell))
		hud.set_hud("先点选阿廖莎，再瞄准靶子")
		return
	if aimed_target_cell == cell:
		clear_target_aim()
		try_target_shot(cell, secondary, slot_override)
		return
	aimed_target_cell = cell
	host._sync_view()
	# 预览也必须走与 3v3 相同的探身模型：先 plan 拿 preview，
	# 从判定位置画瞄准线，并在共用 BoardPresenter 上挂探身箭头。
	var plan_result: Dictionary = TargetShotIntent.plan(
		session, scenario, selection, cell, [], secondary, slot_override)
	var preview: AttackResolver.VolleyPreview = plan_result.get("preview") as AttackResolver.VolleyPreview
	var actual_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var origin: Vector2i = actual_cell
	if preview != null and preview.attacker_cell != BoardInteraction.OUT_OF_BOUNDS:
		origin = preview.attacker_cell
	board.set_aim_line(origin, cell)
	board.set_peek_arrow_cells(actual_cell, origin)
	if hud.fx != null:
		hud.fx.show_player_aim(BoardInteraction.cell_center(cell))
	if is_armed():
		# 用户 2026-12-06：开火类技能是两段式，靶场同样 —— 第一次点靶子只锁定（三角显示 [LOCK ON]），
		# 再点同一个靶子才开火。不写这一行的话 armed 时点靶子会被直接结算（用户实测「一打就开火」）。
		hud.set_armed_lock(true)
		hud.set_hud("已锁定靶心（[LOCK ON]）：再点一次同一个靶子开火（点别处取消）")
	else:
		hud.set_hud("已瞄准靶心，再点一次开火")


## 悬停敌人时：显示当前武器命中率（绿色数字，不必点下去）。
func update_hover_hit_chance(cell: Vector2i) -> void:
	if board == null or board.board_view == null:
		return
	if armed_slot.is_empty() or session == null or scenario == null or grid == null:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var actor: UnitState = session.current_unit()
	if actor == null or grid.get_occupant(cell) < 0:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var enemy: UnitState = scenario.unit_by_id(grid.get_occupant(cell))
	if enemy == null or enemy.side == UnitState.Side.PLAYER:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var weapon: WeaponState = weapon_of_slot(actor, armed_slot)
	if weapon == null:
		board.board_view.set_hit_chance(cell, -1)
		return
	var preview: AttackPreview = AttackPreview.compute(actor, enemy, weapon, grid, balance)
	# 非法/超程也给数字：玩家需要知道“这一枪有多难”，而不是数字凭空消失
	# 2026-12-31：吃掩体时显示 实际%(不计掩体%)（实际绿色，括号与无掩体黄色）。
	var actual_percent: int = int(round(preview.hit_chance * 100.0))
	var no_cover_percent: int = int(round(preview.hit_chance_without_cover * 100.0)) if preview.has_cover_penalty() else -1
	board.board_view.set_hit_chance(cell, actual_percent, no_cover_percent)


## 按当前开火槽位切换小人手里的武器贴图（HUD 弹药条与立绘要同时变）。
func switch_weapon_visual(actor: UnitState, slot: String) -> void:
	if actor == null:
		return
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if slot == "secondary" else scenario.main_weapon_of(actor.unit_id)
	if weapon == null or weapon.definition == null:
		return
	if not weapon.definition.sprite.is_empty():
		actor.set_pawn_weapon(weapon.definition.sprite)
		if host.unit_views != null:
			host.unit_views.refresh_weapon(actor.unit_id)


func show_weapon_range(actor: UnitState, weapon: WeaponState) -> void:
	if board == null or board.board_view == null or weapon == null or weapon.definition == null:
		return
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var max_range: int = maxi(0, weapon.definition.max_range)
	var cells: Array[Vector2i] = []
	for dy: int in range(-max_range, max_range + 1):
		for dx: int in range(-max_range, max_range + 1):
			if maxi(absi(dx), absi(dy)) > max_range:
				continue
			var cell: Vector2i = from_cell + Vector2i(dx, dy)
			if cell == from_cell or not grid.is_inside(cell):
				continue
			# 射程不能穿墙：目标格本身不可走（墙/全身掩体）直接排除；
			# 中间线按「探身后的判定位置」检查，和真实开火共用 CombatPeek。
			if not grid.is_terrain_walkable(cell):
				continue
			var positions: Dictionary = CombatPeek.resolve_positions(
				from_cell, cell, false, Callable(grid, "cell_kind_at"))
			var shot_from: Vector2i = positions["attacker_cell"]
			var los_cell: Vector2i = positions["defender_los_cell"]
			if CombatTargeting.can_be_targeted(shot_from, los_cell,
					Callable(grid, "cell_kind_at")):
				cells.append(cell)
	board.board_view.set_weapon_range(cells)


func clear_weapon_range() -> void:
	if board != null and board.board_view != null:
		board.board_view.clear_weapon_range()
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)


## 槽位 → 技能栏 id（唯一映射；别处不许再写一份，AGENTS §14.1）
static func skill_id_of_slot(slot: String) -> StringName:
	match slot:
		"main":
			return SkillCatalog.MAIN_FIRE
		"secondary":
			return SkillCatalog.SUB_FIRE
		"melee":
			return SkillCatalog.MELEE_FIRE
	return &""


static func slot_label(slot: String) -> String:
	match slot:
		"secondary":
			return "副武器"
		"melee":
			return "近战"
	return "主武器"


## 该槽位对应的武器（委托 TargetShotIntent 的唯一槽位→武器解析，避免两处各写一份）。
func weapon_of_slot(actor: UnitState, slot: String) -> WeaponState:
	if actor == null or scenario == null:
		return null
	return TargetShotIntent.weapon_of_slot(scenario, actor, slot)


func is_armed() -> bool:
	return not armed_slot.is_empty()


## 这个敌人是不是「当前 armed 槽位已经锁定的那一个」（决定点下去是锁定还是开火）。
func is_locked(unit_id: int) -> bool:
	return is_armed() and locked_unit_id == unit_id


## 锁定一个敌人：三角上出现 [LOCK ON]，同时把预判推给玩家（查看详情/公式）。
func lock(unit_id: int) -> void:
	if not is_armed():
		return
	locked_unit_id = unit_id
	if hud != null:
		hud.set_armed_lock(true)


## 开火类技能的唯一入口（toggle）：同槽位再点 = 取消；换槽位 = 换瞄准。
## 不再要求「先点选单位」—— 回合开始当前单位就是操作对象（用户 2026-12-06 口径）。
## 返回 true = 现在处于瞄准态。
func arm_fire(actor: UnitState, slot: String, on_aim_armed: Callable = Callable()) -> bool:
	if actor == null:
		Reject.warn("开火", "没有可操作的单位", slot)
		return false
	if armed_slot == slot:
		disarm("已取消%s瞄准" % slot_label(slot))
		return false
	var weapon: WeaponState = weapon_of_slot(actor, slot)
	if weapon == null or weapon.definition == null:
		Reject.warn("开火", "没有可用武器", "%s slot=%s" % [slot, slot])
		hud.set_hud("没有%s可用" % slot_label(slot))
		return false
	armed_slot = slot
	# 每次重新瞄准都从「未锁定」开始：必须在瞄准后**再点一次敌人**才可能开火
	# （用户 2026-12-06 报：先锁敌、后按开火按钮时，第一次点敌人就直接开枪了）。
	locked_unit_id = -1
	clear_target_aim()
	show_weapon_range(actor, weapon)
	hud.set_armed_skill(skill_id_of_slot(slot))
	hud.set_hud("已选中%s：点敌人瞄准（再点一次按钮取消）" % slot_label(slot))
	if on_aim_armed.is_valid():
		on_aim_armed.call(actor.unit_id, slot)
	return true


## 取消瞄准的唯一入口：armed + 绿框 + 绿三角 + 准星一起清（AGENTS §14.1 不变量）。
func disarm(reason: String = "", notify: bool = true) -> void:
	armed_slot = ""
	locked_unit_id = -1
	clear_target_aim()
	clear_weapon_range()
	if hud != null:
		hud.set_armed_skill(&"")
		hud.set_armed_lock(false)
	if notify and not reason.is_empty() and hud != null:
		hud.set_hud(reason)


## 走位/换人之后绿框要跟着人（armed 还在才刷）。
func refresh_range(actor: UnitState) -> void:
	if armed_slot.is_empty() or actor == null:
		return
	show_weapon_range(actor, weapon_of_slot(actor, armed_slot))


func clear_target_aim() -> void:
	if aimed_target_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	aimed_target_cell = BoardInteraction.OUT_OF_BOUNDS
	if board != null:
		board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
		board.set_peek_arrow_cells(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	if hud != null and hud.fx != null:
		hud.fx.clear_enemy_aim()


## 靶子开火前的准星 + 瞄准线（与 3v3 单位开火同一套表现，timing 同样受 pacing 控制）。
func present_target_shot(cell: Vector2i, secondary: bool = false,
		preview: AttackResolver.VolleyPreview = null) -> void:
	host.presentation_log.append("target_shot_present")
	if not host.pacing_enabled or host.player_shot_seconds <= 0.0 or hud.fx == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null:
		return
	if not hud.fx.show_player_aim(BoardInteraction.cell_center(cell)):
		return
	var actual_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var from_cell: Vector2i = actual_cell
	if preview != null and preview.attacker_cell != BoardInteraction.OUT_OF_BOUNDS:
		from_cell = preview.attacker_cell
		if preview.attacker_peeked:
			board.set_peek_arrow_cells(actual_cell, preview.attacker_cell)
	board.set_aim_line(from_cell, cell)
	var delay: float = clampf(host.player_shot_line_delay, 0.0, host.player_shot_seconds)
	if delay > 0.0:
		await host.get_tree().create_timer(delay).timeout
	var remain: float = host.player_shot_seconds - delay
	if remain > 0.0:
		await host.get_tree().create_timer(remain).timeout
	# 靶场也要有弹道：此前只画准星/瞄准线，子弹从不飞出（用户 2026-12-03 报）。
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if secondary else scenario.main_weapon_of(actor.unit_id)
	if weapon != null and weapon.definition != null and not weapon.definition.projectile.is_empty():
		var from_pos: Vector2 = host._muzzle_pos_of(actor.unit_id)
		if from_pos == Vector2.ZERO:
			from_pos = BoardInteraction.cell_center(grid.get_cell_of(actor.unit_id))
		hud.fx.spawn_projectile(from_pos, BoardInteraction.cell_center(cell),
			weapon.definition.projectile)
	hud.fx.clear_enemy_aim()
	if board != null:
		board.set_peek_arrow_cells(
			BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)


func try_target_shot(cell: Vector2i, secondary: bool = false, slot_override: String = "") -> void:
	# 靶场开火同样是「一条演出 + 一次提交」：门禁与 3v3 开火共用同一份状态，
	# 否则演出期间再点敌人/靶子会再造一条弹道（用户 2026-12-07 报「先后两枚子弹」）。
	if not host.begin_fire_presentation("靶场射击"):
		return
	disarm()
	var events: Array = session.event_sink() if session != null else []
	# **先合法校验，再播动画**：被全掩体/超程/无弹药/无 LoS 挡住时
	# 不能先准星、后子弹、最后才告诉我打不出去。
	var plan_result: Dictionary = TargetShotIntent.plan(
		session, scenario, selection, cell, events, secondary, slot_override)
	if not bool(plan_result.get("ok", false)):
		var reason: String = str(plan_result.get("hud", ""))
		if reason.is_empty():
			reason = str(plan_result.get("reason", "开火不合法"))
		var msg: String = "开火不成立：%s" % reason
		Reject.warn("靶场", str(plan_result.get("reason", reason)), str(plan_result.get("detail", "")))
		hud.set_hud(msg)
		hud.show_toast(msg)
		host._clear_selection()
		host.end_fire_presentation()
		return
	# 合法才转向、出示准星/弹道
	if host.unit_views != null and session != null:
		var shooter: UnitState = session.current_unit()
		if shooter != null:
			host.unit_views.face_toward_cell(shooter.unit_id, cell)
	await present_target_shot(cell, secondary, plan_result.get("preview") as AttackResolver.VolleyPreview)
	var intent: TargetShotIntent = TargetShotIntent.new()
	await intent.execute_plan({
		"session": session, "scenario": scenario, "selection": selection, "hud": hud,
		"player_source": player_source, "events": events,
		"clear_selection": Callable(host, "_clear_selection"),
		"advance": Callable(host, "_advance_until_player_turn"),
		"on_shot_fired": on_shot_fired,
		"secondary": secondary,
	}, cell, plan_result)
	# 兜底：正常路径上门禁已在 presenter 的提交点释放（end 幂等）
	host.end_fire_presentation()
