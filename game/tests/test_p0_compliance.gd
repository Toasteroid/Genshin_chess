extends SceneTree
## P0 合规：数据化 profile、LoS 上下文必填、分裂人命中公式在 systems/combat。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== P0 合规守卫 ===")
	var profile: Dictionary = ConfigLoader.read_json("res://data/combat/target_profiles/training_dummy.json")
	_check("训练靶 profile 来自数据", not profile.is_empty()
		and bool(profile.get("guaranteed_hit", false)) and float(profile.get("damage", 0.0)) == 1.0)
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "p0", "grid_size": [12, 8], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2],
				"main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "visage", "side": "PLAYER", "cell": [4, 2],
				"main_weapon": "sword_01"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2],
				"main_weapon": "fatui_rifle"},
		],
		"targets": [{"cell": [6, 2], "hp": 9}],
	}, CombatBalance.load_from(), _registry())
	var actor: UnitState = scenario.unit_by_id(1)
	var target = CombatTarget.for_training_target(scenario.targets, Vector2i(6, 2))
	_check("CombatTarget 读取数据 profile", target.profile.get("damage") == profile.get("damage")
		and target.profile.get("shots") == profile.get("shots"))

	var no_context: TargetShotAction = TargetShotAction.new(
		actor, Vector2i(6, 2), scenario.targets, [], ApEconomy.free_action(),
		"main", scenario.main_weapon_of(1))
	_check("缺少 LoS 上下文时 validate 拒绝（%s）" % no_context.validate(),
		no_context.validate() == "no_los_context")
	no_context.step()
	_check("缺少上下文时真实 step 也拒绝", not no_context.fired
		and no_context.rejected_reason == "no_los_context")

	var balance: CombatBalance = CombatBalance.load_from()
	var attacker: UnitState = scenario.unit_by_id(2)
	var defender: UnitState = scenario.unit_by_id(3)
	var expected_rng: DeterministicRng = DeterministicRng.new(77)
	var splitter_data: CharacterSkill = CharacterSkill.from_dict({
		"id": "probe_splitter", "name": "probe", "effect": "splitter",
		"segments": 2, "per_segment": 4,
	})
	_check("技能 per_segment 从 JSON 读取", splitter_data.segments == 2 and splitter_data.per_segment == 4)
	var chance: float = SplitterFormula.second_hit_chance(
		attacker.attributes.get_final(AttributeSet.STRIKE),
		defender.attributes.get_final(AttributeSet.DEF), balance)
	var expected_hit: bool = expected_rng.roll_chance(chance)
	var action: SplitterAction = SplitterAction.new(
		attacker, defender, balance, [], null, true, DeterministicRng.new(77), 2, 6)
	action.step()
	_check("动作层命中率 = systems/combat 公式", is_equal_approx(action.second_hit_chance, chance))
	_check("动作层自己掷出第二段命中", action.second_hit == expected_hit)

	# 技能参数必须驱动动作，而不是动作内部写死。
	var high_ground_data: CharacterSkill = CharacterSkill.from_dict({
		"id": "probe_hg", "name": "probe", "effect": "high_ground", "shots": 2,
	})
	actor.set_ap(2)
	var hg: HighGroundAction = HighGroundAction.new(actor, [], high_ground_data.shots)
	hg.step()
	_check("居高临下 shots 从 JSON 读取", actor.flying_shots_left() == 2)
	actor.land()

	var wing_unit: UnitState = scenario.unit_by_id(1)
	PassiveSkills.apply(wing_unit, {"skills": [{"effect": "wings", "shield": 7.0, "armor": 2.0}]})
	_check("双翼护盾/护甲从 JSON 读取",
		is_equal_approx(wing_unit.get_shield(), 7.0)
		and is_equal_approx(wing_unit.attributes.get_final(AttributeSet.ARMOR), 2.0))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _registry() -> WeaponRegistry:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return registry


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
