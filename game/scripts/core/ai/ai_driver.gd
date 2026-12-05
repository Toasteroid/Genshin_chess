class_name AiDriver
extends RefCounted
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
var _danger_round: int = -1
var _danger_side: int = -1
## 战略层意图乘数（按 回合+阵营 缓存；默认空 = 不改行为）
var _intent_mult: Dictionary = {}
var _intent_round: int = -1
var _intent_side: int = -1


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

	var grid: GridState = scenario.grid
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var targets: Array = _hostiles_of(actor, scenario)
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")

	var allies: Array = _allies_of(actor, scenario)
	var active_weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if active_weights == null:
		push_error("AiDriver: 单位 %d 的 AI profile 缺失，回落到默认权重" % actor.unit_id)
		active_weights = weights
	var decision: AiDecision = AiBrain.decide(
		actor, actor_cell, weapon, pathfinder, targets, grid,
		cell_kind_of, balance, active_weights, allies, scenario.character_skills_of(actor.unit_id),
		scenario.ai_style_of(actor.unit_id), danger_map_of(session, scenario, actor, targets, cell_kind_of),
		intent_multipliers_of(session, scenario, actor)
	)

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
			last_submitted = _submit_aim(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_DEFENSE:
			last_submitted = _submit_defense(session, scenario, actor, decision)
		AiDecision.Kind.SKILL_BURN:
			last_submitted = _submit_burn(session, scenario, actor, decision)
		AiDecision.Kind.OPEN_DOOR:
			last_submitted = _submit_open_door(session, scenario, actor, decision, pathfinder)
	return decision


## 战略层：本回合整波的意图 -> 权重乘数（AiWeights.squad_intent_enabled 打开才生效）。
func intent_multipliers_of(session: BattleSession, scenario: BattleScenario,
		actor: UnitState) -> Dictionary:
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null or not weights.squad_intent_enabled:
		return {}
	var round_number: int = session.round_number() if session != null else -1
	if _intent_round == round_number and _intent_side == actor.side:
		return _intent_mult
	var situation: AiSquadIntent.Situation = AiSquadIntent.situation_of(
		scenario, scenario.grid, actor.side)
	var intent: int = AiSquadIntent.select(situation)
	_intent_mult = AiSquadIntent.weight_multipliers(intent)
	_intent_round = round_number
	_intent_side = actor.side
	return _intent_mult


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
func _hostiles_of(actor: UnitState, scenario: BattleScenario) -> Array:
	var out: Array = []
	for unit: UnitState in scenario.units:
		if unit.side == actor.side:
			continue
		if not unit.can_be_targeted():
			continue
		out.append(unit)
	return out


func _skill_by_id(actor: UnitState, scenario: BattleScenario, skill_id: StringName) -> CharacterSkill:
	for raw: Variant in scenario.character_skills_of(actor.unit_id):
		var skill: CharacterSkill = raw as CharacterSkill
		if skill != null and skill.id == skill_id:
			return skill
	return null


func _hediff_definition(scenario: BattleScenario, skill: CharacterSkill) -> HediffDefinition:
	if skill == null or skill.hediff.is_empty() or not scenario.hediff_lookup.is_valid():
		return null
	return scenario.hediff_lookup.call(skill.hediff) as HediffDefinition


func _submit_aim(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	decision: AiDecision
) -> bool:
	var skill: CharacterSkill = _skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = _hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(skill.ap_cost, skill.ends_turn)
	var action: HediffSelfAction = HediffSelfAction.new(
		actor, definition, session.event_sink(), cost)
	action.skill_id = skill.id
	action.cooldown = skill.cd
	return session.submit(action)


func _submit_defense(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	decision: AiDecision
) -> bool:
	var skill: CharacterSkill = _skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = _hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	var targets: Array[UnitState] = []
	for id: int in decision.skill_target_ids:
		var unit: UnitState = scenario.unit_by_id(id)
		if unit != null and unit.is_active():
			targets.append(unit)
	if targets.is_empty():
		targets.append(actor)
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(skill.ap_cost, skill.ends_turn)
	var action: DefenseBuffAction = DefenseBuffAction.new(
		actor, targets, definition, cost, session.event_sink(), skill.id, skill.cd)
	return session.submit(action)


func _submit_burn(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	decision: AiDecision
) -> bool:
	var skill: CharacterSkill = _skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = _hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	if decision.direction == Vector2i.ZERO:
		return false
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(skill.ap_cost, skill.ends_turn)
	var action: IgniteAction = IgniteAction.new(
		actor, scenario.grid, scenario.units, decision.direction,
		definition, cost, session.rng, session.event_sink(), skill.id, skill.cd)
	return session.submit(action)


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
	return session.submit(attack)


## R-10：把欠下的那一枪打出去（0 AP、不结束回合）。
## 同阵营单位（治疗对象从这里挑）。
func _allies_of(actor: UnitState, scenario: BattleScenario) -> Array:
	var out: Array = []
	for unit: UnitState in scenario.units:
		if unit.side != actor.side:
			continue
		out.append(unit)
	return out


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
	var on_enter: Callable = func(unit_id: int, cell: Vector2i) -> void:
		var from_cell: Vector2i = grid.get_cell_of(unit_id)
		grid.place_unit(unit_id, cell)
		pathfinder.sync_cells([from_cell, cell])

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
	var accepted: bool = session.submit(move)
	if accepted:
		session.event_sink().append(BattleEvent.make(
			BattleEvent.Kind.MOVED, actor.unit_id, -1, float(decision.path.size()), "ai_move"
		))
	return accepted


func _submit_overwatch(
	session: BattleSession,
	scenario: BattleScenario,
	actor: UnitState,
	weapon: WeaponState
) -> bool:
	# AI 只能监视「被配置授予 overwatch」的单位；否则会反复提交一个必然被拒的动作，
	# 表现成敌人站在自己回合里不动（愚人众线列军没有 reactions）。
	var registry: ReactionRegistry = scenario.reaction_registry() if scenario != null else null
	if registry == null or not registry.can_use(actor, weapon, &"overwatch"):
		return false
	var action: BattleAction = OverwatchModule.OverwatchAction.new(
		actor, weapon, scenario.grid, balance, session.rng,
		scenario.lookup(), session.register_reaction, session.event_sink(),
		scenario.reaction_registry()
	)
	return session.submit(action)
