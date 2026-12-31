class_name AiActionPlanner
extends RefCounted
## P2.2：统一动作候选评分规划器（纯静态、只读、确定性）。
##
## 所有自由候选统一打分后排序选最高分，不再「技能先返回就结束」：
##   skill / attack / move / open_door / reload / overwatch / flee / approach / crouch
## END_TURN 只在穷尽候选或 AP 不足时出现，且必须带结构化 reason。
## 硬边界在调用方处理：BOSS action_cycle、0 AP 欠下的 COMBO、权威时代 move-only、scripted_idle。
## 不写 actor / scenario / grid / session / AiTacticalState；不按单位 id / 关卡写特例。

const Candidate = preload("res://scripts/core/ai/ai_action_candidate.gd")
const Position = preload("res://scripts/core/ai/tactical_position.gd")
const EvalCtx = preload("res://scripts/core/ai/ai_eval_context.gd")
const SkillPicker = preload("res://scripts/core/ai/ai_skill_picker.gd")
const PathQuery = preload("res://scripts/core/ai/ai_path_query.gd")
const CrouchActionClass = preload("res://scripts/core/crouch_action.gd")

const PROVIDER_ORDER: Array[String] = ["skill", "attack", "move", "open_door", "reload", "overwatch", "flee", "approach", "crouch"]


