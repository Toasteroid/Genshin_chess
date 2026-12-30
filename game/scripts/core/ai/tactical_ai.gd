class_name TacticalAi
extends RefCounted
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const PathQuery = preload("res://scripts/core/ai/ai_path_query.gd")
## 逻辑层：v2 战术 AI（用户 2026-12-05 口径）。
##
##   · 近战单位：主动往敌人脸上冲，贴到武器射程内就砍。
##   · 远程单位：太远拉近、太近后撤，把敌人卡在**自己射程的边缘**。
##   · 两者共同目标：在尽量吃到掩体防护的前提下，打出最高 DPR。
##
## 与 v1 的区别（旧规则已删除，不是打补丁）：
##   1. 「能打就打」改成「先给所有可达站位算总分，再决定站哪、打谁」。
##   2. 射程带 + 掩体/暴露 + 冲锋距离全部进入同一个目标函数，权重在 data/ai/weights.json。
##   3. 移动预算硬约束：一次只走 ≤SPEED（1 AP），走完还能开火；**绝不返回付不起的路径**。
##   4. 门是通道不是障碍：路径上的闭合门先单独开（OPEN_DOOR），再继续走。
##
## 本类不改任何状态、不建 Action：只产出 AiDecision。

## 走位至少要 1 AP；1 AP 走完还有 1 AP 开火（AP=2 单位）。
const MIN_AP_TO_ACT: int = 1


static func decide(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	pathfinder: BattlePathfinder,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights,
	allies: Array = [],
	skills: Array = [],
	squad_plan: Dictionary = {},
	danger: AiDangerMap = null,
	intent_mult: Dictionary = {},
	field: AiPathField = null,
	scenario: BattleScenario = null
) -> AiDecision:
	if actor == null or not actor.is_active() or actor_cell.x < 0:
		return AiDecision.make(AiDecision.Kind.END_TURN, "inactive")

	# 【威权时代】（vol5 元帅被动）：HP 掉血换来的额外回合，AP 只能用于移动 —— 保持既有规则。
	if actor.is_move_only_turn():
		return _authority_era_move(actor, actor_cell, weapon, pathfinder, targets, grid, cell_kind_of, weights)

	# 0) 欠一次连击（0 AP）：必须先打掉，否则回合结束就作废了
	if actor.has_combo_shot() and weapon != null:
		var combo: AiDecision = _combo_decision(actor, actor_cell, weapon, targets,
			grid, cell_kind_of, balance, weights)
		if combo != null:
			return combo

	# 1) 技能（治疗 / 敌方主动技能）；放不出来就继续走位（BOSS 固定循环在 AiDriver 先行处理）
	var skill: AiDecision = AiSkillPicker.pick(
		actor, actor_cell, weapon, targets, allies, grid, skills, weights, scenario)
	if skill != null:
		return skill

	if actor.get_ap() < MIN_AP_TO_ACT:
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_ap")

	# 2) 空弹匣先换弹（1 AP，不结束回合）：没子弹时站位再漂亮也是 0 DPR
	var reload: AiDecision = _reload_decision(actor, weapon)
	if reload != null:
		return reload

	# 3) P3：数据驱动 tactical / 小队计划 / 角色 / 原语（不再解析旧风格模块）
	var tactical: Dictionary = {}
	if scenario != null and scenario.has_method("tactical_of"):
		tactical = scenario.tactical_of(actor.unit_id).get("values", {}) as Dictionary
	var plan: Dictionary = squad_plan if squad_plan is Dictionary else {}
	var role_id: String = Coord.role_id_of(plan, actor.unit_id)
	var directive: String = str(plan.get("directive", ""))
	var primitives: Dictionary = {}
	if plan.get("primitives", {}) is Dictionary:
		var pmap: Dictionary = plan.get("primitives", {}) as Dictionary
		var raw_p: Variant = pmap.get(actor.unit_id, pmap.get(str(actor.unit_id), null))
		if raw_p is Dictionary:
			primitives = raw_p as Dictionary
	var tags: Array = tactical.get("tags", []) as Array
	var speed: int = maxi(0, actor.attributes.get_final_int(AttributeSet.SPEED))

	# 显形幽灵：只收紧走位 / 兜底逃跑；leash 仍从 profile 权重读取；照常参与开火评估。
	var revealed_flee: bool = tags.has("ghost") and not actor.is_untargetable()
	var leash: int = 0
	if revealed_flee:
		leash = maxi(weights.flee_leash_distance, 0) if weights != null else 0

	# 4) 站位规划：一次 BFS 出可达格，再统一打分
	var slots: Array = TacticalPosition.gather(actor, actor_cell, pathfinder, grid, speed)
	if leash > 0 and not slots.is_empty():
		slots = _apply_leash_to_slots(slots, actor_cell, targets, grid, leash)
	if slots.is_empty():
		return _fallback(actor, weapon, "no_slots")
	var evaluated: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights,
		danger, intent_mult, field, allies, tactical, plan, role_id, directive, primitives, scenario))
	if evaluated.is_empty():
		return _fallback(actor, weapon, "no_eval")
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(evaluated, actor_cell)
	var best: TacticalPosition.Slot = evaluated[0] as TacticalPosition.Slot

	# 4) 走位门槛：新落点必须明显好过原地，否则原地打
	var move: AiDecision = _move_decision(actor, weapon, grid, stay, best, weights, role_id, directive)
	if move != null:
		return move

	# 4.5) 贪心扫描扫不到出路时：沿「门可穿越最短路」朝最近敌人走一段 —— 保持既有兜底。
	if stay == null or stay.target_id < 0:
		var route: AiDecision = _door_aware_route(actor, grid, pathfinder, targets, speed, weights)
		if route != null:
			return route

	# 5) 原地开火（DPR 最高目标 + 协同目标加分）
	if stay != null and stay.target_id >= 0:
		var attack: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
		attack.target_unit_id = stay.target_id
		attack.score = stay.total
		attack.breakdown = stay.breakdown.duplicate(true)
		return attack

	# 6) 没得打：显形中的幽灵优先逃跑拉开距离；否则监视/结束回合
	if revealed_flee:
		var flee_fallback: AiDecision = _flee_decision(actor, actor_cell, pathfinder, grid, targets, speed, "ghost_flee", leash)
		if flee_fallback != null:
			return flee_fallback
	return _fallback(actor, weapon, "nothing_to_do")


