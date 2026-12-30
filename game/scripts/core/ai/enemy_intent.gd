class_name EnemyIntent
extends RefCounted
## 逻辑层：敌人「下一手」的意图（图标 + P4 可读预览快照）。
##
## 图标仍只有四个（move / shoot / wait / other），穷举全部决策；P4 新增只读 Preview：
## 角色、指令、目标、保护 HVT、集火、移动落点、评分项与承诺，全部来自同一份 AiDecision。
## 与执行器同源：AiDriver.preview_decision()/submit_one() 共用决策构建路径；
## preview 只读，不提交动作、不写承诺、不写决策日志。

const ICON_MOVE: StringName = &"move"
const ICON_SHOOT: StringName = &"shoot"
const ICON_WAIT: StringName = &"wait"
const ICON_OTHER: StringName = &"other"
const ICONS: Array[StringName] = [ICON_MOVE, ICON_SHOOT, ICON_WAIT, ICON_OTHER]
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")


## 决策 -> 图标。穷举所有 Kind（新增 Kind 时编译器不会提醒，所以这里用 _ 兜 other，
## 并在 test_enemy_intent_icon 里逐个 Kind 枚举断言）。
static func icon_of(decision: AiDecision) -> StringName:
	if decision == null:
		return ICON_OTHER
	match decision.kind:
		AiDecision.Kind.MOVE:
			return ICON_MOVE
		AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO:
			return ICON_SHOOT
		AiDecision.Kind.END_TURN:
			return ICON_WAIT
		_:
			return ICON_OTHER


## 这个单位「下一手」会做什么（图标）。拿不到决策时返回空串（调用方不画）。
static func of_unit(actor: UnitState, scenario: BattleScenario, session: BattleSession,
		pathfinder: BattlePathfinder, balance: CombatBalance, p_inputs: Dictionary) -> StringName:
	var decision: AiDecision = decide_next(actor, scenario, session, pathfinder, balance, p_inputs)
	if decision == null:
		return &""
	return icon_of(decision)


## 和 AiDriver.submit_one() **同一批输入**算一次决策（不提交、不改状态）。
## p_inputs 可包含 "weapon"（AiWeaponChoice 选择结果）与 "fixed_cycle_decision"（BOSS 固定循环只读决策）。
static func decide_next(actor: UnitState, scenario: BattleScenario, session: BattleSession,
		pathfinder: BattlePathfinder, balance: CombatBalance, p_inputs: Dictionary) -> AiDecision:
	if actor == null or scenario == null or session == null or pathfinder == null:
		return null
	if not actor.is_active():
		return null
	var grid: GridState = scenario.grid
	if grid == null or not grid.has_unit(actor.unit_id):
		return null
	if p_inputs.is_empty():
		return null
	var fixed_raw: Variant = p_inputs.get("fixed_cycle_decision", null)
	if fixed_raw is AiDecision:
		return fixed_raw as AiDecision
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	var weapon: WeaponState = p_inputs.get("weapon", null) as WeaponState
	if weapon == null:
		weapon = scenario.main_weapon_of(actor.unit_id)
	return AiBrain.decide(
		actor, grid.get_cell_of(actor.unit_id), weapon,
		pathfinder, p_inputs.get("targets", []), grid,
		Callable(grid, "cell_kind_at"), balance, weights, p_inputs.get("allies", []),
		scenario.character_skills_of(actor.unit_id), p_inputs.get("squad_plan", {}),
		p_inputs.get("danger", null) as AiDangerMap,
		p_inputs.get("intent_mult", {}),
		p_inputs.get("field", null) as AiPathField, scenario)