static func plan(ctx: Dictionary) -> Dictionary:
	var actor: UnitState = ctx.get("actor", null) as UnitState
	var grid: GridState = ctx.get("grid", null) as GridState
	var pathfinder: BattlePathfinder = ctx.get("pathfinder", null) as BattlePathfinder
	var raw_cell: Variant = ctx.get("actor_cell", null)
	var actor_cell: Vector2i = raw_cell if raw_cell is Vector2i else Vector2i(-1, -1)
	if actor == null or grid == null or not actor.is_active() or actor_cell.x < 0:
		push_error("AiActionPlanner: 非法上下文（actor/grid/actor_cell）")
		var invalid: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, "invalid_context")
		return _result(false, invalid, null, [], "invalid_context", {}, "invalid_context")
	var weapon: WeaponState = ctx.get("weapon", null) as WeaponState
	var targets: Array = ctx.get("targets", []) as Array
	var allies: Array = ctx.get("allies", []) as Array
	var cell_kind_of: Callable = ctx.get("cell_kind_of", Callable())
	var balance: CombatBalance = ctx.get("balance", null) as CombatBalance
	var weights: AiWeights = ctx.get("weights", null) as AiWeights
	if weights == null:
		weights = AiWeights.load_from()
	var skills: Array = ctx.get("skills", []) as Array
	var squad_plan: Dictionary = ctx.get("squad_plan", {}) as Dictionary
	var danger: AiDangerMap = ctx.get("danger", null) as AiDangerMap
	var intent_mult: Dictionary = ctx.get("intent_mult", {}) as Dictionary
	var field: AiPathField = ctx.get("field", null) as AiPathField
	var scenario: BattleScenario = ctx.get("scenario", null) as BattleScenario
	var tactical: Dictionary = ctx.get("tactical", {}) as Dictionary
	var role_id: String = str(ctx.get("role_id", ""))
	var directive: String = str(ctx.get("directive", ""))
	var primitives: Dictionary = ctx.get("primitives", {}) as Dictionary
	# P2.3：承诺加成（由调用方通过 ctx.commitment_bonus 传入，planner 自身不写状态）
	var commitment_bonus: Dictionary = ctx.get("commitment_bonus", {}) as Dictionary
	var bonus_target_id: int = int(commitment_bonus.get("target_unit_id", -1))
	var bonus_target_value: float = float(commitment_bonus.get("target_bonus", 0.0))
	var bonus_cell: Vector2i = commitment_bonus.get("position_cell", Vector2i(-1, -1)) if commitment_bonus.get("position_cell", null) is Vector2i else Vector2i(-1, -1)
	var bonus_position_value: float = float(commitment_bonus.get("position_bonus", 0.0))
	var bonus_plan_value: float = float(commitment_bonus.get("plan_bonus", 0.0))
	var planned_hint: Dictionary = ctx.get("planned_hint", {}) as Dictionary

	var candidates: Array = []
	var speed: int = maxi(0, actor.attributes.get_final_int(AttributeSet.SPEED))
	var tags: Array = tactical.get("tags", []) as Array if tactical is Dictionary else []
	var revealed_flee: bool = tags.has("ghost") and not actor.is_untargetable()
	var leash: int = maxi(weights.flee_leash_distance, 0) if revealed_flee and weights != null else 0

	var slots: Array = []
	if actor.get_ap() >= 1 and pathfinder != null and pathfinder.is_ready() and speed >= 0:
		slots = Position.gather(actor, actor_cell, pathfinder, grid, speed)
	if leash > 0 and not slots.is_empty():
		slots = _apply_leash_to_slots(slots, actor_cell, targets, grid, leash)
	var evaluated: Array = []
	var stay: TacticalPosition.Slot = null
	var best: TacticalPosition.Slot = null
	if not slots.is_empty():
		var eval_ctx: EvalCtx = EvalCtx.make(
			actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights,
			danger, intent_mult, field, allies, tactical, squad_plan, role_id, directive, primitives, scenario)
		eval_ctx.target_commit_id = bonus_target_id
		eval_ctx.target_commit_bonus = bonus_target_value
		var recent_raw: Variant = ctx.get("recent_cells", [])
		if recent_raw is Array:
			for rc: Variant in (recent_raw as Array):
				if rc is Vector2i:
					eval_ctx.recent_cells.append(rc as Vector2i)
		eval_ctx.revisit_cell_penalty = _w(weights, "revisit_cell_penalty", 80.0)
		evaluated = Position.evaluate(slots, eval_ctx)
		if not evaluated.is_empty():
			# P2.3：站位/锚点承诺加成在选最优前注入，避免 A→B→A 抖动（只加在承诺格上）
			if bonus_position_value > 0.0001 and bonus_cell.x >= 0 and bonus_cell.y >= 0:
				var committed_index: int = -1
				for i: int in evaluated.size():
					var es: TacticalPosition.Slot = evaluated[i] as TacticalPosition.Slot
					if es != null and es.cell == bonus_cell:
						es.total += bonus_position_value
						es.breakdown["commitment_position_bonus"] = bonus_position_value
						committed_index = i
						break
				if committed_index > 0:
					var committed_slot: TacticalPosition.Slot = evaluated[committed_index] as TacticalPosition.Slot
					var prior_best: TacticalPosition.Slot = evaluated[0] as TacticalPosition.Slot
					if committed_slot != null and prior_best != null and committed_slot.total > prior_best.total:
						evaluated[committed_index] = prior_best
						evaluated[0] = committed_slot
			stay = Position.stay_slot(evaluated, actor_cell)
			best = evaluated[0] as TacticalPosition.Slot

	var base_slot: float = 0.0
	if stay != null:
		base_slot = maxf(base_slot, stay.total)
	if best != null:
		base_slot = maxf(base_slot, best.total)

	# ---------------- 技能候选（复用 AiSkillPicker 的目标/施放判定；不再一票优先）
	# AP=0 也允许 0 AP 技能（如精确瞄准）参与候选，其余候选由 AP>=1 守卫（与原「技能先于 AP 检查」口径一致）。
	var skill_decision: AiDecision = SkillPicker.pick(actor, actor_cell, weapon, targets, allies, grid, skills, weights, scenario)
	if skill_decision != null:
		var skill_base_bonus: float = _w(weights, "skill_candidate_bonus", 10.0)
		var skill_bonus_kind: float = _skill_kind_bonus(weights, skill_decision.kind)
		var skill_score: float = base_slot + skill_base_bonus + skill_bonus_kind
		var sc: Candidate = Candidate.from_decision("skill", skill_decision, skill_score, skill_decision.reason)
		sc.cost_ap = 1
		sc.breakdown["skill_base"] = base_slot
		sc.breakdown["skill_candidate_bonus"] = skill_base_bonus
		sc.breakdown["skill_kind_bonus"] = skill_bonus_kind
		candidates.append(sc)

	# ---------------- 攻击候选（原地开火）
	if stay != null and stay.target_id >= 0:
		var attack: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
		attack.target_unit_id = stay.target_id
		attack.score = stay.total
		attack.breakdown = stay.breakdown.duplicate(true)
		var attack_score: float = stay.total
		var ac: Candidate = Candidate.from_decision("attack", attack, attack_score)
		ac.breakdown["candidate_provider"] = "attack"
		ac.breakdown["candidate_score"] = attack_score
		candidates.append(ac)

	# ---------------- 移动 / 门候选（一次 BFS 站位最优；门槛沿用 min_improvement）
	if best != null:
		var move_decision: AiDecision = _move_decision(actor, weapon, grid, stay, best, weights, role_id, directive)
		if move_decision != null:
			var is_open_door: bool = move_decision.kind == AiDecision.Kind.OPEN_DOOR
			var provider: String = "open_door" if is_open_door else "move"
			var move_score: float = best.total
			var mc: Candidate = Candidate.from_decision(provider, move_decision, move_score)
			mc.cost_ap = 0 if is_open_door else 1
			mc.breakdown["candidate_provider"] = provider
			mc.breakdown["candidate_score"] = move_score
			if not is_open_door and move_decision.kind == AiDecision.Kind.MOVE:
				mc.ends_turn = false
				if best.target_id >= 0 and best.cell == move_decision.dest_cell:
					mc.planned_action = {
						"kind": AiDecision.Kind.ATTACK,
						"provider": "attack",
						"target_unit_id": best.target_id,
						"dest_cell": best.cell,
						"skill_id": "",
						"score": best.total,
					}
			candidates.append(mc)

	# ---------------- 换弹候选（空弹匣；1 AP）
	var reload_decision: AiDecision = _reload_decision(actor, weapon)
	if reload_decision != null:
		var reload_score: float = _w(weights, "reload_candidate_bonus", 30.0)
		var rc: Candidate = Candidate.from_decision("reload", reload_decision, reload_score)
		rc.cost_ap = 1
		rc.breakdown["reload_candidate_bonus"] = reload_score
		candidates.append(rc)

	# ---------------- 监视候选（与 _submit_overwatch 同源：反应注册表远程武器可用性）
	if _can_overwatch(actor, scenario, weapon):
		var ow: AiDecision = AiDecision.make(AiDecision.Kind.OVERWATCH, "hold_position")
		var covered: int = 0 if stay == null else stay.covered
		var ow_base_bonus: float = _w(weights, "overwatch_candidate_bonus", 8.0)
		var ow_cover_bonus: float = maxf(0.0, float(covered)) * weights.overwatch_cover_bonus
		var ow_score: float = ow_base_bonus + ow_cover_bonus
		var oc: Candidate = Candidate.from_decision("overwatch", ow, ow_score)
		oc.cost_ap = actor.get_ap()
		oc.ends_turn = true
		oc.breakdown["overwatch_candidate_bonus"] = ow_base_bonus
		oc.breakdown["overwatch_covered"] = ow_cover_bonus
		oc.breakdown["covered"] = covered
		candidates.append(oc)

	# ---------------- 显形幽灵逃跑候选（有攻击/更好走位时仍优先攻击/走位；无目标时才逃）
	if revealed_flee and speed > 0 and actor.get_ap() >= 1:
		var flee_decision: AiDecision = _flee_decision(actor, actor_cell, pathfinder, grid, targets, speed, "ghost_flee", leash)
		if flee_decision != null:
			var flee_score: float = _w(weights, "flee_candidate_bonus", 9.5)
			var fc: Candidate = Candidate.from_decision("flee", flee_decision, flee_score)
			fc.cost_ap = 1
			fc.breakdown["flee_candidate_bonus"] = flee_score
			candidates.append(fc)

	# ---------------- 接敌候选（门可穿越最短路；原地打不到时的兜底移动）
	if (stay == null or stay.target_id < 0) and speed > 0 and not targets.is_empty() and actor.get_ap() >= 1:
		var route_decision: AiDecision = _door_aware_route(actor, grid, pathfinder, targets, speed, weights)
		if route_decision != null:
			var is_door: bool = route_decision.kind == AiDecision.Kind.OPEN_DOOR
			var provider2: String = "open_door" if is_door else "approach"
			var approach_base: float = _w(weights, "approach_candidate_bonus", 12.0)
			var open_door_bonus: float = _w(weights, "open_door_candidate_bonus", 0.0) if is_door else 0.0
			var approach_score: float = approach_base + open_door_bonus
			var apc: Candidate = Candidate.from_decision(provider2, route_decision, approach_score)
			apc.cost_ap = 0 if is_door else 1
			apc.breakdown["approach_candidate_bonus"] = approach_base
			if is_door:
				apc.breakdown["open_door_candidate_bonus"] = open_door_bonus
			candidates.append(apc)

	# ---------------- 蹲伏/防守候选（核心层构造 CrouchAction；低价值兜底，不依赖 ui）
	if scenario != null and not actor.is_crouched() and actor.get_ap() >= 1:
		if scenario.hediff_lookup.is_valid():
			var main_weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
			var hediff_id: String = CrouchActionClass.hediff_id_for(main_weapon if main_weapon != null else weapon)
			var def: Variant = scenario.hediff_lookup.call(hediff_id)
			if def is HediffDefinition:
				var crouch_decision: AiDecision = AiDecision.make(AiDecision.Kind.CROUCH, "defensive_crouch")
				var crouch_score: float = _w(weights, "crouch_candidate_bonus", 2.0)
				var cc: Candidate = Candidate.from_decision("crouch", crouch_decision, crouch_score)
				cc.cost_ap = actor.get_ap()
				cc.ends_turn = true
				cc.breakdown["crouch_candidate_bonus"] = crouch_score
				cc.breakdown["hediff_id"] = hediff_id
				candidates.append(cc)

	# P2.3：计划承诺加分（匹配上一 AP 留下的计划时才加；不匹配不加，交由后续决策清计划）
	if bonus_plan_value > 0.0001 and not planned_hint.is_empty():
		for raw_c: Variant in candidates:
			var pc = raw_c
			if pc != null and pc.decision != null and _matches_plan(pc.decision, planned_hint):
				pc.score += bonus_plan_value
				pc.breakdown["commitment_plan_bonus"] = bonus_plan_value

	if candidates.is_empty():
		var end_reason: String = "no_ap" if actor.get_ap() < 1 else "no_candidates"
		var end_decision: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, end_reason)
		return _result(true, end_decision, null, [], end_reason, {}, "")

	candidates.sort_custom(func(a, b) -> bool:
		if not is_equal_approx(a.score, b.score):
			return a.score > b.score
		var pa: int = PROVIDER_ORDER.find(a.provider)
		var pb: int = PROVIDER_ORDER.find(b.provider)
		if pa != pb:
			return pa < pb
		var ta: int = a.target_unit_id if a.target_unit_id >= 0 else 999999
		var tb: int = b.target_unit_id if b.target_unit_id >= 0 else 999999
		if ta != tb:
			return ta < tb
		if a.dest_cell != b.dest_cell:
			if a.dest_cell.y != b.dest_cell.y:
				return a.dest_cell.y < b.dest_cell.y
			return a.dest_cell.x < b.dest_cell.x
		return String(a.skill_id) < String(b.skill_id))

	var chosen: Candidate = candidates[0]
	var chosen_decision: AiDecision = chosen.to_decision()
	return _result(true, chosen_decision, chosen, candidates, "", chosen.planned_action, "")


