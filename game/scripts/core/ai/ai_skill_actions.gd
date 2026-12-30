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
const StrikeShapePolicyClass = preload("res://scripts/core/strike_shape_policy.gd")
const SummonActionClass = preload("res://scripts/core/summon_action.gd")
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
		definition, cost, session.rng, session.event_sink(), skill.id, skill.cd, session.balance)
	return session.submit(action)


## 燃烧羽翼（选中心格 → 延迟 21 格轰炸）。
static func submit_area(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null or scenario.grid == null:
		return false
	# 落弹中心：多落点技能（火力支援）= skill_target_ids 里那几名单位的所在格；
	# 单落点（燃烧羽翼）= decision.dest_cell。两者走同一个动作。
	var centers: Array = []
	for raw: Variant in decision.skill_target_ids:
		var target: UnitState = scenario.unit_by_id(int(raw))
		if target == null or not target.is_active():
			continue
		var cell: Vector2i = scenario.grid.get_cell_of(target.unit_id)
		if cell.x >= 0:
			centers.append(cell)
	if centers.is_empty() and decision.dest_cell.x >= 0:
		centers.append(decision.dest_cell)
	if centers.is_empty():
		push_warning("[AI] u%d 的 %s 找不到落弹中心" % [actor.unit_id, str(skill.id)])
		return false
	# 形状策略（模块清单 §3.3 / §3.12）：strike_shape 非空 → 由 StrikeShapePolicy 生成 explicit zones
	# （翔风剑行列带 / 偏差打击 45° 两道刀光 / 视差双 9×9）；空 = 旧的「中心 + radius」路径。
	var explicit_zones: Array = []
	if not skill.strike_shape.is_empty():
		var origin: Vector2i = scenario.grid.get_cell_of(actor.unit_id)
		var aim: Vector2i = centers[0] if not centers.is_empty() else origin
		# 视差轰炸要两个中心：第二个 = 除 aim 外最近的活跃敌对单位所在格（暂定口径，见 DECISIONS）
		var second_aim: Vector2i = Vector2i(-1, -1)
		if skill.strike_shape == "parallax":
			var best_d: int = 1 << 30
			for raw_h: Variant in scenario.units:
				var hostile: UnitState = raw_h as UnitState
				if hostile == null or not hostile.is_active() or hostile.side == actor.side:
					continue
				var hc: Vector2i = scenario.grid.get_cell_of(hostile.unit_id)
				if hc.x < 0 or hc == aim:
					continue
				var d: int = maxi(absi(hc.x - origin.x), absi(hc.y - origin.y))
				if d < best_d:
					best_d = d
					second_aim = hc
		explicit_zones = StrikeShapePolicyClass.zones_for(skill, origin, aim, scenario.grid,
			session.round_number(), second_aim)
	var action = AreaStrikeCastActionClass.new(
		actor, centers, scenario.grid, scenario.units, session.event_sink(),
		skill_cost(actor, skill), str(skill.id), skill.damage,
		maxi(1, int(round(skill.radius))), skill.cd, skill.skip_corners, explicit_zones)
	action.skill_id = skill.id
	return session.submit(action)


## 释放战犬（vol5 战犬训练员，模块清单 §3.6）：入场一次，左右各 1 条哈士奇（复用 scenario.spawn_unit）。
static func submit_summon(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null or scenario.grid == null or skill.summon_config.is_empty():
		return false
	var action: SummonAction = SummonActionClass.new(
		actor, scenario, skill.summon_config, skill.summon_offsets, session.event_sink(),
		skill_cost(actor, skill), skill.cd, session)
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


## 心灵的终结（控制 1 名我方单位，持续 1 回合）：与玩家侧伴尔共沦**共用同一份 ControlAction**，
## 差别只在技能 JSON 的 chance_base / duration_turns / heal_to_full（不另建 Action）。
static func submit_control(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	var targets: Array = []
	for id: int in decision.skill_target_ids:
		var unit: UnitState = scenario.unit_by_id(id)
		if unit != null and unit.is_active() and not unit.is_controlled():
			targets.append(unit)
	if targets.is_empty():
		return false
	var action: ControlAction = ControlAction.new(
		actor, targets, session.balance, session.rng,
		_skill_hediff(scenario, skill, "servant_hediff"), _skill_hediff(scenario, skill, "crown_hediff"),
		session.event_sink(), skill_cost(actor, skill), skill.raw, scenario.units)
	# ControlAction 自己不记 CD（玩家侧由 apply_character_skill 记），AI 这条链在这里记。
	if not session.submit(action):
		return false
	actor.set_skill_cd(skill.id, skill.cd)
	return true


## 【教条】/【信息支援】：给 N 名友方挂同一个 Hediff（§3.13 的 targets=allies 扩展点）。
static func submit_ally_buff(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	var definition: HediffDefinition = hediff_definition(scenario, skill)
	if skill == null or definition == null:
		return false
	var targets: Array = []
	for raw: Variant in decision.skill_target_ids:
		var target: UnitState = scenario.unit_by_id(int(raw))
		if target != null and target.is_active():
			targets.append(target)
	if targets.is_empty():
		push_warning("[AI] u%d 的 %s 找不到可指定的友方单位" % [actor.unit_id, str(skill.id)])
		return false
	var action: HediffAlliesAction = HediffAlliesAction.new(
		actor, targets, definition, session.event_sink(), skill_cost(actor, skill))
	action.skill_id = skill.id
	action.cooldown = skill.cd
	return session.submit(action)


## 【权能法度】：近战 3 连击（无视近战武器原连击数）。走同一条 AttackAction 开火链，只多一个 burst_override。
static func submit_melee_burst(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	# 技能目标走 skill_target_ids（与 control 同一条约定）；target_unit_id 只是兜底。
	var target_id: int = decision.target_unit_id
	if not decision.skill_target_ids.is_empty():
		target_id = int(decision.skill_target_ids[0])
	var target: UnitState = scenario.unit_by_id(target_id)
	if target == null or not target.is_active():
		return false
	var weapon: WeaponState = scenario.melee_weapon_of(actor.unit_id)
	if weapon == null:
		push_warning("[AI] u%d 的 %s 需要近战武器，但主副武器都不是近战" % [actor.unit_id, str(skill.id)])
		return false
	var grid: GridState = scenario.grid
	var attack: AttackAction = AttackAction.new(
		actor, target, weapon,
		grid.get_cell_of(actor.unit_id), grid.get_cell_of(target.unit_id),
		target.is_on_overwatch(),
		Callable(grid, "cell_kind_at"),
		session.balance, session.rng, session.event_sink(),
		skill_cost(actor, skill), false
	)
	attack.on_damage = session.broadcast_damage_will
	attack.burst_override = int(skill.raw.get("burst", 3))
	attack.skill_id = skill.id
	if not session.submit(attack):
		return false
	actor.set_skill_cd(skill.id, skill.cd)
	return true


## 【暴风】：场上所有单位向下强制失衡位移（StormAction 自己记 CD）。
static func submit_storm(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	var action: StormAction = StormAction.new(
		actor, scenario.grid, scenario.units, session.rng, skill_cost(actor, skill),
		session.event_sink(), skill.id, skill.cd,
		int(skill.raw.get("min_steps", 9)), int(skill.raw.get("max_steps", 12)),
		StormAction.direction_from_name(str(skill.raw.get("direction", "down"))))
	return session.submit(action)


## 技能 JSON 点名的 Hediff（缺省 / 找不到返回 null）。
static func _skill_hediff(scenario: BattleScenario, skill: CharacterSkill,
		key: String) -> HediffDefinition:
	var hediff_id: String = str(skill.raw.get(key, ""))
	if hediff_id.is_empty() or scenario == null or not scenario.hediff_lookup.is_valid():
		return null
	return scenario.hediff_lookup.call(hediff_id) as HediffDefinition


## 龟裂皮肤（自身护盾 +2）。
static func submit_shield(session: BattleSession, scenario: BattleScenario,
		actor: UnitState, decision: AiDecision) -> bool:
	var skill: CharacterSkill = skill_by_id(actor, scenario, decision.skill_id)
	if skill == null or scenario == null:
		return false
	var action = SelfShieldActionClass.new(
		actor, skill.shield, skill_cost(actor, skill), session.event_sink(), skill.id, skill.cd)
	return session.submit(action)
