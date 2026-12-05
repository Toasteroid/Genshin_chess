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
			# 待机也要公示：否则「少数敌人完全没有意图」看起来像 UI 坏了
			# （用户 2026-12-05 报障：只看到脚底一个圈，没有线）
			out["label"] = "待机"
			out["target_cell"] = actor_cell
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
			# 公示用中文名；拿不到名字就写「技能」，绝不把内部 id 暴露到界面上
			# （真机 2026-12-05 截图：单位脚下写着「技能: fatui_guerrilla_aim」）
			out["label"] = decision.skill_label if not decision.skill_label.is_empty() else "技能"
		AiDecision.Kind.OVERWATCH:
			out["label"] = "监视"
		AiDecision.Kind.RELOAD:
			out["label"] = "换弹"
		_:
			out["label"] = AiDecision.kind_name(decision.kind)
	return out


## 一次性结束回合的动作（所以只有第一 AP，只有蓝色）。
## 依据：主武器开火 = 消耗全部剩余 AP 并结束回合（battle_intents.try_fire 口径），
## 技能/监视/结束回合同理。RELOAD/HEAL/MOVE/OPEN_DOOR 不在此列。
const TURN_ENDING_KINDS: Array[int] = [
	AiDecision.Kind.ATTACK,
	AiDecision.Kind.COMBO,
	AiDecision.Kind.SKILL_AIM,
	AiDecision.Kind.SKILL_DEFENSE,
	AiDecision.Kind.SKILL_BURN,
	AiDecision.Kind.OVERWATCH,
	AiDecision.Kind.END_TURN,
]


## 预览一个单位本回合最多 max_steps 步计划（Into the Breach 式「先公示、再执行」）。
##
## 第二 AP 的算法（用户 2026-12-05 选的口径：快照试跑）：
##   在真实状态上算出第一 AP -> **快照 + 模拟它的位移** -> 用剩余 AP 再决策 -> **还原快照**。
## 只模拟位移/开门这类不改伤害的决定；开火/技能本身就结束回合，不存在第二 AP。
##
## 硬约束：本函数**绝不能**让外部状态发生变化。任何还原失败都会 push_error（禁止静默失败）。
static func preview_steps(
	actor: UnitState,
	scenario: BattleScenario,
	session: BattleSession,
	pathfinder: BattlePathfinder,
	balance: CombatBalance,
	danger: AiDangerMap = null,
	max_steps: int = 2,
	field: AiPathField = null
) -> Array:
	if actor == null or scenario == null or session == null or not actor.is_active():
		return []
	var grid: GridState = scenario.grid
	if grid == null or not grid.has_unit(actor.unit_id):
		return []
	var saved_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var saved_ap: int = actor.get_ap()
	var opened_door: Vector2i = Vector2i(-1, -1)
	var opened_kind: int = -1
	var saved_ammo: int = -1
	var steps: Array = []
	var cursor: Vector2i = saved_cell
	var ap_left: int = saved_ap
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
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
	var style_id: StringName = scenario.ai_style_of(actor.unit_id)
	for index: int in max_steps:
		if ap_left <= 0 and index > 0:
			break
		actor.set_ap(ap_left)
		var decision: AiDecision = AiBrain.decide(
			actor, cursor, weapon, pathfinder, target_list, grid,
			Callable(grid, "cell_kind_at"), balance, weights, allies,
			scenario.character_skills_of(actor.unit_id), style_id, danger, {}, field)
		if decision == null:
			break
		var step: Dictionary = _step_of(actor, cursor, decision, grid, index + 1)
		if step.is_empty():
			break
		steps.append(step)
		if decision.kind in TURN_ENDING_KINDS:
			break
		var cost: int = _ap_cost_of(decision, actor)
		if cost < 0:
			break
		# 快照 -> 模拟这一步对棋盘的影响（只处理不改伤害的类型）
		if decision.kind == AiDecision.Kind.MOVE and not decision.dest_cell == cursor:
			grid.place_unit(actor.unit_id, decision.dest_cell)
			pathfinder.sync_cells([cursor, decision.dest_cell])
			cursor = decision.dest_cell
		elif decision.kind == AiDecision.Kind.RELOAD:
			# 换弹会补满弹匣：不模拟的话「预览的第二步」会一直是换弹，和实际不符
			if weapon != null and saved_ammo < 0:
				saved_ammo = weapon.ammo
				weapon.reload()
		elif decision.kind == AiDecision.Kind.OPEN_DOOR:
			opened_door = decision.dest_cell
			opened_kind = grid.cell_kind_at(opened_door)
			grid.set_cell_kind(opened_door, CellKind.Type.OPEN)
			pathfinder.sync_cells([opened_door])
		ap_left = maxi(0, ap_left - cost)
		if ap_left <= 0:
			break
	# ---- 还原（无论如何都要走这里） ----
	actor.set_ap(saved_ap)
	grid.place_unit(actor.unit_id, saved_cell)
	pathfinder.sync_cells([cursor, saved_cell])
	if opened_kind >= 0 and opened_door.x >= 0:
		grid.set_cell_kind(opened_door, opened_kind)
		pathfinder.sync_cells([opened_door])
	if saved_ammo >= 0 and weapon != null:
		weapon.ammo = saved_ammo
	if grid.get_cell_of(actor.unit_id) != saved_cell or actor.get_ap() != saved_ap:
		push_error("AiIntentBoard: 预览还原失败 u%d（cell %s->%s, ap %d->%d）" % [
			actor.unit_id, str(saved_cell), str(grid.get_cell_of(actor.unit_id)),
			saved_ap, actor.get_ap()])
	return steps