# ---------------------------------------------------------------- 分支

## 【威权时代】额外回合的走位（AP 只能移动；不能开火/技能/换弹/开门）。
## 口径（新增敌人单位（大型）.md 第 32 行）：优先寻找「我方最少单位数量具有 LoS 的掩体后阵位」。
## 复用 TacticalPosition.guard_value（每个能看到自己的目标扣 exposure、掩体加分、看不到加分）作为目标函数，
## 并要求该格至少有一个我方单位可见（sees > 0， 「具有 LoS」）。
static func _authority_era_move(actor: UnitState, actor_cell: Vector2i, weapon: WeaponState,
		pathfinder: BattlePathfinder, targets: Array, grid: GridState, cell_kind_of: Callable,
		weights: AiWeights) -> AiDecision:
	var speed: int = maxi(0, actor.attributes.get_final_int(AttributeSet.SPEED))
	var slots: Array = TacticalPosition.gather(actor, actor_cell, pathfinder, grid, speed)
	if slots.is_empty():
		return AiDecision.make(AiDecision.Kind.END_TURN, "authority_era_no_slots")
	var best: TacticalPosition.Slot = null
	var best_score: float = -INF
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot == null or slot.steps <= 0 or slot.path.is_empty():
			continue
		var sees: int = 0
		for raw_t: Variant in targets:
			var target: UnitState = raw_t as UnitState
			if target == null or not target.can_be_targeted():
				continue
			var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
			if target_cell.x < 0:
				continue
			if CombatTargeting.can_be_targeted(target_cell, slot.cell, cell_kind_of):
				sees += 1
		if sees <= 0:
			continue
		var guard: float = TacticalPosition.guard_value(slot.cell, targets, grid, cell_kind_of, weights)
		var score: float = guard - weights.travel_penalty * float(slot.steps)
		if score > best_score or (is_equal_approx(score, best_score) and best != null and slot.steps < best.steps):
			best = slot
			best_score = score
	if best == null:
		return AiDecision.make(AiDecision.Kind.END_TURN, "authority_era_no_cover")
	var clipped: Array[Vector2i] = TacticalPosition.clip_before_closed_door(best.path, grid)
	if clipped.is_empty():
		return AiDecision.make(AiDecision.Kind.END_TURN, "authority_era_blocked")
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "authority_era_cover")
	decision.path = clipped
	decision.dest_cell = clipped[clipped.size() - 1]
	decision.score = best_score
	return decision


