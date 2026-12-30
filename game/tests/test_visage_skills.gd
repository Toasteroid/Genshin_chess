extends SceneTree
## 维萨戈【枭首】/【颅具链枷】+ 技能图标 + 加冕易伤回合刷新守卫。
## 2026-12-27：补充段数口径（基础 1 段 + 每层持有头颅 +1 段）与 3 技能演出（每段连接特效完整循环 1 遍、逐段顺序播放）。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"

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

	# 段数口径：基础 1 段；每有 1 层「持有头颅」额外 +1 段
	var seg_caster: UnitState = flail_scenario.unit_by_id(1)
	var seg_e2: UnitState = flail_scenario.unit_by_id(2)
	var seg_e3: UnitState = flail_scenario.unit_by_id(3)
	var flail0: FlailAction = FlailAction.new(seg_caster, seg_e2, flail_scenario.units, balance, [], ApEconomy.free_action())
	flail0.step()
	_check("颅具链枷基础段数 = 1（0 层持有头颅，实际 %d）" % flail0.segments, flail0.segments == 1)
	seg_caster.apply_hediff(head_def)
	var flail1: FlailAction = FlailAction.new(seg_caster, seg_e3, flail_scenario.units, balance, [], ApEconomy.free_action())
	flail1.step()
	_check("1 层持有头颅 → 段数 2（实际 %d，且消耗后归零）" % flail1.segments,
		flail1.segments == 2 and seg_caster.hediff_stacks("visage_head") == 0)

	# 技能特效映射（spine 资源未导入时回退为告警，不崩溃、不静默）
	var effects: Dictionary = ConfigLoader.read_json("res://data/skill_effects.json")
	_check("特效映射存在（vodyanitsa_charm）", not (effects.get("vodyanitsa_charm", {}) as Dictionary).is_empty())
	_check("T11 特效映射存在（visage_splitter）", not (effects.get("visage_splitter", {}) as Dictionary).is_empty())
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	get_root().add_child(layer)
	await process_frame
	_check("已映射的 visage_splitter 可播放（T11）", layer.play("visage_splitter", Vector2i(2, 2)))
	_check("没有映射的技能不崩溃（返回 false）", not layer.play("not_mapped_skill", Vector2i(2, 2)))
	# 3 技能特效：14 帧@16fps 完整循环 1 遍（0.875s），连接节点 loop=true
	var flail_effect: Dictionary = effects.get("visage_flail", {}) as Dictionary
	var flail_frames: Dictionary = flail_effect.get("frames", {}) as Dictionary
	_check("visage_flail 特效配置：14 帧@16fps 一个完整循环 0.875s 且 loop=true（fps=%s duration=%s loop=%s）" % [
		str(flail_frames.get("fps", "")), str(flail_frames.get("duration", "")), str(flail_frames.get("loop", ""))],
		is_equal_approx(float(flail_frames.get("fps", 0.0)), 16.0)
		and absf(float(flail_frames.get("duration", 0.0)) - 0.875) < 0.001 and bool(flail_frames.get("loop", false)))
	var flail_link: Node2D = layer.play_link("visage_flail", Vector2(100, 100), Vector2(140, 100))
	await process_frame
	_check("颅具链枷连接节点：14 帧、AnimatedSprite 循环播放（loop=true）",
		flail_link is AnimatedSprite2D
		and (flail_link as AnimatedSprite2D).sprite_frames.get_frame_count("default") == 14
		and (flail_link as AnimatedSprite2D).sprite_frames.get_animation_loop("default"))
	await create_timer(0.95).timeout
	_check("连接特效在一个完整循环（0.875s）后自动回收（已释放=%s）" % str(not is_instance_valid(flail_link)),
		not is_instance_valid(flail_link))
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

	await _test_flail_fx_sequential()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 真实场景（vol4 维萨戈章）：3 段颅具链枷 → 3 次连接特效按段顺序播放，每段完整循环 1 遍。
func _test_flail_fx_sequential() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = true
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	get_root().add_child(battle)
	for _i: int in 12:
		await process_frame
	for _s: int in 3:
		battle.story_runner.skip_chapter()
		for _f: int in 8:
			await process_frame
	_check("真实场景到达维萨戈章 vol4_4_visage（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_4_visage")
	if battle.story_runner.current_chapter() != "vol4_4_visage":
		battle.queue_free()
		await process_frame
		return
	var visage: UnitState = battle.scenario.unit_by_id(3)
	var target: UnitState = battle.scenario.unit_by_id(104)
	var head_def: HediffDefinition = battle.hediff_registry.get_definition("visage_head")
	visage.apply_hediff_stacks(head_def, 2)
	# 只保留本次颅具链枷产生的事件，避免剧情/回合事件干扰特效计数
	battle.session.drain_events()
	var flail: FlailAction = FlailAction.new(visage, target, battle.session.units, battle.balance,
		battle.session.event_sink(), ApEconomy.free_action())
	flail.step()
	_check("真实场景颅具链枷：2 层持有头颅 → 3 段（实际 %d）" % flail.segments, flail.segments == 3)
	var log_base: int = battle.presentation_log.size()
	battle.presenter.play_events()
	await create_timer(0.22).timeout
	var link_logs: Array[String] = []
	for entry: String in battle.presentation_log.slice(log_base):
		if entry == "fx_event:link:visage_flail":
			link_logs.append(entry)
	_check("第 1 段开始播放：0.22s 时仅创建 1 个连接特效（日志 %d 条）" % link_logs.size(), link_logs.size() == 1)
	var live_links: int = 0
	for child: Node in battle.effect_layer.get_children():
		if child.has_meta("fx_effect") and str(child.get_meta("fx_effect")) == "visage_flail":
			live_links += 1
	_check("同一时刻只存在 1 个连接节点（实际 %d，不叠放）" % live_links, live_links == 1)
	await create_timer(0.35).timeout
	var count_mid: int = 0
	for entry2: String in battle.presentation_log.slice(log_base):
		if entry2 == "fx_event:link:visage_flail":
			count_mid += 1
	_check("0.57s 时第 1 段尚未播完（一个完整循环 0.875s）→ 仍只有 1 次（实际 %d）" % count_mid, count_mid == 1)
	await create_timer(0.55).timeout
	var count_after2: int = 0
	for entry3: String in battle.presentation_log.slice(log_base):
		if entry3 == "fx_event:link:visage_flail":
			count_after2 += 1
	_check("约 1.12s 时第 2 段已开始（实际 %d 次）" % count_after2, count_after2 == 2)
	await create_timer(0.95).timeout
	var count_after3: int = 0
	for entry4: String in battle.presentation_log.slice(log_base):
		if entry4 == "fx_event:link:visage_flail":
			count_after3 += 1
	_check("约 2.07s 时 3 段全部播放过（实际 %d 次，每段循环 1 遍）" % count_after3, count_after3 == 3)
	battle.queue_free()
	for _w: int in 3:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
