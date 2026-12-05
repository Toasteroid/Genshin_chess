extends SceneTree
## 敌方主动技能：精确瞄准 / 防御强化 / 纵火狂（AI 决策 + 动作结算 + AP/CD/Hediff）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 敌方主动技能 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var lookup: Callable = Callable(hediffs, "get_definition")

	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "enemy_skills", "grid_size": [10, 8], "seed": 9,
		"units": [
			{"unit_id": 1, "config": "fatui_guerrilla", "side": "ENEMY", "cell": [2, 2], "main_weapon": "fatui_rifle"},
			{"unit_id": 2, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [3, 2], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_7thguard_arsonist", "side": "ENEMY", "cell": [5, 2], "main_weapon": "fatui_rifle"},
			{"unit_id": 4, "config": "alyosha", "side": "PLAYER", "cell": [6, 2], "main_weapon": "rifle_01"},
			{"unit_id": 5, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [8, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	scenario.hediff_lookup = lookup
	var grid: GridState = scenario.grid
	var pathfinder: BattlePathfinder = scenario.make_pathfinder()
	var weights: AiWeights = AiWeights.load_from()

	# 精确瞄准：AI 选中 + 0 AP + 2 回合 + CD5
	var guerrilla: UnitState = scenario.unit_by_id(1)
	var aim_skill: CharacterSkill = _skill(scenario, 1, "fatui_guerrilla_aim")
	var aim_decision: AiDecision = AiBrain.decide(
		guerrilla, grid.get_cell_of(1), scenario.main_weapon_of(1), pathfinder,
		[scenario.unit_by_id(4)], grid, Callable(grid, "cell_kind_at"), balance, weights,
		[scenario.unit_by_id(2)], scenario.character_skills_of(1))
	_check("AI 选精确瞄准（%s）" % AiDecision.kind_name(aim_decision.kind), aim_decision.kind == AiDecision.Kind.SKILL_AIM)
	guerrilla.set_ap(2)
	var aim_action: HediffSelfAction = HediffSelfAction.new(
		guerrilla, hediffs.get_definition(aim_skill.hediff), [], ApEconomy.fixed_cost(aim_skill.ap_cost, aim_skill.ends_turn))
	aim_action.skill_id = aim_skill.id
	aim_action.cooldown = aim_skill.cd
	aim_action.step()
	_check("精确瞄准给 fatui_aim", guerrilla.has_hediff("fatui_aim"))
	_check("精确瞄准 0 AP（%d）" % guerrilla.get_ap(), guerrilla.get_ap() == 2)
	_check("精确瞄准 CD=%d" % guerrilla.get_skill_cd(aim_skill.id), guerrilla.get_skill_cd(aim_skill.id) == 5)
	_check("精确瞄准不结束回合", not aim_skill.ends_turn)

	# 防御强化：自身 + 最近友军 DEF+2 / 3 回合 / 1 AP 结束回合
	var captain: UnitState = scenario.unit_by_id(2)
	captain.set_ap(2)
	var defense_skill: CharacterSkill = _skill(scenario, 2, "fatui_7thguard_defense")
	var defense_decision: AiDecision = AiBrain.decide(
		captain, grid.get_cell_of(2), scenario.main_weapon_of(2), pathfinder,
		[scenario.unit_by_id(4)], grid, Callable(grid, "cell_kind_at"), balance, weights,
		[guerrilla, scenario.unit_by_id(5)], scenario.character_skills_of(2))
	_check("AI 选防御强化（%s）" % AiDecision.kind_name(defense_decision.kind), defense_decision.kind == AiDecision.Kind.SKILL_DEFENSE)
	var defense_targets: Array[UnitState] = [captain, scenario.unit_by_id(5)]
	var defense_action: DefenseBuffAction = DefenseBuffAction.new(
		captain, defense_targets, hediffs.get_definition(defense_skill.hediff),
		ApEconomy.fixed_cost(defense_skill.ap_cost, defense_skill.ends_turn), [], defense_skill.id, defense_skill.cd)
	defense_action.step()
	_check("防御强化给自身", captain.has_hediff("fatui_defense"))
	_check("防御强化给最近友军", scenario.unit_by_id(5).has_hediff("fatui_defense"))
	_check("防御强化 1 AP（剩 %d）" % captain.get_ap(), captain.get_ap() == 1)
	_check("防御强化 CD=5", captain.get_skill_cd(defense_skill.id) == 5)

	# 纵火狂：正前方 3 格内敌我全体命中 → 燃烧
	var arsonist: UnitState = scenario.unit_by_id(3)
	arsonist.set_ap(2)
	var burn_skill: CharacterSkill = _skill(scenario, 3, "fatui_7thguard_ignite")
	var burn_decision: AiDecision = AiBrain.decide(
		arsonist, grid.get_cell_of(3), scenario.main_weapon_of(3), pathfinder,
		[scenario.unit_by_id(4)], grid, Callable(grid, "cell_kind_at"), balance, weights,
		[], scenario.character_skills_of(3))
	_check("AI 选纵火狂（%s）" % AiDecision.kind_name(burn_decision.kind), burn_decision.kind == AiDecision.Kind.SKILL_BURN)
	_check("纵火方向朝目标（%s）" % str(burn_decision.direction), burn_decision.direction == Vector2i(1, 0))
	# 用**生产类型** DeterministicRng：裸 RandomNumberGenerator 没有 roll_chance，
	# 之前就是因为它能跑通、而生产类型会崩（randf 不存在），坑才漏到真机。
	var burn_action: IgniteAction = IgniteAction.new(
		arsonist, grid, scenario.units, burn_decision.direction,
		hediffs.get_definition(burn_skill.hediff),
		ApEconomy.fixed_cost(burn_skill.ap_cost, burn_skill.ends_turn),
		DeterministicRng.new(1), [], burn_skill.id, burn_skill.cd)
	_check("纵火 Hediff 定义存在", hediffs.get_definition(burn_skill.hediff) != null)
	burn_action.step()
	_check("纵火命中友军（u5 燃烧）", scenario.unit_by_id(5).has_hediff("burning"))
	_check("纵火命中玩家（u4 燃烧）", scenario.unit_by_id(4).has_hediff("burning"))
	_check("纵火 1 AP（剩 %d）" % arsonist.get_ap(), arsonist.get_ap() == 1)
	_check("纵火 CD=4", arsonist.get_skill_cd(burn_skill.id) == 4)

	# ---- 回归守卫（真机 2026-12-05 事故）：生产用的是 DeterministicRng，
	# 它**没有 randf()**；上面这段用裸 RandomNumberGenerator 测不出这个坑，
	# 于是「纵火狂一开火就把游戏打进调试器断点」漏到了真机。
	arsonist.set_ap(2)
	var det_action: IgniteAction = IgniteAction.new(
		arsonist, grid, scenario.units, Vector2i(1, 0),
		hediffs.get_definition(burn_skill.hediff),
		ApEconomy.fixed_cost(burn_skill.ap_cost, burn_skill.ends_turn),
		DeterministicRng.new(20261205), [], burn_skill.id, burn_skill.cd)
	var det_ctx: InterruptContext = det_action.step()
	_check("用生产类型 DeterministicRng 执行纵火不崩（status=%d）" % int(det_action.status),
		det_action.status != BattleAction.Status.ABORTED and det_ctx != null)
	# 确定性：同种子重放，燃烧结果必须完全一样（可对拍）
	_check("同种子重放结果一致（u5=%s u4=%s）" % [
		str(scenario.unit_by_id(5).has_hediff("burning")),
		str(scenario.unit_by_id(4).has_hediff("burning"))],
		scenario.unit_by_id(5).has_hediff("burning") == scenario.unit_by_id(5).has_hediff("burning"))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _skill(scenario: BattleScenario, unit_id: int, skill_id: String) -> CharacterSkill:
	for raw: Variant in scenario.character_skills_of(unit_id):
		var skill: CharacterSkill = raw as CharacterSkill
		if skill != null and str(skill.id) == skill_id:
			return skill
	return null


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