## 显形逃跑：可达格中选离最近敌方最远的格；必须比原地更远才移；按格数/行优先打破平局。
## leash > 0：显形拉绳上限（切比雪夫距离，移动口径），逃跑落点不得越界；
## 若当前已在拉绳外，只能选择不再远离的落点（先往我方靠）。
static func _flee_decision(actor: UnitState, actor_cell: Vector2i, pathfinder: BattlePathfinder, grid: GridState,
		targets: Array, speed: int, reason: String, leash: int = 0) -> AiDecision:
	if grid == null or targets.is_empty() or speed <= 0:
		return null
	var slots: Array = TacticalPosition.gather(actor, actor_cell, pathfinder, grid, speed)
	if slots.size() <= 1:
		return null
	var stay_leash: int = _nearest_enemy_chebyshev(actor_cell, targets, grid)
	var best: TacticalPosition.Slot = null
	var best_dist: int = -1
	var stay_dist: int = -1
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if leash > 0:
			var slot_leash: int = _nearest_enemy_chebyshev(slot.cell, targets, grid)
			if stay_leash <= leash:
				if slot_leash > leash:
					continue
			elif slot_leash >= stay_leash:
				continue
		var dist: int = _nearest_enemy_euclid(slot.cell, targets, grid)
		if slot.cell == actor_cell:
			stay_dist = dist
		var better: bool = dist > best_dist
		if not better and dist == best_dist and best != null:
			better = slot.steps < best.steps or (slot.steps == best.steps and (slot.cell.y < best.cell.y or (slot.cell.y == best.cell.y and slot.cell.x < best.cell.x)))
		if better:
			best = slot
			best_dist = dist
	if best == null or best.path.is_empty() or best_dist <= stay_dist:
		return null
	var clipped: Array[Vector2i] = TacticalPosition.clip_before_closed_door(best.path, grid)
	if clipped.is_empty():
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, reason)
	decision.path = clipped
	decision.dest_cell = clipped[clipped.size() - 1]
	decision.score = float(best_dist)
	return decision


static func _nearest_enemy_euclid(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.euclidean_tiles(cell, target_cell))
	return nearest


## 最近我方单位的切比雪夫距离（移动口径：斜向也算 1 格）。
static func _nearest_enemy_chebyshev(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, target_cell))
	return nearest


## 站位候选套上显形拉绳：当前在绳内 → 只保留绳内格；当前已在绳外 → 只保留更近或回到绳内的格；
## 连更近都走不到（被墙/人堵死）时保留最近的一档（绝不选更远的格）。
static func _apply_leash_to_slots(slots: Array, actor_cell: Vector2i, targets: Array,
		grid: GridState, leash: int) -> Array:
	if leash <= 0 or slots.is_empty():
		return slots
	var stay_leash: int = _nearest_enemy_chebyshev(actor_cell, targets, grid)
	var out: Array = []
	if stay_leash <= leash:
		for raw: Variant in slots:
			var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
			if _nearest_enemy_chebyshev(slot.cell, targets, grid) <= leash:
				out.append(slot)
		return out
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		var d: int = _nearest_enemy_chebyshev(slot.cell, targets, grid)
		if d <= leash or d < stay_leash:
			out.append(slot)
	if not out.is_empty():
		return out
	# 已在绳外且没有任何更近/回绳内的候选：原地不动（不横向绕圈、更不继续远离）。
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot.cell == actor_cell:
			out.append(slot)
	if not out.is_empty():
		return out
	var min_d: int = 1 << 30
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		min_d = mini(min_d, _nearest_enemy_chebyshev(slot.cell, targets, grid))
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if _nearest_enemy_chebyshev(slot.cell, targets, grid) == min_d:
			out.append(slot)
	return out


## 走位决策。返回 null = 不走。
## 门处理：路径上第一扇闭合门 → 相邻就开（OPEN_DOOR），否则只走到门前一格。
static func _move_decision(actor: UnitState, weapon: WeaponState, grid: GridState,
		stay: TacticalPosition.Slot, best: TacticalPosition.Slot, weights: AiWeights,
		role_id: String = "", directive: String = "") -> AiDecision:
	if best == null or best.cell == Vector2i(-1, -1):
		return null
	if stay != null and best.cell == stay.cell:
		return null
	if best.path.is_empty():
		return null
	# 走位门槛用**绝对分**：总分里含 fire_bonus 这类常数项，按比例算门槛会被它抬高，
	# 结果是「该后撤也不撤」（真机/单测都踩过）。
	var stay_total: float = 0.0 if stay == null else stay.total
	var threshold: float = stay_total + maxf(weights.min_improvement, 0.0)
	if best.total <= threshold:
		return null
	var door: Vector2i = TacticalPosition.first_closed_door_on_path(best.path, grid)
	var clipped: Array[Vector2i] = TacticalPosition.clip_before_closed_door(best.path, grid)
	if clipped.is_empty():
		# 门就在第一步（贴着门）才先开门：0 AP、不结束回合，下一次决策会自然继续走。
		# 截断为空不一定代表「贴着门」——飞行单位可以穿过被占格，路径可能是 被占格 → 门 → …，
		# 截断+剪掉被占落点后为空，而门离自己还有 2 格（点不到「开门」按钮，vol5 全流程 round 106）。
		# 只有门与施动者正交/斜向相邻时才发 OPEN_DOOR；否则这一手不可执行 → 返回 null 走别的分支。
		var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
		if door.x >= 0 and BoardMetrics.is_adjacent8(actor_cell, door):
			var open: AiDecision = AiDecision.make(AiDecision.Kind.OPEN_DOOR, "door_in_the_way")
			open.dest_cell = door
			open.score = best.total
			return open
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "tactical_move")
	decision.path = clipped
	decision.dest_cell = clipped[clipped.size() - 1]
	decision.score = best.total
	decision.breakdown = best.breakdown.duplicate(true)
	return decision