static func _result(ok: bool, decision: AiDecision, chosen: Candidate,
		candidates: Array, end_reason: String, planned_action: Dictionary, error: String) -> Dictionary:
	return {
		"ok": ok,
		"decision": decision,
		"chosen": chosen,
		"candidates": candidates,
		"end_reason": end_reason,
		"planned_action": planned_action,
		"error": error,
	}


static func _w(weights: AiWeights, key: String, fallback: float) -> float:
	if weights == null:
		return fallback
	var raw: Variant = weights.get(key)
	if raw != null and (typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT):
		return float(raw)
	return fallback


static func _skill_kind_bonus(weights: AiWeights, kind: int) -> float:
	match kind:
		AiDecision.Kind.HEAL: return _w(weights, "skill_heal_bonus", 8.0)
		AiDecision.Kind.SKILL_SUMMON: return _w(weights, "skill_summon_bonus", 10.0)
		AiDecision.Kind.SKILL_ALLY_BUFF, AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE:
			return _w(weights, "skill_buff_bonus", 6.0)
		AiDecision.Kind.SKILL_CONTROL, AiDecision.Kind.SKILL_STORM:
			return _w(weights, "skill_control_bonus", 6.0)
		AiDecision.Kind.SKILL_AREA, AiDecision.Kind.SKILL_ROCKET, AiDecision.Kind.SKILL_MELEE_BURST, AiDecision.Kind.SKILL_BURN, AiDecision.Kind.SKILL_BASH:
			return _w(weights, "skill_attack_bonus", 5.0)
		AiDecision.Kind.SKILL_SHIELD: return _w(weights, "skill_shield_bonus", 4.0)
	return _w(weights, "skill_other_bonus", 4.0)


