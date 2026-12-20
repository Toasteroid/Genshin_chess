extends SceneTree
## 维萨戈【枭首】/【颅具链枷】+ 技能图标 + 加冕易伤回合刷新守卫。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 枭首 / 颅具链枷 / 图标 / 加冕刷新 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())

	# 技能图标 + 数据
	var visage_skills: Array[CharacterSkill] = CharacterSkill.read_all(
		ConfigLoader.read_json("res://data/units/visage.json"))
	_check("维萨戈 3 个技能都有图标",
		visage_skills.size() == 3 and visage_skills.all(func(s: CharacterSkill) -> bool: return not s.icon.is_empty()))
	var entries: Array[SkillCatalog.Entry] = SkillCatalog.character_entries(visage_skills)
	_check("技能栏 3 个角色技能（%d）" % entries.size(), entries.size() == 3)
	_check("技能栏使用技能自带图标", entries[0].icon_path.contains("npc_Visage_Petrov_III/skill1.png"))

	var aura_def: HediffDefinition = hediffs.get_definition("visage_aura")
	var debuff_def: HediffDefinition = hediffs.get_definition("visage_aura_debuff")
	var head_def: HediffDefinition = hediffs.get_definition("visage_head")

	# 枭首：尸体 → 销毁 + 头颅 + 敌人光环
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "visage_test", "grid_size": [12, 10], "seed": 11,
		"units": [
			{"unit_id": 1, "config": "visage", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 3], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 6], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var session: BattleSession = scenario.make_session()
	session.set_victory_enabled(false)
	session.begin()
	var visage: UnitState = scenario.unit_by_id(1)
	var corpse_unit: UnitState = scenario.unit_by_id(2)
	var other_enemy: UnitState = scenario.unit_by_id(3)
	corpse_unit.force_death()
	session.advance()
	var corpse_cell: Vector2i = scenario.grid.get_cell_of(2)
	_check("敌人死亡后留尸（%s）" % str(corpse_cell), session.corpses.has(corpse_cell))
	visage.set_ap(2)
	var hunt: HeadhuntAction = HeadhuntAction.new(
		visage, corpse_cell, session.corpses, session.units, aura_def, debuff_def, head_def, [])
	hunt.step()
	_check("枭首成功（reason=%s）" % hunt.rejected_reason, hunt.rejected_reason.is_empty())
	_check("尸体被销毁", not session.corpses.has(corpse_cell))
	_check("持有头颅 +1（%d）" % visage.hediff_stacks("visage_head"), visage.hediff_stacks("visage_head") == 1)
	_check("自身获得枭首光环", visage.has_hediff("visage_aura"))
	_check("其他敌人获得枭首威慑", other_enemy.has_hediff("visage_aura_debuff"))
	var enemy_dmgplus: float = other_enemy.attributes.get_final(AttributeSet.DMGPLUS)
	_check("敌人伤害 -1（DMGPLUS %.0f → %.0f）" % [0.0, enemy_dmgplus], absf(enemy_dmgplus + 1.0) < 0.001)
	_check("枭首结束回合（AP %d）" % visage.get_ap(), visage.get_ap() == 0)

	# 再枭首一次（同一光环不叠层）
	visage.apply_hediff(head_def)
	visage.apply_hediff(aura_def)
	_check("枭首光环不叠层（%d）" % visage.hediff_stacks("visage_aura"), visage.hediff_stacks("visage_aura") == 1)
	_check("头颅可叠层（%d）" % visage.hediff_stacks("visage_head"), visage.hediff_stacks("visage_head") == 2)

	# 颅具链枷：段数 = 1 + 头颅层数，消耗全部，移除光环
	var victim: UnitState = other_enemy
	var victim_hp_before: int = victim.get_hp()
	visage.set_ap(2)
	var flail: FlailAction = FlailAction.new(visage, victim, session.units, balance, [])
	flail.step()
	_check("段数 = 1 + 2 = 3（实际 %d）" % flail.segments, flail.segments == 3)
	_check("每段 6 点（实际 %.1f）" % flail.damage_per_segment, absf(flail.damage_per_segment - 6.0) < 0.001)
	_check("消耗全部头颅（%d）" % visage.hediff_stacks("visage_head"), visage.hediff_stacks("visage_head") == 0)
	_check("失去枭首光环（自身）", not visage.has_hediff("visage_aura"))
	_check("失去枭首光环（敌人）", not victim.has_hediff("visage_aura_debuff"))
	_check("造成伤害（%d → %d）" % [victim_hp_before, victim.get_hp()],
		victim.get_hp() < victim_hp_before or victim.is_gone())

	# 链枷：周围 8 格 = 相邻 8 格（正交+斜角），隔一格不可选
	var flail_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "flail_range", "grid_size": [12, 10], "seed": 13,
		"units": [
			{"unit_id": 1, "config": "visage", "side": "PLAYER", "cell": [4, 4], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 5], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 4], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var flail_selection: SelectionState = SelectionState.new()
	flail_selection.begin_skill_target(1, &"visage_flail", 1, 1, false)
	var adjacent: ClickRouter.Result = ClickRouter.decide(
		Vector2i(5, 5), flail_scenario.grid, flail_scenario, flail_selection, MoveRange.new(), Callable())
	_check("链枷：斜角相邻可选（%s）" % adjacent.pick, adjacent.pick == ClickRouter.Pick.SKILL_TARGET)
	var two_away: ClickRouter.Result = ClickRouter.decide(
		Vector2i(6, 4), flail_scenario.grid, flail_scenario, flail_selection, MoveRange.new(), Callable())
	_check("链枷：隔一格不可选（%s）" % two_away.pick, two_away.pick == ClickRouter.Pick.CLEAR)

	# 技能特效映射（spine 资源未导入时回退为告警，不崩溃、不静默）
	var effects: Dictionary = ConfigLoader.read_json("res://data/skill_effects.json")
	_check("特效映射存在（vodyanitsa_charm）", not (effects.get("vodyanitsa_charm", {}) as Dictionary).is_empty())
	_check("T11 特效映射存在（visage_splitter）", not (effects.get("visage_splitter", {}) as Dictionary).is_empty())
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	get_root().add_child(layer)
	await process_frame
	_check("已映射的 visage_splitter 可播放（T11）", layer.play("visage_splitter", Vector2i(2, 2)))
	_check("没有映射的技能不崩溃（返回 false）", not layer.play("not_mapped_skill", Vector2i(2, 2)))
	layer.queue_free()
	await process_frame

	# 加冕易伤：控制体死亡后，回合刷新剔除并移除 Hediff
	var scenario2: BattleScenario = BattleScenario.from_dict({
		"id": "crown_refresh", "grid_size": [10, 8], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2], "main_weapon": "burst_rifle"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 4], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var session2: BattleSession = scenario2.make_session()
	session2.set_victory_enabled(false)
	session2.begin()
	var caster: UnitState = scenario2.unit_by_id(1)
	var servant: UnitState = scenario2.unit_by_id(2)
	servant.set_controlled_by(caster.unit_id)
	caster.add_controlled_id(servant.unit_id)
	var crown_def: HediffDefinition = hediffs.get_definition("control_crown")
	caster.set_crown_definition(crown_def)
	caster.apply_hediff_stacks(crown_def, 1)
	_check("加冕易伤已挂（%d 层）" % caster.hediff_stacks("control_crown"), caster.hediff_stacks("control_crown") == 1)
	servant.force_death()
	session2.advance()
	_check("控制体死亡后名单剔除", caster.controlled_ids().is_empty())
	_check("加冕易伤被移除", not caster.has_hediff("control_crown"))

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
