class_name AiSkillActions
extends RefCounted
## 逻辑层：AI 的「技能类行动」提交（从 AiDriver 抽出，降低 driver 体量/职责）。
##
## 为什么单独成类：AiDriver 的职责是「决策 -> 行动」的翻译，但精确瞄准/防御强化/纵火狂
## 这类技能的**行动构造与参数解析**是另一件事（技能 id -> CharacterSkill -> Hediff -> Action）。
## 抽出来以后 driver 只负责分发，技能细节集中在一处，加新技能不用再往 driver 里塞。
##
## 约定：返回 false = 这次技能没有提交（原因由各自分支决定），调用方不要当成「已执行」。
## 全部为静态方法、无状态；不改棋盘、不读 UI。

const AreaStrikeCastActionClass = preload("res://scripts/core/area_strike_cast_action.gd")
const ShieldBashActionClass = preload("res://scripts/core/shield_bash_action.gd")
const RocketBurstActionClass = preload("res://scripts/core/rocket_burst_action.gd")
const SelfShieldActionClass = preload("res://scripts/core/self_shield_action.gd")

static func skill_by_id(actor: UnitState, scenario: BattleScenario,
		skill_id: StringName) -> CharacterSkill:
	for raw: Variant in scenario.character_skills_of(actor.unit_id):
		var skill: CharacterSkill = raw as CharacterSkill
		if skill != null and skill.id == skill_id:
			return skill
	return null


## 技能 AP 代价：数据里 ap 写成 [2,1] 的可选档位时，按「有 2 花 2、否则花 1」并结束回合；
## 其余沿用固定 AP + end_turn。技能数据是唯一口径，客户端不另写死。
static func skill_cost(actor: UnitState, skill: CharacterSkill) -> ApEconomy.Cost:
	if skill != null and skill.ap_variable:
		return ApEconomy.fixed_cost(mini(actor.get_ap(), 2), skill.ends_turn)
	return ApEconomy.fixed_cost(skill.ap_cost if skill != null else 1, skill != null and skill.ends_turn)


static func hediff_definition(scenario: BattleScenario,
		skill: CharacterSkill) -> HediffDefinition:
	if skill == null or skill.hediff.is_empty() or not scenario.hediff_lookup.is_valid():
		return null
	return scenario.hediff_lookup.call(skill.hediff) as HediffDefinition


## 精确瞄准 / 自我 Hediff（0 AP 或 1 AP，看技能数据）。
static func submit_aim(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	var cost: ApEconomy.Cost = skill_cost(actor, skill)
	var action: HediffSelfAction = HediffSelfAction.new(
		actor, definition, session.event_sink(), cost)
	action.skill_id = skill.id
	action.cooldown = skill.cd
	return session.submit(action)


## 防御强化（自身 + 最近友军）。
static func submit_defense(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	var targets: Array[UnitState] = []
	for id: int in decision.skill_target_ids:
		var unit: UnitState = scenario.unit_by_id(id)
		if unit != null and unit.is_active():
			targets.append(unit)
	if targets.is_empty():
		targets.append(actor)
	var cost: ApEconomy.Cost = skill_cost(actor, skill)
	var action: DefenseBuffAction = DefenseBuffAction.new(
		actor, targets, definition, cost, session.event_sink(), skill.id, skill.cd)
	return session.submit(action)


## 纵火狂（正前方 3 格，含敌我）。
static func submit_burn(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	if decision.direction == Vector2i.ZERO:
		return false
	var cost: ApEconomy.Cost = skill_cost(actor, skill)
	var action: IgniteAction = IgniteAction.new(
		actor, scenario.grid, scenario.units, decision.direction,
		definition, cost, session.rng, session.event_sink(), skill.id, skill.cd)
	return session.submit(action)


## 燃烧羽翼（选中心格 → 延迟 21 格轰炸）。
static func submit_area(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null or scenario.grid == null:
		return false
	var action = AreaStrikeCastActionClass.new(
		actor, decision.dest_cell, scenario.grid, scenario.units, session.event_sink(),
		skill_cost(actor, skill), str(skill.id), skill.damage,
		maxi(1, int(round(skill.radius))), skill.cd)
	action.skill_id = skill.id
	return session.submit(action)


## 钢铁般的至冬人（正交相邻盾击 6 格 + 迷茫）。
static func submit_bash(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = hediff_definition(scenario, skill)
	if skill == null or definition == null or scenario == null:
		return false
	var target: UnitState = scenario.unit_by_id(decision.target_unit_id)
	if target == null:
		return false
	var action = ShieldBashActionClass.new(
		actor, target, scenario.grid, definition, scenario.units, skill_cost(actor, skill),
		session.event_sink(), skill.id, skill.cd)
	return session.submit(action)


## 明媚的春光（喀秋莎 2 连击，每场 1 次）。
static func submit_rocket(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	var target: UnitState = scenario.unit_by_id(decision.target_unit_id)
	if target == null:
		return false
	var action = RocketBurstActionClass.new(
		actor, target, scenario.grid, maxi(1, skill.range_tiles.to_int()), skill.shots,
		float(skill.damage), session.balance, session.rng, session.event_sink(),
		skill_cost(actor, skill), skill.id, skill.cd)
	return session.submit(action)


## 龟裂皮肤（自身护盾 +2）。
static func submit_shield(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	var action = SelfShieldActionClass.new(
		actor, skill.shield, skill_cost(actor, skill), session.event_sink(), skill.id, skill.cd)
	return session.submit(action)
