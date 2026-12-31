class_name AiDriver
extends RefCounted
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const WeaponChoice = preload("res://scripts/core/ai/ai_weapon_choice.gd")
const Track = preload("res://scripts/core/ai/ai_commitment_tracker.gd")
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
## 逻辑层：把 AiDecision 翻译成具体的 BattleAction，并交给 BattleSession.submit()。
##
## 边界（必须守住）：
##   · AI 不拥有任何状态，也不直接改 UnitState / GridState —— 只读它们。
##   · 一次调用只提交 **一个** 行动，不写推进循环；推进循环属于表现层（B 方案，A-05）。
##   · 移动的落格由 BattleAction 回调触发，仍然走 GridState.place_unit（唯一所有者，A-17）。
##
## 换阵营单位、召唤物、剧情化撤退都不在本类职责内。


var balance: CombatBalance = null
var weights: AiWeights = null
## 防左右横跳：同一回合内，禁止“刚走过来的格子”立刻走回去。
var _move_round: int = -1
var _move_from: Dictionary = {}
var _move_to: Dictionary = {}

## 上一次 submit_one() 的行动是否真的被 BattleSession 接受（用于避免调用方空转）
var last_submitted: bool = false

## 威胁图缓存：同一大回合 + 同一阵营只算一次（一次 build 要扫包围盒里的所有格）
var _danger: AiDangerMap = null
## 路线距离场缓存（本大回合 + 本阵营）
var _field: AiPathField = null
var _field_round: int = -1
var _field_side: int = -1
var _danger_round: int = -1
var _danger_side: int = -1
## 战略层意图乘数（按 回合+阵营 缓存；默认空 = 不改行为）


func _init(p_balance: CombatBalance, p_weights: AiWeights = null) -> void:
	balance = p_balance
	weights = p_weights if p_weights != null else AiWeights.load_from()