## 一次算完某一方的全部意图（每个单位最多两步）。威胁图只建一次：同阵营威胁源相同。
static func preview_all(
	scenario: BattleScenario,
	session: BattleSession,
	pathfinder: BattlePathfinder,
	balance: CombatBalance,
	side: int
) -> Dictionary:
	var out: Dictionary = {}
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
	var field: AiPathField = null
	var sample: UnitState = null
	for unit: UnitState in scenario.units:
		if unit.is_active() and unit.side != side:
			sample = unit
			break
	if sample != null:
		field = AiPathField.build(scenario.grid, pathfinder, threats, 80, false)
	for unit: UnitState in scenario.units:
		if not unit.is_active() or unit.side != side:
			continue
		var steps: Array = preview_steps(
			unit, scenario, session, pathfinder, balance, danger, 2, field)
		if not steps.is_empty():
			out[unit.unit_id] = steps
	return out


## 单步决策 -> 可显示的 step（path 含起点，target_cell 是这一手的「落点/目标格」）。
static func _step_of(actor: UnitState, actor_cell: Vector2i, decision: AiDecision,
		grid: GridState, ap_index: int) -> Dictionary:
	if actor == null or decision == null:
		return {}
	var base: Dictionary = project(actor, actor_cell, decision, grid)
	if base.is_empty():
		return {}
	base["ap_index"] = ap_index
	base["fire"] = decision.kind == AiDecision.Kind.ATTACK \
		or decision.kind == AiDecision.Kind.COMBO
	var path: Array = [actor_cell]
	match decision.kind:
		AiDecision.Kind.MOVE:
			for cell: Vector2i in decision.path:
				if cell != actor_cell:
					path.append(cell)
		AiDecision.Kind.OPEN_DOOR:
			if decision.dest_cell != actor_cell:
				path.append(decision.dest_cell)
		_:
			pass
	base["path"] = path
	return base


## 这一步花多少 AP；-1 = 不知道（调用方应停止预览，避免瞎猜）。
static func _ap_cost_of(decision: AiDecision, actor: UnitState) -> int:
	match decision.kind:
		AiDecision.Kind.OPEN_DOOR:
			return 0
		AiDecision.Kind.MOVE:
			var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
			return int(ApEconomy.move_cost(decision.path.size(), speed).ap)
		AiDecision.Kind.RELOAD:
			return 1
		AiDecision.Kind.HEAL:
			return 1
		_:
			return -1