## P4：由一次决策构建可读 Preview 快照（core 只读；UI 只读消费）。
static func preview_of_decision(decision: AiDecision, actor: UnitState, plan: Dictionary,
		scenario: BattleScenario = null) -> Dictionary:
	if decision == null or actor == null:
		return {}
	var plan_dict: Dictionary = plan if plan is Dictionary else {}
	var role_id: String = decision.role_id
	if role_id.is_empty():
		var roles_raw: Variant = plan_dict.get("roles", {})
		if roles_raw is Dictionary:
			var roles: Dictionary = roles_raw as Dictionary
			role_id = str(roles.get(actor.unit_id, roles.get(str(actor.unit_id), "")))
	var directive_id: String = decision.directive_id
	if directive_id.is_empty():
		directive_id = str(plan_dict.get("directive", ""))
	var role_display: String = Explainer.role_display_name(role_id)
	var directive_display: String = Explainer.directive_display_name(directive_id)
	var protect_ids: Array = []
	var protect_raw: Variant = plan_dict.get("protect_target_ids", [])
	if protect_raw is Array:
		for raw_id: Variant in (protect_raw as Array):
			if typeof(raw_id) == TYPE_INT or typeof(raw_id) == TYPE_FLOAT:
				protect_ids.append(int(raw_id))
	var focus_target_id: int = int(plan_dict.get("focus_target_id", -1))
	var is_protector: bool = role_id == "protector" and not protect_ids.is_empty()
	var is_protected_hvt: bool = (not is_protector) and protect_ids.has(actor.unit_id)
	var effective_target: int = decision.target_unit_id
	if effective_target < 0 and not decision.skill_target_ids.is_empty():
		effective_target = decision.skill_target_ids[0]
	var planned_target: int = int(decision.planned_action.get("target_unit_id", -1))
	var is_focus_target: bool = focus_target_id >= 0 \
		and (effective_target == focus_target_id or planned_target == focus_target_id)
	var is_focus_attacker: bool = directive_id == "FOCUS" and role_id != "protector"
	var target_cell: Vector2i = Vector2i(-1, -1)
	if scenario != null and scenario.grid != null:
		if effective_target >= 0:
			target_cell = scenario.grid.get_cell_of(effective_target)
		elif decision.dest_cell.x >= 0 and (decision.kind == AiDecision.Kind.ATTACK or decision.kind == AiDecision.Kind.SKILL_BURN \
				or decision.kind == AiDecision.Kind.SKILL_AREA or decision.kind == AiDecision.Kind.SKILL_ROCKET):
			target_cell = decision.dest_cell
	var reason_code: String = decision.reason_code
	if reason_code.is_empty():
		reason_code = decision.reason if not decision.reason.is_empty() else AiDecision.kind_name(decision.kind).to_lower()
	var short_base: String = role_display if not role_display.is_empty() else "敌人"
	var short_label: String = short_base
	if is_protected_hvt:
		short_label = short_base + " 被护卫"
	elif is_protector:
		short_label = short_base
	var items: Array = decision.score_breakdown.duplicate(true)
	if items.is_empty():
		items = Explainer.score_items(decision, 6)
	var reason_text: String = Explainer.reason_text(decision)
	return {
		"unit_id": actor.unit_id,
		"icon": icon_of(decision),
		"role_id": role_id,
		"role_display": role_display,
		"directive_id": directive_id,
		"directive_display": directive_display,
		"action_kind": decision.kind,
		"action_name": AiDecision.kind_name(decision.kind),
		"action_text": Explainer.action_text(decision),
		"reason_code": reason_code,
		"reason_text": reason_text,
		"target_unit_id": effective_target,
		"target_cell": target_cell,
		"dest_cell": decision.dest_cell,
		"path": decision.path.duplicate(),
		"skill_id": String(decision.skill_id),
		"skill_label": Explainer.sanitize_for_ui(decision.skill_label),
		"protect_target_ids": protect_ids,
		"is_protector": is_protector,
		"is_protected_hvt": is_protected_hvt,
		"focus_target_id": focus_target_id,
		"is_focus_target": is_focus_target,
		"is_focus_attacker": is_focus_attacker,
		"score": decision.score,
		"score_items": items,
		"commitment_kept": decision.commitment_kept.duplicate(true),
		"planned_action": decision.planned_action.duplicate(true),
		"short_label": short_label,
	}


## P4：与 AiDriver.preview_inputs() 同源的只读 Preview（保留旧入口；图标 = preview.icon）。
static func preview_of_unit(actor: UnitState, scenario: BattleScenario, session: BattleSession,
		pathfinder: BattlePathfinder, balance: CombatBalance, p_inputs: Dictionary) -> Dictionary:
	var decision: AiDecision = decide_next(actor, scenario, session, pathfinder, balance, p_inputs)
	if decision == null:
		return {}
	var plan: Dictionary = p_inputs.get("squad_plan", {}) as Dictionary
	return preview_of_decision(decision, actor, plan, scenario)