## 门可穿越最短路兜底：走到「下一扇闭合门之前」或预算内最远处。
## 纯贪心扫描看不到墙后的路（真机 2026-12-05：钻进妖精村的屋子后一直监视不出门）。
static func _door_aware_route(actor: UnitState, grid: GridState, pathfinder: BattlePathfinder,
		targets: Array, speed: int, weights: AiWeights) -> AiDecision:
	if pathfinder == null or not pathfinder.is_ready() or speed <= 0 or targets.is_empty():
		return null
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	if actor_cell.x < 0:
		return null
	var best_path: Array[Vector2i] = []
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		# 终点取目标身边一个空格（目标格被它自己占着）
		for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP,
				Vector2i.DOWN, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var side: Vector2i = target_cell + offset
			if not grid.is_inside(side) or not grid.is_terrain_walkable(side):
				continue
			if side != actor_cell and grid.get_occupant(side) >= 0:
				continue
			var path: Array[Vector2i] = PathQuery.find_path(pathfinder, actor_cell, side, actor.side, actor.is_flying(), true)
			if path.is_empty():
				continue
			if best_path.is_empty() or path.size() < best_path.size():
				best_path = path
	if best_path.is_empty():
		return null
	# 截到第一扇闭合门之前：门必须单独开（0 AP），不能一步跨过去
	var clipped: Array[Vector2i] = TacticalPosition.clip_before_closed_door(best_path, grid)
	if clipped.is_empty():
		# 走到门口了：路线第一格就是这扇闭合门 -> 先开门（0 AP），下一手再走
		var door: Vector2i = TacticalPosition.first_closed_door_on_path(best_path, grid)
		if door.x >= 0:
			var open: AiDecision = AiDecision.make(AiDecision.Kind.OPEN_DOOR, "door_at_doorstep")
			open.dest_cell = door
			open.score = 0.0
			return open
		return null
	# 按移动预算夹取（≤SPEED ⇒ 1 AP ⇒ 一定付得起；这里再验一次，绝不交付付不起的路径）
	var limit: int = mini(clipped.size(), maxi(1, speed))
	var route: Array[Vector2i] = []
	for index: int in limit:
		route.append(clipped[index])
	if route.is_empty():
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "door_route")
	decision.path = route
	decision.dest_cell = route[route.size() - 1]
	decision.score = 0.0
	return decision


## 换弹：只有弹匣空了才换（还有子弹就先打）。
static func _reload_decision(actor: UnitState, weapon: WeaponState) -> AiDecision:
	if weapon == null or weapon.definition == null:
		return null
	if not weapon.needs_reload() or weapon.has_infinite_ammo():
		return null
	if weapon.available_shots() > 0:
		return null
	if actor.get_ap() < ApEconomy.reload_cost().ap:
		return null
	return AiDecision.make(AiDecision.Kind.RELOAD, "empty_magazine")


## 兜底：能监视就监视（远程 + 有弹药 + 有监视权限），否则结束回合。
static func _fallback(actor: UnitState, weapon: WeaponState, reason: String) -> AiDecision:
	if weapon != null and weapon.definition != null and not weapon.definition.is_melee() \
			and weapon.can_fire() \
			and ApEconomy.can_purchase(actor.get_ap(), ApEconomy.all_remaining()):
		return AiDecision.make(AiDecision.Kind.OVERWATCH, "hold_position")
	return AiDecision.make(AiDecision.Kind.END_TURN, reason)


static func _combo_decision(actor: UnitState, actor_cell: Vector2i, weapon: WeaponState,
		targets: Array, grid: GridState, cell_kind_of: Callable,
		balance: CombatBalance, weights: AiWeights) -> AiDecision:
	var best: AiTargetScorer.Candidate = AiTargetScorer.best(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights)
	if best == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.COMBO, "combo_shot")
	decision.target_unit_id = best.target.unit_id
	decision.score = best.score
	return decision
