class_name AiIntentBoard
extends RefCounted
## 逻辑层：敌方意图预览（Into the Breach 式「先公示、再执行」）。
##
## 为什么要它：玩家要能**在敌人动手之前**看懂「它想打哪格 / 往哪走」，才谈得上反制；
## 对我们自己的工程也有价值 —— 意图是纯函数产物，可以直接断言「公示 == 实际执行」。
##
## 边界：只调用 AiBrain.decide（纯决策，不改状态、不提交行动），再把决策投影成可显示的数据。
## 真正执行仍然由 AiDriver 在敌人回合里重新决策；两者确定性一致（同一世界状态同一结果）。

## 投影成一条意图：unit_id / kind / label / from_cell / target_cell / target_unit_id。
static func preview_of(
	actor: UnitState,
	scenario: BattleScenario,
	session: BattleSession,
	pathfinder: BattlePathfinder,
	balance: CombatBalance,
	danger: AiDangerMap = null
) -> Dictionary:
	if actor == null or scenario == null or session == null or not actor.is_active():
		return {}
	var grid: GridState = scenario.grid
	if grid == null or not grid.has_unit(actor.unit_id):
		return {}
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var target_list: Array = []
	var allies: Array = []
	for unit: UnitState in scenario.units:
		if not unit.is_active():
			continue
		if unit.side == actor.side:
			allies.append(unit)
		else:
			target_list.append(unit)
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	var decision: AiDecision = AiBrain.decide(
		actor, actor_cell, scenario.main_weapon_of(actor.unit_id), pathfinder,
		target_list, grid, Callable(grid, "cell_kind_at"), balance, weights, allies,
		scenario.character_skills_of(actor.unit_id), scenario.ai_style_of(actor.unit_id), danger)
	return project(actor, actor_cell, decision, grid)


## 把一次决策投影成「可显示/可断言」的意图。END_TURN 不产生意图（返回空字典）。
static func project(actor: UnitState, actor_cell: Vector2i, decision: AiDecision,
		grid: GridState) -> Dictionary:
	if actor == null or decision == null:
		return {}
	var out: Dictionary = {
		"unit_id": actor.unit_id,
		"kind": decision.kind,
		"label": AiDecision.kind_name(decision.kind),
		"from_cell": actor_cell,
		"target_cell": actor_cell,
		"target_unit_id": decision.target_unit_id,
	}
	match decision.kind:
		AiDecision.Kind.END_TURN:
			return {}
		AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO:
			var target_cell: Vector2i = grid.get_cell_of(decision.target_unit_id) \
				if grid != null else Vector2i(-1, -1)
			out["target_cell"] = target_cell
			out["label"] = "攻击" if decision.kind == AiDecision.Kind.ATTACK else "连击"
		AiDecision.Kind.MOVE:
			out["target_cell"] = decision.dest_cell
			out["label"] = "移动"
		AiDecision.Kind.OPEN_DOOR:
			out["target_cell"] = decision.dest_cell
			out["label"] = "开门"
		AiDecision.Kind.HEAL:
			var heal_cell: Vector2i = grid.get_cell_of(decision.target_unit_id) \
				if grid != null else actor_cell
			out["target_cell"] = heal_cell
			out["label"] = "治疗"
		AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE, AiDecision.Kind.SKILL_BURN:
			var skill_cell: Vector2i = actor_cell
			if decision.kind == AiDecision.Kind.SKILL_BURN and decision.direction != Vector2i.ZERO:
				skill_cell = actor_cell + decision.direction
			out["target_cell"] = skill_cell
			out["label"] = "技能：%s" % str(decision.skill_id)
		AiDecision.Kind.OVERWATCH:
			out["label"] = "监视"
		AiDecision.Kind.RELOAD:
			out["label"] = "换弹"
		_:
			out["label"] = AiDecision.kind_name(decision.kind)
	return out


## 一次算完某一方所有单位的意图（威胁图只建一次：威胁源对同阵营是同一批人）。
static func preview_all(
	scenario: BattleScenario,
	session: BattleSession,
	pathfinder: BattlePathfinder,
	balance: CombatBalance,
	side: int
) -> Array:
	var out: Array = []
	if scenario == null or session == null or scenario.grid == null:
		return out
	var threats: Array = []
	for unit: UnitState in scenario.units:
		if unit.is_active() and unit.side != side:
			threats.append(unit)
	var weights: AiWeights = AiWeights.load_from()
	var danger: AiDangerMap = AiDangerMap.build(
		null, threats, scenario.grid, Callable(scenario.grid, "cell_kind_at"), weights,
		Callable(scenario, "main_weapon_of"), session.round_number())
	for unit: UnitState in scenario.units:
		if not unit.is_active() or unit.side != side:
			continue
		var entry: Dictionary = preview_of(unit, scenario, session, pathfinder, balance, danger)
		if not entry.is_empty():
			out.append(entry)
	return out