static func _matches_plan(decision: AiDecision, planned_hint: Dictionary) -> bool:
	if planned_hint.is_empty() or decision == null:
		return false
	if planned_hint.has("kind") and int(planned_hint.get("kind", -1)) != decision.kind:
		return false
	var pt: int = int(planned_hint.get("target_unit_id", -1))
	if pt >= 0 and decision.target_unit_id == pt:
		return true
	var pd: Variant = planned_hint.get("dest_cell", null)
	if pd is Vector2i and decision.dest_cell == (pd as Vector2i):
		return true
	return false


static func _can_overwatch(actor: UnitState, scenario: BattleScenario, weapon: WeaponState) -> bool:
	if actor == null or actor.get_ap() < 1:
		return false
	if not ApEconomy.can_purchase(actor.get_ap(), ApEconomy.all_remaining()):
		return false
	if scenario != null:
		var registry: ReactionRegistry = scenario.reaction_registry()
		if registry == null:
			return false
		var ow_weapon: WeaponState = ReactionRegistry.pick_ranged_weapon(
			scenario.main_weapon_of(actor.unit_id), scenario.side_weapon_of(actor.unit_id))
		if ow_weapon == null or ow_weapon.definition == null or ow_weapon.definition.is_melee() or not ow_weapon.can_fire():
			return false
		return registry.can_use(actor, ow_weapon, &"overwatch")
	return weapon != null and weapon.definition != null and not weapon.definition.is_melee() and weapon.can_fire()


