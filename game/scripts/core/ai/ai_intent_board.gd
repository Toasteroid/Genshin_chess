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
	# 目标/友军口径与 AiDriver.submit_one() 一致（见 preview_steps 的说明）
	var target_list: Array = AiDriver.hostiles_of(actor, scenario)
	var ally_list: Array = AiDriver.allies_of(actor, scenario)
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	var decision: AiDecision = AiBrain.decide(
		actor, actor_cell, scenario.main_weapon_of(actor.unit_id), pathfinder,
		target_list, grid, Callable(grid, "cell_kind_at"), balance, weights, ally_list,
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
## 依据：主武器开火 = 消耗全部剩余 AP 并结束回合（battle_intents.try_fire 口径）。
## **技能不在此列**：敌方技能的 AP 代价 / 是否结束回合写在技能数据里
## （CharacterSkill.ap_cost 与 ends_turn），由 _ends_turn() 现读 ——
## 写死成「技能都结束回合」会让「精确瞄准(1AP) + 移动」这种两手计划只公示第一手，
## 玩家看到的意图就少了后半段（2026-12-06 真机：u6 公示只有精确瞄准，实际还走了一步）。
const TURN_ENDING_KINDS: Array[int] = [
	AiDecision.Kind.ATTACK,
	AiDecision.Kind.COMBO,
	AiDecision.Kind.OVERWATCH,
	AiDecision.Kind.END_TURN,
]


## 这一步做完是否就结束回合（技能看数据：ends_turn）。
static func _ends_turn(decision: AiDecision, actor: UnitState,
		scenario: BattleScenario) -> bool:
	if decision.kind in TURN_ENDING_KINDS:
		return true
	var skill: CharacterSkill = _skill_of(decision, actor, scenario)
	return skill != null and skill.ends_turn


static func _skill_of(decision: AiDecision, actor: UnitState,
		scenario: BattleScenario) -> CharacterSkill:
	match decision.kind:
		AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE, AiDecision.Kind.SKILL_BURN:
			return AiSkillActions.skill_by_id(actor, scenario, decision.skill_id)
		_:
			return null


## 一个回合里最多公示几手：AP 2 + 前置的 0 AP 技能（精确瞄准这类）也是独立的一手。
## 用户口径（2026-12-06）：「精确瞄准、移动、移动」三步必须全画出来。
const MAX_STEPS: int = 4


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
	max_steps: int = MAX_STEPS,
	field: AiPathField = null,
	intent_mult: Dictionary = {},
	targets: Array = [],
	allies: Array = [],
	p_ap_spent: int = 0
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
	# 技能模拟：预览第二手时，第一手已经放过的技能必须进入 CD，
	# 否则 AI 的选技能门槛（get_skill_cd()>0）看不出它刚放过，会把同一个技能再挑一次 ——
	# 真机表现就是「两个 AP 是技能+移动，意图却只显示技能（还是黄圈，因为两步同格叠着画）」。
	var saved_skill_cd: Dictionary = {}
	var steps: Array = []
	var cursor: Vector2i = saved_cell
	var ap_left: int = saved_ap
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	# 目标/友军清单必须与 AiDriver.submit_one() **同一口径**：公示和真正执行的决策如果各算一套，
	# 同一局面会得出两条不同路线（用户 2026-12-06 真机：意图线整条挂在敌人的旧位置）。
	var target_list: Array = targets.duplicate() if not targets.is_empty() \
		else AiDriver.hostiles_of(actor, scenario)
	var ally_list: Array = allies.duplicate() if not allies.is_empty() \
		else AiDriver.allies_of(actor, scenario)
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	var style_id: StringName = scenario.ai_style_of(actor.unit_id)
	# 颜色口径（用户 2026-12-06 明确）：**蓝 = 第一 AP 之前/第一 AP 这一手**，
	# 后面的手才是黄。0 AP 技能（精确瞄准）不花 AP，所以它和"第一 AP 的移动"都是蓝的；
	# 「精确瞄准、移动(AP1)、移动(AP2)」=> 蓝 / 蓝 / 黄。
	var spent: int = maxi(0, p_ap_spent)
	for index: int in max_steps:
		if ap_left <= 0 and index > 0:
			break
		actor.set_ap(ap_left)
		var decision: AiDecision = AiBrain.decide(
			actor, cursor, weapon, pathfinder, target_list, grid,
			Callable(grid, "cell_kind_at"), balance, weights, ally_list,
			scenario.character_skills_of(actor.unit_id), style_id, danger, intent_mult, field)
		if decision == null:
			break
		var step: Dictionary = _step_of(actor, cursor, decision, grid, 1 if spent <= 0 else 2)
		if step.is_empty():
			break
		steps.append(step)
		_simulate_skill_cooldown(actor, decision, scenario, saved_skill_cd)
		if _ends_turn(decision, actor, scenario):
			break
		var cost: int = _ap_cost_of(decision, actor, scenario)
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
		spent += cost
		if ap_left <= 0:
			break
	# ---- 还原（无论如何都要走这里） ----
	for skill_key: Variant in saved_skill_cd.keys():
		actor.set_skill_cd(StringName(str(skill_key)), int(saved_skill_cd[skill_key]))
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


## 一次算完某一方的全部意图（每个单位最多两步）。
##
## p_inputs_of（可选）：unit -> {targets, allies, danger, field, intent_mult}，即
## AiDriver.preview_inputs()。给了就用**执行器同一批**输入（每个单位各自一份，含自己的 AI profile
## 权重与战略乘数）；没给才退回「本函数自建一份共享威胁图」的旧口径（旧口径与执行器不同源，
## 公示的计划可能与实际执行不一致）。
static func preview_all(
	scenario: BattleScenario,
	session: BattleSession,
	pathfinder: BattlePathfinder,
	balance: CombatBalance,
	side: int,
	p_inputs_of: Callable = Callable(),
	p_ap_spent: int = 0
) -> Dictionary:
	var out: Dictionary = {}
	if scenario == null or session == null or scenario.grid == null:
		return out
	var has_inputs: bool = p_inputs_of.is_valid()
	var threats: Array = []
	for unit: UnitState in scenario.units:
		if unit.is_active() and unit.side != side:
			threats.append(unit)
	var danger: AiDangerMap = null
	var field: AiPathField = null
	if not has_inputs:
		var weights: AiWeights = AiWeights.load_from()
		danger = AiDangerMap.build(
			null, threats, scenario.grid, Callable(scenario.grid, "cell_kind_at"), weights,
			Callable(scenario, "main_weapon_of"), session.round_number())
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
		var inputs: Dictionary = {}
		if has_inputs:
			var raw: Variant = p_inputs_of.call(unit)
			if raw is Dictionary:
				inputs = raw
		var steps: Array = preview_steps(
			unit, scenario, session, pathfinder, balance,
			inputs.get("danger", danger) as AiDangerMap, MAX_STEPS,
			inputs.get("field", field) as AiPathField,
			inputs.get("intent_mult", {}),
			inputs.get("targets", []),
			inputs.get("allies", []),
			p_ap_spent)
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


## 模拟「这一手把技能用掉了」：给它的技能写完 CD（原值记进 p_backup 供还原）。
## 只做决策相关的那一半 —— 释放本身的效果（Hediff/伤害）由真正的执行器去做。
static func _simulate_skill_cooldown(actor: UnitState, decision: AiDecision,
		scenario: BattleScenario, p_backup: Dictionary) -> void:
	var skill: CharacterSkill = _skill_of(decision, actor, scenario)
	if skill == null:
		return
	var key: String = String(skill.id)
	if not p_backup.has(key):
		p_backup[key] = actor.get_skill_cd(skill.id)
	actor.set_skill_cd(skill.id, maxi(1, skill.cd))


## 这一步花多少 AP；-1 = 不知道（调用方应停止预览，避免瞎猜）。
## 技能走技能数据（和 AiSkillActions 提交时用的是同一个 ap_cost），不许在这里另写一份。
static func _ap_cost_of(decision: AiDecision, actor: UnitState,
		scenario: BattleScenario) -> int:
	var skill: CharacterSkill = _skill_of(decision, actor, scenario)
	if skill != null:
		return maxi(0, skill.ap_cost)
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

