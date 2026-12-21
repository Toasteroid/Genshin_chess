extends SceneTree
## 角色技能第一批守卫：维萨戈【分裂人】+ 阿廖莎【精确瞄准·I】+ 技能冷却。
## 数值口径来自 doc/人物技能/精英NPC/*.md。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 角色技能：分裂人 / 精确瞄准 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())

	# ① 技能数据解析
	var visage_cfg: Dictionary = ConfigLoader.read_json("res://data/units/visage.json")
	var alyosha_cfg: Dictionary = ConfigLoader.read_json("res://data/units/alyosha.json")
	var errors: Array[String] = []
	var visage_skills: Array[CharacterSkill] = CharacterSkill.read_all(visage_cfg, errors)
	var alyosha_skills: Array[CharacterSkill] = CharacterSkill.read_all(alyosha_cfg, errors)
	_check("技能解析无错误（%s）" % str(errors), errors.is_empty())
	_check("维萨戈 3 个技能", visage_skills.size() == 3)
	var splitter: CharacterSkill = visage_skills[0]
	_check("分裂人已实现（effect=%s）" % splitter.effect, splitter.implemented and splitter.effect == "splitter")
	_check("分裂人 2 段 × 6", splitter.segments == 2 and splitter.per_segment == 6 and splitter.ends_turn)
	var aim: CharacterSkill = alyosha_skills.filter(func(s: CharacterSkill) -> bool: return s.id == &"alyosha_aim")[0]
	_check("精确瞄准已实现（hediff=%s）" % aim.hediff, aim.implemented and aim.hediff == "alyosha_aim")
	_check("维萨戈 3 个技能都已实现",
		visage_skills.all(func(s: CharacterSkill) -> bool: return s.implemented))

	# ② 分裂人伤害：第一段无视 DEF、吃护甲；第二段吃 STRIKE_DIM + 护甲
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "skill_test", "grid_size": [12, 10], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "visage", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 3], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	_check("战场装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var attacker: UnitState = scenario.unit_by_id(1)
	var defender: UnitState = scenario.unit_by_id(2)
	# 给防守方固定 DEF/ARMOR/STRIKE_DIM，验证公式口径（不依赖具体怪物数值）
	defender.attributes.set_modifier("test:def", {"DEF": 50.0}, {}, {})
	defender.attributes.set_modifier("test:armor", {"ARMOR": 4.0}, {}, {})
	defender.attributes.set_modifier("test:dim", {"STRIKE_DIM": 0.5}, {}, {})
	attacker.set_ap(2)
	var hp_before: int = defender.get_hp()
	var events: Array = []
	var action: SplitterAction = SplitterAction.new(attacker, defender, balance, events, null, true, null, 2, 6)
	action.step()
	_check("分裂人第一段 = 6 - 护甲 4 = 2（实际 %.1f）" % action.first_damage, absf(action.first_damage - 2.0) < 0.001)
	_check("分裂人第二段 = 6×(1-0.5) - 4 = 0（实际 %.1f）" % action.second_damage, absf(action.second_damage) < 0.001)
	_check("DEF 不参与伤害（第一段仍是 2）", absf(action.first_damage - 2.0) < 0.001)
	_check("AP 消耗完（结束回合，剩 %d）" % attacker.get_ap(), attacker.get_ap() == 0)
	var damage_event_count: int = 0
	var block_event_count: int = 0
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT:
			damage_event_count += 1
		elif e.kind == BattleEvent.Kind.ARMOR_BLOCKED:
			block_event_count += 1
	_check("事件两段 DAMAGE_DEALT（%d 条）+ 第二段被护甲完全吸收 BLOCK（%d 条）" % [
		damage_event_count, block_event_count],
		damage_event_count == 2 and block_event_count == 1)
	_check("防守方实际掉血 = 第一段（%d → %d）" % [hp_before, defender.get_hp()],
		defender.get_hp() == hp_before - int(action.first_hp_damage))

	# 第二段被闪避：只结算第一段
	var hp2: int = defender.get_hp()
	var evade_action: SplitterAction = SplitterAction.new(attacker, defender, balance, [], null, false, null, 2, 6)
	attacker.set_ap(2)
	evade_action.step()
	_check("第二段被闪避时 second_damage=0（%.1f）" % evade_action.second_damage, evade_action.second_damage == 0.0)
	_check("只掉第一段的血", defender.get_hp() == hp2 - int(evade_action.first_hp_damage))

	# 护盾先承伤（用新的一组单位，前面的目标已经被打死了）
	var shield_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "skill_shield", "grid_size": [12, 10], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "visage", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 3], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var shield_attacker: UnitState = shield_scenario.unit_by_id(1)
	var shielded: UnitState = shield_scenario.unit_by_id(2)
	shielded.add_shield_skill_cap(15.0)
	shielded.apply_skill_shield(15.0)
	var shield_before: float = shielded.get_shield()
	shield_attacker.set_ap(2)
	var shield_action: SplitterAction = SplitterAction.new(shield_attacker, shielded, balance, [], null, false, null, 2, 6)
	shield_action.step()
	_check("护盾承伤（%.0f → %.0f）" % [shield_before, shielded.get_shield()],
		shielded.get_shield() < shield_before and shield_action.first_hp_damage == 0)

	# ③ 精确瞄准：SHOOT +0.30、3 回合、AP 0
	var alyosha: UnitState = scenario.unit_by_id(1)
	var aim_def: HediffDefinition = hediffs.get_definition("alyosha_aim")
	_check("Hediff 定义存在", aim_def != null and aim_def.duration_turns == 3)
	var shoot_before: float = alyosha.attributes.get_final(AttributeSet.SHOOT)
	alyosha.set_ap(2)
	var buff: HediffSelfAction = HediffSelfAction.new(alyosha, aim_def, [])
	buff.step()
	var shoot_after: float = alyosha.attributes.get_final(AttributeSet.SHOOT)
	_check("SHOOT +0.30（%.2f → %.2f）" % [shoot_before, shoot_after], absf(shoot_after - shoot_before - 0.3) < 0.001)
	_check("AP 不变（0 消耗，剩 %d）" % alyosha.get_ap(), alyosha.get_ap() == 2)
	_check("Hediff 生效", alyosha.has_hediff("alyosha_aim"))
	# 3 个回合后过期
	for i: int in 2:
		for idx: int in range(alyosha.get_hediffs().size() - 1, -1, -1):
			alyosha.settle_hediff_at(idx)
	_check("两回合后还在", alyosha.has_hediff("alyosha_aim"))
	for idx2: int in range(alyosha.get_hediffs().size() - 1, -1, -1):
		alyosha.settle_hediff_at(idx2)
	_check("三回合后过期", not alyosha.has_hediff("alyosha_aim"))

	# ④ 技能栏条目 + 可用性 + 点击路由
	var entries: Array[SkillCatalog.Entry] = SkillCatalog.character_entries(visage_skills)
	_check("分裂人进技能栏（%d 条）" % entries.size(),
		entries.size() == 3 and entries[0].id == &"visage_splitter" and entries[0].ap_cost == 1)
	var aim_entries: Array[SkillCatalog.Entry] = SkillCatalog.character_entries(alyosha_skills)
	_check("阿廖莎 3 个主动技能都进技能栏", aim_entries.size() == 3
		and aim_entries[0].id == &"alyosha_aim"
		and aim_entries[1].id == &"alyosha_terrain"
		and aim_entries[2].id == &"alyosha_high_ground")
	var cast_unit: UnitState = scenario.unit_by_id(1)
	cast_unit.set_ap(2)
	cast_unit.set_skill_cd(&"visage_splitter", 0)
	var ready: Dictionary = SkillCatalog.availability_of(entries[0], cast_unit,
		scenario.main_weapon_of(1), scenario.side_weapon_of(1), scenario.units)
	_check("分裂人可用（%s）" % str(ready), bool(ready["visible"]) and bool(ready["enabled"]))
	cast_unit.set_skill_cd(&"visage_splitter", 3)
	var cooling: Dictionary = SkillCatalog.availability_of(entries[0], cast_unit,
		scenario.main_weapon_of(1), scenario.side_weapon_of(1), scenario.units)
	_check("冷却中置灰（%s）" % str(cooling), bool(cooling["visible"]) and not bool(cooling["enabled"]))
	cast_unit.set_skill_cd(&"visage_splitter", 0)
	cast_unit.set_ap(0)
	var no_ap: Dictionary = SkillCatalog.availability_of(entries[0], cast_unit,
		scenario.main_weapon_of(1), scenario.side_weapon_of(1), scenario.units)
	_check("AP 不足置灰（%s）" % str(no_ap), bool(no_ap["visible"]) and not bool(no_ap["enabled"]))
	cast_unit.set_ap(2)

	# 点击路由：SKILL_TARGET 只认射程内的敌人
	var selection: SelectionState = SelectionState.new()
	selection.begin_skill_target(1, &"visage_splitter", 1)
	var router_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "router", "grid_size": [12, 10], "seed": 9,
		"units": [
			{"unit_id": 1, "config": "visage", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 3], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [10, 9], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var near_pick: ClickRouter.Result = ClickRouter.decide(
		Vector2i(3, 3), router_scenario.grid, router_scenario, selection, MoveRange.new(), Callable())
	_check("近处敌人可选（%s）" % near_pick.pick, near_pick.pick == ClickRouter.Pick.SKILL_TARGET)
	var far_pick: ClickRouter.Result = ClickRouter.decide(
		Vector2i(10, 9), router_scenario.grid, router_scenario, selection, MoveRange.new(), Callable())
	_check("超出射程的敌人不可选（%s）" % far_pick.pick, far_pick.pick == ClickRouter.Pick.CLEAR)

	# ④b 「effect → 处理函数」必须收在注册表里（AGENTS §13.6：UI 不写 if effect == …）
	var intents_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_intents.gd")
	_check("battle_intents 里没有逐技能的 effect 分支", not intents_src.contains("chosen.effect =="))
	_check("技能 effect 注册表存在（skill_effect_handlers）", intents_src.contains("skill_effect_handlers"))
	for effect_id: String in ["headhunt", "splitter", "flail", "control"]:
		_check("注册表登记了 %s" % effect_id, intents_src.contains('"' + effect_id + '":'))

	# ⑤ 技能冷却：大回合 -1
	var cd_unit: UnitState = scenario.unit_by_id(1)
	cd_unit.set_skill_cd(&"visage_splitter", 3)
	_check("CD 初始 3", cd_unit.get_skill_cd(&"visage_splitter") == 3)
	for i: int in 3:
		cd_unit.tick_skill_cds()
	_check("三回合后 CD 归零", cd_unit.get_skill_cd(&"visage_splitter") == 0)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