## 走位决策（门处理沿用旧口径：路径上第一扇闭合门 → 相邻就开，否则只走到门前一格）。
static func _move_decision(actor: UnitState, weapon: WeaponState, grid: GridState,
		stay: TacticalPosition.Slot, best: TacticalPosition.Slot, weights: AiWeights,
		role_id: String = "", directive: String = "") -> AiDecision:
	if best == null or best.cell == Vector2i(-1, -1):
		return null
	if stay != null and best.cell == stay.cell:
		return null
	if best.path.is_empty():
		return null
	var stay_total: float = 0.0 if stay == null else stay.total
	var threshold: float = stay_total + maxf(weights.min_improvement, 0.0)
	if best.total <= threshold:
		return null
	var door: Vector2i = Position.first_closed_door_on_path(best.path, grid)
	var clipped: Array[Vector2i] = Position.clip_before_closed_door(best.path, grid)
	if clipped.is_empty():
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


## 门可穿越最短路接敌（走到第一扇闭合门之前或预算内最远处）。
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
		for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP,
				Vector2i.DOWN, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var side_cell: Vector2i = target_cell + offset
			if not grid.is_inside(side_cell) or not grid.is_terrain_walkable(side_cell):
				continue
			if side_cell != actor_cell and grid.get_occupant(side_cell) >= 0:
				continue
			var path: Array[Vector2i] = PathQuery.find_path(pathfinder, actor_cell, side_cell, actor.side, actor.is_flying(), true)
			if path.is_empty():
				continue
			if best_path.is_empty() or path.size() < best_path.size():
				best_path = path
	if best_path.is_empty():
		return null
	var clipped: Array[Vector2i] = Position.clip_before_closed_door(best_path, grid)
	if clipped.is_empty():
		var door: Vector2i = Position.first_closed_door_on_path(best_path, grid)
		if door.x >= 0:
			var open: AiDecision = AiDecision.make(AiDecision.Kind.OPEN_DOOR, "door_at_doorstep")
			open.dest_cell = door
			open.score = 0.0
			return open
		return null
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


static func _flee_decision(actor: UnitState, actor_cell: Vector2i, pathfinder: BattlePathfinder,
		grid: GridState, targets: Array, speed: int, reason: String, leash: int = 0) -> AiDecision:
	if grid == null or targets.is_empty() or speed <= 0:
		return null
	var slots: Array = Position.gather(actor, actor_cell, pathfinder, grid, speed)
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
	var clipped: Array[Vector2i] = Position.clip_before_closed_door(best.path, grid)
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