## 让当前单位走一步 AI。返回它做了什么（END_TURN 时调用方负责 session.end_turn()）。
func submit_one(session: BattleSession, scenario: BattleScenario, pathfinder: BattlePathfinder) -> AiDecision:
	if session == null or scenario == null:
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_session")
	var actor: UnitState = session.current_unit()
	if actor == null:
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_actor")
	if scenario.get("ai_state") != null:
		scenario.ai_state.round = maxi(0, session.round_number())

	var built: Dictionary = _build_decision(session, scenario, actor, pathfinder)
	if not bool(built.get("ok", false)):
		return AiDecision.make(AiDecision.Kind.END_TURN, str(built.get("error", "invalid_context")))
	var decision: AiDecision = built.get("decision", null) as AiDecision
	if decision == null:
		return AiDecision.make(AiDecision.Kind.END_TURN, "invalid_context")
	var weapon: WeaponState = built.get("weapon", null) as WeaponState
	var targets: Array = built.get("targets", []) as Array
	var active_weights: AiWeights = built.get("active_weights", null) as AiWeights
	var cycle_decision: bool = bool(built.get("cycle_decision", false))
	var origin_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id) if scenario.grid != null else Vector2i(-1, -1)

	last_submitted = false
	match decision.kind:
		AiDecision.Kind.ATTACK:
			last_submitted = _submit_attack(session, scenario, actor, weapon, targets, decision)
		AiDecision.Kind.COMBO:
			last_submitted = _submit_combo(session, scenario, actor, weapon, targets, decision)
		AiDecision.Kind.HEAL:
			last_submitted = _submit_heal(session, scenario, actor, decision)
		AiDecision.Kind.MOVE:
			last_submitted = _submit_move(session, scenario, pathfinder, actor, decision)
		AiDecision.Kind.RELOAD:
			last_submitted = session.submit(
				ReloadAction.new(actor, weapon, session.event_sink()))
		AiDecision.Kind.OVERWATCH:
			last_submitted = _submit_overwatch(session, scenario, actor, weapon)
		AiDecision.Kind.SKILL_AIM:
			last_submitted = AiSkillActions.submit_aim(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_DEFENSE:
			last_submitted = AiSkillActions.submit_defense(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_BURN:
			last_submitted = AiSkillActions.submit_burn(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_AREA:
			last_submitted = AiSkillActions.submit_area(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_BASH:
			last_submitted = AiSkillActions.submit_bash(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_ROCKET:
			last_submitted = AiSkillActions.submit_rocket(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_SHIELD:
			last_submitted = AiSkillActions.submit_shield(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_CONTROL:
			last_submitted = AiSkillActions.submit_control(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_STORM:
			last_submitted = AiSkillActions.submit_storm(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_MELEE_BURST:
			last_submitted = AiSkillActions.submit_melee_burst(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_ALLY_BUFF:
			last_submitted = AiSkillActions.submit_ally_buff(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_SUMMON:
			last_submitted = AiSkillActions.submit_summon(session, scenario, actor, decision)
		AiDecision.Kind.OPEN_DOOR:
			last_submitted = _submit_open_door(session, scenario, actor, decision, pathfinder)
		AiDecision.Kind.CROUCH:
			last_submitted = _submit_crouch(session, scenario, actor)
	if not cycle_decision:
		_record_commitments(session, scenario, actor, decision, targets, active_weights, origin_cell)
	var action_seq: int = session.last_action_seq() if (last_submitted and session.has_method("last_action_seq")) else -1
	_log_ai_decision(session, scenario, actor, decision, action_seq, origin_cell)
	if cycle_decision and last_submitted:
		actor.advance_action_cycle()
	return decision


## P4.2：意图预告专用只读决策（与 submit_one 共用 _build_decision；不提交、不写承诺、不写日志、不改 actor AP/状态）。
## 注：沿用既有只读计划缓存/威胁图/路线场缓存；小队计划缓存与 round 同步与既有 preview_inputs 相同。
func preview_decision(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		pathfinder: BattlePathfinder) -> Dictionary:
	if session == null or scenario == null or actor == null or pathfinder == null:
		return {"ok": false, "error": "invalid_context", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	if not actor.is_active():
		return {"ok": false, "error": "inactive", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	var grid: GridState = scenario.grid
	if grid == null or not grid.has_unit(actor.unit_id):
		return {"ok": false, "error": "invalid_context", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	return _build_decision(session, scenario, actor, pathfinder)


## 与 submit_one / preview_decision 共用的决策构建路径（选武器 → BOSS 固定循环优先 → 小队/威胁/路线 → AiBrain → 元数据补齐）。
func _build_decision(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		pathfinder: BattlePathfinder) -> Dictionary:
	if session == null or scenario == null or actor == null or pathfinder == null:
		return {"ok": false, "error": "invalid_context", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	var grid: GridState = scenario.grid
	if grid == null:
		return {"ok": false, "error": "invalid_context", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	if actor_cell.x < 0:
		return {"ok": false, "error": "invalid_context", "decision": null, "weapon": null, "plan": {}, "inputs": {}}
	var targets: Array = hostiles_of(actor, scenario)
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
	var allies: Array = allies_of(actor, scenario)
	var active_weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if active_weights == null:
		push_error("AiDriver: 单位 %d 的 AI profile 缺失，回落到默认权重" % actor.unit_id)
		active_weights = weights
	var tactical_values: Dictionary = {}
	if scenario.has_method("tactical_of"):
		tactical_values = scenario.tactical_of(actor.unit_id).get("values", {}) as Dictionary
	# P2.1：主/副武器统一效用选择（melee_bias 权重驱动，无风格开关/单位特例）
	var weapon: WeaponState = WeaponChoice.choose(scenario, actor, actor_cell, targets, grid,
		cell_kind_of, balance, active_weights, tactical_values)
	# BOSS 固定行动循环：action_cycle 非空优先，保持游标/技能循环语义（P3 硬边界，不受角色/评分影响）
	var decision: AiDecision = null
	var cycle_decision: bool = false
	var plan: Dictionary = squad_plan_of(session, scenario, actor)
	if not actor.action_cycle.is_empty():
		decision = _fixed_cycle_decision(session, scenario, actor, actor_cell, grid, targets)
		cycle_decision = decision != null
	var danger: AiDangerMap = danger_map_of(session, scenario, actor, targets, cell_kind_of)
	var field: AiPathField = path_field_of(session, scenario, actor, targets, pathfinder)
	var intent_mult: Dictionary = Coord.multipliers_of_plan(plan)
	if decision == null:
		decision = AiBrain.decide(
			actor, actor_cell, weapon, pathfinder, targets, grid,
			cell_kind_of, balance, active_weights, allies, scenario.character_skills_of(actor.unit_id),
			plan, danger, intent_mult, field, scenario
		)
	if decision != null:
		var source_hint: String = "fixed_cycle" if cycle_decision else ""
		Explainer.fill_missing_diagnostics(decision, actor, scenario, plan, active_weights, intent_mult, source_hint, cycle_decision)
		if cycle_decision:
			if not decision.explain_plan.has("action_cycle"):
				decision.explain_plan["action_cycle"] = actor.action_cycle.duplicate()
			decision.explain_plan["action_cycle_cursor"] = actor.action_cycle_cursor
			decision.explain_source = "fixed_cycle"
		Explainer.enrich(decision, Coord.role_id_of(plan, actor.unit_id), str(plan.get("directive", "")))
	var inputs: Dictionary = {
		"targets": targets, "allies": allies, "danger": danger, "field": field,
		"squad_plan": plan, "intent_mult": intent_mult, "weapon": weapon,
	}
	return {
		"ok": decision != null, "decision": decision, "weapon": weapon, "plan": plan,
		"cycle_decision": cycle_decision, "targets": targets, "allies": allies,
		"active_weights": active_weights, "inputs": inputs,
		"error": "" if decision != null else "invalid_context",
	}


## P2.3：提交成功后更新承诺（目标/站位/跨 AP 计划）；只写 scenario.ai_state.commitments。
func _record_commitments(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		decision: AiDecision, targets: Array, active_weights: AiWeights,
		origin_cell: Vector2i = Vector2i(-1, -1)) -> void:
	if session == null or scenario == null or scenario.get("ai_state") == null or actor == null or decision == null:
		return
	var state: AiTacticalState = scenario.ai_state
	var round_number: int = maxi(0, session.round_number())
	var params: Dictionary = Track.params_from_weights(active_weights)
	var active_ids: Array = []
	for raw_u: Variant in scenario.units:
		var u: UnitState = raw_u as UnitState
		if u != null and not u.is_dead() and not u.is_gone():
			active_ids.append(u.unit_id)
	var valid_target_ids: Array = []
	for raw_t: Variant in targets:
		var t: UnitState = raw_t as UnitState
		if t != null and t.is_active() and t.can_be_targeted():
			valid_target_ids.append(t.unit_id)
	Track.release_invalid_target(state, actor.unit_id, round_number, valid_target_ids)
	Track.prune(state, active_ids, round_number)
	# 2026-12-31 反抖动：成功提交后记录最近落点（出发格 + 落点；存 AiTacticalState.units，随快照/存档/悔棋走）。
	if last_submitted:
		var mem_limit: int = maxi(1, active_weights.revisit_memory_limit) if active_weights != null else 4
		if origin_cell.x >= 0 and origin_cell.y >= 0:
			state.append_recent_cell(actor.unit_id, origin_cell, round_number, mem_limit)
		var landed: Vector2i = Vector2i(-1, -1)
		if decision.kind == AiDecision.Kind.MOVE and decision.dest_cell.x >= 0:
			landed = decision.dest_cell
		elif scenario.grid != null and scenario.grid.has_unit(actor.unit_id):
			landed = scenario.grid.get_cell_of(actor.unit_id)
		if landed.x >= 0 and landed.y >= 0:
			state.append_recent_cell(actor.unit_id, landed, round_number, mem_limit)
	if not last_submitted:
		if decision.kind == AiDecision.Kind.END_TURN:
			Track.clear_plan(state, actor.unit_id)
		return
	# 目标承诺：攻击/连击的技能目标或「移动后计划攻击」的目标
	var chosen_target: int = -1
	if decision.kind == AiDecision.Kind.ATTACK or decision.kind == AiDecision.Kind.COMBO:
		chosen_target = decision.target_unit_id
	elif not decision.planned_action.is_empty():
		chosen_target = int(decision.planned_action.get("target_unit_id", -1))
	elif _is_skill_kind(decision.kind) and decision.target_unit_id >= 0:
		chosen_target = decision.target_unit_id
	if chosen_target >= 0 and valid_target_ids.has(chosen_target):
		Track.record_target(state, actor.unit_id, chosen_target, decision.score, round_number, valid_target_ids, params)
	# 站位承诺：移动后的落点 / 原地开火或施放技能所在格
	var pos_cell: Vector2i = Vector2i(-1, -1)
	if decision.kind == AiDecision.Kind.MOVE and decision.dest_cell.x >= 0:
		pos_cell = decision.dest_cell
	elif decision.kind == AiDecision.Kind.ATTACK or decision.kind == AiDecision.Kind.COMBO or _is_skill_kind(decision.kind):
		pos_cell = scenario.grid.get_cell_of(actor.unit_id)
	if pos_cell.x >= 0 and pos_cell.y >= 0:
		Track.record_position(state, actor.unit_id, pos_cell, decision.score, round_number, params)
	# 计划承诺：跨 AP 保持；没有新计划则清除（消费/放弃）
	if not decision.planned_action.is_empty():
		Track.set_plan(state, actor.unit_id, decision.planned_action, round_number, params)
	else:
		Track.clear_plan(state, actor.unit_id)


func _is_skill_kind(kind: int) -> bool:
	match kind:
		AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE, AiDecision.Kind.SKILL_BURN, \
		AiDecision.Kind.SKILL_AREA, AiDecision.Kind.SKILL_BASH, AiDecision.Kind.SKILL_ROCKET, \
		AiDecision.Kind.SKILL_SHIELD, AiDecision.Kind.SKILL_CONTROL, AiDecision.Kind.SKILL_STORM, \
		AiDecision.Kind.SKILL_MELEE_BURST, AiDecision.Kind.SKILL_ALLY_BUFF, AiDecision.Kind.SKILL_SUMMON, \
		AiDecision.Kind.HEAL:
			return true
	return false


## P4.1：AI 决策日志（写入 BattleScenario.ai_decision_log 并输出 [AI] 控制台结构化行）。
func _log_ai_decision(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		decision: AiDecision, action_seq: int = -1, actor_cell: Vector2i = Vector2i(-1, -1)) -> void:
	if session == null or scenario == null or actor == null or decision == null:
		return
	if scenario.ai_decision_log == null:
		scenario.ai_decision_log = AiDecisionLog.new()
	var entry: Dictionary = scenario.ai_decision_log.append_decision(
		decision, maxi(0, session.round_number()), actor.unit_id, last_submitted, actor_cell)
	if entry.is_empty():
		push_error("AiDriver: 写入 AI 决策日志失败（u%d）" % actor.unit_id)
	else:
		print(str(entry.get("label", "")))
	if session.has_method("report_ai_decision_telemetry"):
		session.report_ai_decision_telemetry(scenario, actor, decision, last_submitted, action_seq)


## 路线距离场（本大回合 + 本阵营缓存）：站位打分靠它把「离敌人多远」换算成沿真实路线的距离。
## BOSS 固定行动循环（模块清单 §3.12）：按 (大回合序号 - 1) % 长度 取技能 → 构造与自由 AI 同款的 AiDecision。
## 提交仍走 submit_one 里同一个 match（没有第二套执行路径）；取不到技能/当前形态不支持 → null（回落自由 AI，并 push_warning 留痕）。
func _fixed_cycle_decision(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		actor_cell: Vector2i, grid: GridState, targets: Array) -> AiDecision:
	var size: int = actor.action_cycle.size()
	if size <= 0:
		return null
	# 按单位自己的循环游标（从 0 开始），不看全局大回合号（bug 8）
	var index: int = maxi(0, actor.action_cycle_cursor) % size
	var skill_id: String = actor.action_cycle[index]
	var skill: CharacterSkill = null
	for raw: Variant in scenario.character_skills_of(actor.unit_id):
		var candidate: CharacterSkill = raw as CharacterSkill
		if candidate != null and str(candidate.id) == skill_id:
			skill = candidate
			break
	if skill == null:
		push_warning("[AI] u%d 的行动循环第 %d 项 %s 找不到技能定义" % [actor.unit_id, index, skill_id])
		return null
	# 付不起这一手 = 这一回合结束（技能 ap=2 会把 AP 用光 → 下一次调用返回 END_TURN，回合序号自然前进）。
	# 这条不回落自由 AI：固定循环的 BOSS 不做自由决策。
	if not ApEconomy.can_purchase(actor.get_ap(), AiSkillActions.skill_cost(actor, skill)):
		return AiDecision.make(AiDecision.Kind.END_TURN, "fixed_cycle_no_ap")
	match skill.effect:
		"area_strike":
			var area: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AREA, "fixed_cycle")
			area.skill_id = skill.id
			area.skill_label = skill.display_name
			# 形状技能（strike_shape 非空）由 AiSkillActions 用 StrikeShapePolicy 生成 explicit zones；
			# 这里给一个合法 aim（最近的活跃敌对单位所在格），无目标 → 回落自由 AI。
			var aim: Vector2i = Vector2i(-1, -1)
			var best_dist: int = 1 << 30
			for raw_target: Variant in targets:
				var target: UnitState = raw_target as UnitState
				if target == null or not target.is_active():
					continue
				var cell: Vector2i = grid.get_cell_of(target.unit_id)
				if cell.x < 0:
					continue
				var dist: int = BoardMetrics.chebyshev(actor_cell, cell)
				if dist < best_dist:
					best_dist = dist
					aim = cell
			if aim.x < 0:
				return null
			area.dest_cell = aim
			return area
		"storm":
			var storm: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_STORM, "fixed_cycle")
			storm.skill_id = skill.id
			storm.skill_label = skill.display_name
			return storm
	push_warning("[AI] u%d 的固定循环技能 %s（effect=%s）当前形态尚不支持，回落自由 AI" % [
		actor.unit_id, skill_id, str(skill.effect)])
	return null


func path_field_of(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		targets: Array, pathfinder: BattlePathfinder) -> AiPathField:
	var round_number: int = session.round_number() if session != null else -1
	if _field != null and _field_round == round_number and _field_side == actor.side:
		return _field
	var flying: bool = actor.is_flying()
	# 0 = 不设步数上限：大图（如 fairy_village_01 路径 >80 步）远处目标也必须拿到路线距离，
	# 否则 route_distance 退化为 0 后会与 _door_aware_route 形成两套相反梯度，远处敌人来回折返。
	_field = AiPathField.build(scenario.grid, pathfinder, targets, 0, flying)
	_field_round = round_number
	_field_side = actor.side
	return _field


## P3：本回合小队计划（协调器统一入口；同一 round/side 复用缓存）。
func squad_plan_of(session: BattleSession, scenario: BattleScenario, actor: UnitState) -> Dictionary:
	if scenario == null or scenario.grid == null or actor == null:
		return {}
	var round_number: int = session.round_number() if session != null else int(scenario.ai_state.round)
	return Coord.ensure_plan(scenario, scenario.grid, actor.side, round_number, balance)

## 战略层：指令 -> 权重乘数（来自协调器计划；指令/角色由协调器数据驱动统一决定）。
func intent_multipliers_of(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, p_plan: Dictionary = {}) -> Dictionary:
	var plan: Dictionary = p_plan if not p_plan.is_empty() else squad_plan_of(session, scenario, actor)
	return Coord.multipliers_of_plan(plan)


## 意图公示专用：返回与 submit_one() **完全同一批**输入（目标/友军/威胁图/路线场/战略乘数）。
## 全部走同一份按回合缓存 —— 公示的计划必须和真正执行的决策同源，否则玩家看到的意图就是假的
## （2026-12-06 真机：公示的移动路线与实际走位差 3 格，意图线整条挂在旧位置）。
func preview_inputs(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		pathfinder: BattlePathfinder) -> Dictionary:
	if session == null or scenario == null or actor == null or pathfinder == null:
		return {}
	var grid: GridState = scenario.grid
	if grid == null:
		return {}
	var targets: Array = hostiles_of(actor, scenario)
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
	var plan: Dictionary = squad_plan_of(session, scenario, actor)
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var active_weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if active_weights == null:
		active_weights = weights
	var tactical_values: Dictionary = {}
	if scenario.has_method("tactical_of"):
		tactical_values = scenario.tactical_of(actor.unit_id).get("values", {}) as Dictionary
	var weapon: WeaponState = WeaponChoice.choose(scenario, actor, actor_cell, targets, grid,
		cell_kind_of, balance, active_weights, tactical_values)
	var fixed_decision: AiDecision = null
	if not actor.action_cycle.is_empty():
		fixed_decision = _fixed_cycle_decision(session, scenario, actor, actor_cell, grid, targets)
	return {
		"targets": targets,
		"allies": allies_of(actor, scenario),
		"danger": danger_map_of(session, scenario, actor, targets, cell_kind_of),
		"field": path_field_of(session, scenario, actor, targets, pathfinder),
		"squad_plan": plan,
		"intent_mult": Coord.multipliers_of_plan(plan),
		"weapon": weapon,
		"fixed_cycle_decision": fixed_decision,
	}


## 威胁图（本大回合 + 本阵营缓存）：敌人武器从 scenario 读，拿不到就用默认射程。
func danger_map_of(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		targets: Array, cell_kind_of: Callable) -> AiDangerMap:
	var round_number: int = session.round_number() if session != null else -1
	if _danger != null and _danger_round == round_number and _danger_side == actor.side:
		return _danger
	_danger = AiDangerMap.build(actor, targets, scenario.grid, cell_kind_of,
		scenario.ai_weights_of(actor.unit_id), Callable(scenario, "main_weapon_of"), round_number)
	_danger_round = round_number
	_danger_side = actor.side
	return _danger


## 开门（0 AP、不结束回合）。v2：门由决策层在「路径上第一扇闭合门」处显式提出，
## 执行层只负责把 DoorAction 压进栈并同步寻路器的固体状态。
func _submit_open_door(session: BattleSession, scenario: BattleScenario, actor: UnitState,
		decision: AiDecision, pathfinder: BattlePathfinder) -> bool:
	var cell: Vector2i = decision.dest_cell
	var action: DoorAction = DoorAction.new(
		scenario.grid, actor.unit_id, cell, Callable(pathfinder, "sync_cell"))
	var reason: String = action.reject_reason()
	if not reason.is_empty():
		push_error("AiDriver: 开门被拒（u%d @ %s）：%s" % [actor.unit_id, str(cell), reason])
		return false
	return session.submit(action)


# ---------------------------------------------------------------- 内部

## 敌方/友方以 side 区分；倒地、死亡、撤离的目标不可选中（R-15/R-16）。
static func hostiles_of(actor: UnitState, scenario: BattleScenario) -> Array:
	var out: Array = []
	if actor == null or scenario == null:
		return out
	for unit: UnitState in scenario.units:
		if unit.side == actor.side:
			continue
		if not unit.can_be_targeted():
			continue
		out.append(unit)
	return out


func _submit_attack(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	weapon: WeaponState,
	targets: Array,
	decision: AiDecision
) -> bool:
	var grid: GridState = scenario.grid
	var target: UnitState = scenario.unit_by_id(decision.target_unit_id)
	if target == null:
		return false
	var attack: AttackAction = AttackAction.new(
		actor, target, weapon,
		grid.get_cell_of(actor.unit_id), grid.get_cell_of(target.unit_id),
		target.is_on_overwatch(),
		Callable(grid, "cell_kind_at"),
		balance, session.rng, session.event_sink()
	)
	attack.on_damage = session.broadcast_damage_will
	# 【一心三用】：AI 这边同样只调 select_multi_targets 挑额外目标（不另写一份挑目标逻辑）。
	attack.extra_targets = AttackAction.select_multi_targets(
		actor, target, weapon, grid.get_cell_of(actor.unit_id), grid, balance,
		func(u: UnitState) -> bool: return u.is_on_overwatch(), scenario.units)
	return session.submit(attack)


## R-10：把欠下的那一枪打出去（0 AP、不结束回合）。
## 同阵营单位（治疗对象从这里挑）。
static func allies_of(actor: UnitState, scenario: BattleScenario) -> Array:
	var out: Array = []
	if actor == null or scenario == null:
		return out
	for unit: UnitState in scenario.units:
		if unit.side != actor.side:
			continue
		out.append(unit)
	return out


## P2.2：蹲伏/防守（核心层直接构造 CrouchAction：读 scenario.hediff_lookup，不依赖界面层）。
func _submit_crouch(session: BattleSession, scenario: BattleScenario, actor: UnitState) -> bool:
	if scenario == null or not scenario.hediff_lookup.is_valid():
		push_error("AiDriver: 蹲伏被拒（u%d）：scenario.hediff_lookup 不可用" % actor.unit_id)
		return false
	var main_weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var hediff_id: String = CrouchAction.hediff_id_for(main_weapon)
	var definition: Variant = scenario.hediff_lookup.call(hediff_id)
	if not (definition is HediffDefinition):
		push_error("AiDriver: 蹲伏被拒（u%d）：找不到蹲伏定义 %s" % [actor.unit_id, hediff_id])
		return false
	var action: CrouchAction = CrouchAction.new(actor, definition as HediffDefinition, session.event_sink())
	return session.submit(action)


## T-108：用绷带（自己或队友）。数值 / 次数 / AP 全部来自装备数据。
func _submit_heal(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	decision: AiDecision
) -> bool:
	var target: UnitState = scenario.unit_by_id(decision.target_unit_id)
	if target == null:
		return false
	var skill: Dictionary = AiBrain.heal_skill_of(actor)
	if skill.is_empty():
		return false
	var grant: Dictionary = skill["grant"]
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(
		int(grant.get("ap_cost", 1)), bool(grant.get("ends_turn", false)))
	var action: HealAction = HealAction.new(
		actor, target, int(grant.get("amount", 0)), skill["id"], cost, session.event_sink())
	if not action.reject_reason().is_empty():
		return false
	return session.submit(action)


func _submit_combo(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	weapon: WeaponState,
	targets: Array,
	decision: AiDecision
) -> bool:
	var target: UnitState = null
	for unit: UnitState in targets:
		if unit.unit_id == decision.target_unit_id:
			target = unit
			break
	if target == null:
		return false
	var grid: GridState = scenario.grid
	var combo: ComboShotAction = ComboShotAction.build(
		actor, target, weapon,
		grid.get_cell_of(actor.unit_id), grid.get_cell_of(target.unit_id),
		false, Callable(grid, "cell_kind_at"), balance, session.rng, session.event_sink()
	)
	if combo == null:
		return false
	combo.set_on_damage(Callable(session, "broadcast_damage_will"))
	return session.submit(combo)


func _submit_move(
	session: BattleSession,
	scenario: BattleScenario,
	pathfinder: BattlePathfinder,
	actor: UnitState,
	decision: AiDecision
) -> bool:
	var grid: GridState = scenario.grid
	# 逐格落格由回调完成；每次落格后同步寻路器的固体状态，避免踩到过期的拓扑
	# MOVED 事件必须在**真正落格之后**才发：早发一步，表现层重算意图时单位还在旧格子里，
	# 于是屏幕上会出现「虚线从旧格子出发」（真机 2026-12-05 截图：起点飘在敌人上方）。
	var last_cell: Vector2i = decision.path[decision.path.size() - 1]
	var on_enter: Callable = func(unit_id: int, cell: Vector2i) -> void:
		var from_cell: Vector2i = grid.get_cell_of(unit_id)
		grid.place_unit(unit_id, cell)
		pathfinder.sync_cells([from_cell, cell])
		if cell == last_cell:
			session.event_sink().append(BattleEvent.make(
				BattleEvent.Kind.MOVED, unit_id, -1, float(decision.path.size()), "ai_move"))

	var is_alive: Callable = func(unit_id: int) -> bool:
		var unit: UnitState = scenario.unit_by_id(unit_id)
		return unit != null and unit.is_active()

	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	var cost: ApEconomy.Cost = ApEconomy.move_cost(decision.path.size(), speed)
	# 兜底闸门（A-XX）：规划层已经按 ≤SPEED 夹取，这里再验一次。
	# 少了这一步，「入队成功但 step 时 abolish」会变成无限重排同一决策的死循环
	# （旧 door_approach 的真实事故：4000 步不结束战斗）。
	if not ApEconomy.can_purchase(actor.get_ap(), cost):
		push_error("AiDriver: 付不起的移动被拦下 u%d：path=%d speed=%d AP=%d"
			% [actor.unit_id, decision.path.size(), speed, actor.get_ap()])
		return false

	actor.set_move_path(decision.path)
	var move: MoveAction = MoveAction.new(
		actor.unit_id, decision.path, on_enter, is_alive,
		actor.attributes.get_final(AttributeSet.MOTIVE),
		cost, Callable(actor, "spend_ap")
	)
	return session.submit(move)


func _submit_overwatch(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	weapon: WeaponState
) -> bool:
	# 监视使用哪把枪（bug 1 唯一口径）：远程主武器优先，否则远程副武器；都没有远程武器 → 不能监视。
	# 任何装备远程武器的单位都可监视（不再依赖角色 JSON 写 reactions）。
	var registry: ReactionRegistry = scenario.reaction_registry() if scenario != null else null
	var ow_weapon: WeaponState = ReactionRegistry.pick_ranged_weapon(
		scenario.main_weapon_of(actor.unit_id), scenario.side_weapon_of(actor.unit_id)) if scenario != null else weapon
	if registry == null or ow_weapon == null or not registry.can_use(actor, ow_weapon, &"overwatch"):
		return false
	var action: BattleAction = OverwatchModule.OverwatchAction.new(
		actor, ow_weapon, scenario.grid, balance, session.rng,
		scenario.lookup(), session.register_reaction, session.event_sink(),
		scenario.reaction_registry()
	)
	return session.submit(action)