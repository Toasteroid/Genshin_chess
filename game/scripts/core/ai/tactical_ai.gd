class_name TacticalAi
extends RefCounted
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const Planner = preload("res://scripts/core/ai/ai_action_planner.gd")
const Tracker = preload("res://scripts/core/ai/ai_commitment_tracker.gd")
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
## 逻辑层：v2 战术 AI 决策入口（P2.2 起统一委托 AiActionPlanner 候选评分）。
##
## 硬边界（不参与自由候选竞争）：
##   · 权威时代额外回合（is_move_only_turn）：AP 只能移动，保持既有规则；
##   · 0 AP 欠下的 COMBO：必须先打掉，否则回合结束作废；
##   · BOSS 固定行动循环在 AiDriver 先于本入口处理；scripted_idle 在行动轴/场景层排除。
## 其余攻击/技能/移动/监视/换弹/治疗/开门/接敌/蹲伏/逃跑全部由 AiActionPlanner 统一打分排序，
## 不再「技能先返回就结束」；END_TURN 只在穷尽候选或 AP 不足时出现并带结构化 reason。
## 本类不改任何状态、不建 Action：只产出 AiDecision。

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
		var inactive_dec: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, "inactive")
		inactive_dec.explain_source = "inactive"
		return inactive_dec

	# 【威权时代】（vol5 元帅被动）：HP 掉血换来的额外回合，AP 只能用于移动 —— 保持既有规则。
	if actor.is_move_only_turn():
		var authority_dec: AiDecision = _authority_era_move(actor, actor_cell, weapon, pathfinder, targets, grid, cell_kind_of, weights)
		Explainer.attach_diagnostics(authority_dec, actor, scenario, squad_plan, weights, intent_mult, "authority_era_move", [], true)
		return authority_dec

	# 0) 欠一次连击（0 AP）：必须先打掉，否则回合结束就作废了
	if actor.has_combo_shot() and weapon != null:
		var combo: AiDecision = _combo_decision(actor, actor_cell, weapon, targets,
			grid, cell_kind_of, balance, weights)
		if combo != null:
			Explainer.attach_diagnostics(combo, actor, scenario, squad_plan, weights, intent_mult, "combo", [], true)
			return combo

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
	# P2.3：读取承诺（只读；写回由 AiDriver 在提交成功后统一执行，preview 与执行读取同一份状态）
	var commitment_bonus: Dictionary = {
		"target_unit_id": -1, "target_bonus": 0.0,
		"position_cell": Vector2i(-1, -1), "position_bonus": 0.0, "plan_bonus": 0.0,
	}
	var planned_hint: Dictionary = {}
	var recent_cells: Array[Vector2i] = []
	if scenario != null and scenario.get("ai_state") != null:
		var state: AiTacticalState = scenario.ai_state
		var round_number: int = int(state.round)
		var window_rounds: int = maxi(0, weights.revisit_window_rounds) if weights != null else 3
		recent_cells = state.recent_cells_of(actor.unit_id, round_number, window_rounds)
		var params: Dictionary = Tracker.params_from_weights(weights)
		var valid_ids: Array = []
		for raw_t: Variant in targets:
			var t: UnitState = raw_t as UnitState
			if t != null and t.is_active() and t.can_be_targeted():
				valid_ids.append(t.unit_id)
		var entry: Dictionary = state.commitment_of(actor.unit_id)
		var tslot: Variant = entry.get("target", null)
		if tslot is Dictionary and int((tslot as Dictionary).get("expires_round", -1)) >= round_number:
			var tid: int = int((tslot as Dictionary).get("target_id", -1))
			if valid_ids.has(tid):
				commitment_bonus["target_unit_id"] = tid
				commitment_bonus["target_bonus"] = float(params.get("target_commit_bonus", 0.0))
		var pslot: Variant = entry.get("position", null)
		if pslot is Dictionary and int((pslot as Dictionary).get("expires_round", -1)) >= round_number:
			var cell_raw: Variant = (pslot as Dictionary).get("cell", null)
			if cell_raw is Array and (cell_raw as Array).size() == 2:
				commitment_bonus["position_cell"] = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
				commitment_bonus["position_bonus"] = float(params.get("position_commit_bonus", 0.0))
		planned_hint = Tracker.get_plan(state, actor.unit_id, round_number)
		if not planned_hint.is_empty():
			commitment_bonus["plan_bonus"] = float(params.get("plan_commit_bonus", 0.0))
	var ctx: Dictionary = {
		"actor": actor, "actor_cell": actor_cell, "weapon": weapon, "pathfinder": pathfinder,
		"targets": targets, "allies": allies, "grid": grid, "cell_kind_of": cell_kind_of,
		"balance": balance, "weights": weights, "skills": skills, "squad_plan": plan,
		"danger": danger, "intent_mult": intent_mult, "field": field, "scenario": scenario,
		"tactical": tactical, "role_id": role_id, "directive": directive, "primitives": primitives,
		"commitment_bonus": commitment_bonus, "planned_hint": planned_hint,
		"recent_cells": recent_cells,
	}
	var result: Dictionary = Planner.plan(ctx)
	var decision: AiDecision = result.get("decision", null) as AiDecision
	if decision == null:
		push_error("TacticalAi: AiActionPlanner 未返回决策（u%d）" % actor.unit_id)
		var err_dec: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, "planner_error")
		err_dec.explain_source = "planner_error"
		return err_dec
	decision.planned_action = result.get("planned_action", {}) as Dictionary
	decision.role_id = role_id
	decision.directive_id = directive
	if decision.reason_code.is_empty():
		decision.reason_code = decision.reason if not decision.reason.is_empty() else AiDecision.kind_name(decision.kind).to_lower()
	var kept: Dictionary = {"target": false, "position": false, "plan": false}
	var bonus_target_id: int = int(commitment_bonus.get("target_unit_id", -1))
	if bonus_target_id >= 0:
		if decision.target_unit_id == bonus_target_id \
				or int(decision.planned_action.get("target_unit_id", -1)) == bonus_target_id \
				or float(decision.breakdown.get("target_commit", 0.0)) > 0.0001:
			kept["target"] = true
	if float(commitment_bonus.get("position_bonus", 0.0)) > 0.0001 \
			and float(decision.breakdown.get("commitment_position_bonus", 0.0)) > 0.0001:
		kept["position"] = true
	if float(commitment_bonus.get("plan_bonus", 0.0)) > 0.0001 \
			and float(decision.breakdown.get("commitment_plan_bonus", 0.0)) > 0.0001:
		kept["plan"] = true
	decision.commitment_kept = kept
	Explainer.attach_diagnostics(decision, actor, scenario, plan, weights, intent_mult, "planner", result.get("candidates", []) as Array, true)
	Explainer.enrich(decision, role_id, directive)
	return decision


## 【威权时代】额外回合的走位（AP 只能移动；不能开火/技能/换弹/开门）。
## 口径：优先寻找「我方最少单位数量具有 LoS 的掩体后阵位」；复用 TacticalPosition.guard_value。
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
