extends SceneTree
## 关卡级单位限制（第二关 B1）：内容只声明「本关禁用哪些动作 / 只给哪些技能」，
## 执行在公用装配层，不在场景里写 if map_id（AGENTS §12）。
##   ① 装配期：actions 生效、skills.only 白名单生效、skills.extra 追加、未知字段报错；
##   ② 真实入口：点了被禁的动作 -> HUD 文案 + Reject 环形缓冲留痕（不许静默）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 关卡级单位限制（restrictions）===")
	_test_contract()
	_test_scenario()
	await _test_real_entry()
	_quit()


## ① 契约：允许的键只有 actions / skills(only|except|extra)，写错必须报错
func _test_contract() -> void:
	var good: LevelContract = LevelContract.new()
	good.load_from_dict({
		"id": "probe",
		"grid_size": [8, 8],
		"map": "res://data/maps/skirmish_3v3.json",
		"player_units_source": "fixed",
		"units": [],
		"restrictions": {
			"alyosha": {
				"actions": ["main_weapon_fire", "emergent_medical"],
				"skills": {"only": ["alyosha_carry"], "extra": []},
			},
		},
	})
	_check("合法 restrictions 不报错（%s）" % str(good.errors), good.errors.is_empty())
	_check("restrictions 被解析进契约", good.restrictions.has("alyosha"))

	var bad: LevelContract = LevelContract.new()
	bad.load_from_dict({
		"id": "probe2",
		"grid_size": [8, 8],
		"map": "res://data/maps/skirmish_3v3.json",
		"player_units_source": "fixed",
		"units": [],
		"restrictions": {
			"alyosha": {"action": ["main_weapon_fire"], "skills": {"allow": []}},
		},
	})
	var joined: String = " / ".join(bad.errors)
	_check("未知字段 actions 拼错要报错（%s）" % joined,
		joined.contains("未知字段") and joined.contains("未知模式"))


## ② 装配期：技能白名单 / 追加 / 禁用动作
func _test_scenario() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var level: Dictionary = {
		"id": "probe_level",
		"grid_size": [8, 8],
		"seed": 7,
		"units": [
			{
				"unit_id": 1,
				"config": "alyosha",
				"side": "PLAYER",
				"cell": [2, 2],
				"main_weapon": "",
				"side_weapon": "",
			},
		],
		"restrictions": {
			"alyosha": {
				"actions": ["main_weapon_fire", "sub_weapon_fire", "melee_fire", "emergent_medical"],
				"skills": {"only": [], "extra": ["alyosha_aim"]},
			},
		},
	}
	var scenario: BattleScenario = BattleScenario.from_dict(level, balance, registry)
	_check("装配没有报错（%s）" % str(scenario.errors), scenario.errors.is_empty())
	if scenario.has_errors():
		return
	var unit: UnitState = scenario.unit_by_id(1)
	_check("单位装配出来了", unit != null)
	if unit == null:
		return
	_check("只给一个技能时白名单生效（实际 %d 个）" % scenario.character_skills_of(1).size(),
		scenario.character_skills_of(1).size() == 1)
	var ids: Array[String] = []
	for skill: CharacterSkill in scenario.character_skills_of(1):
		ids.append(str(skill.id))
	_check("白名单里的技能就是他拿到的那一个（%s）" % str(ids), ids == ["alyosha_aim"])
	_check("动作禁用表生效", scenario.is_action_forbidden(1, "main_weapon_fire")
		and scenario.is_action_forbidden(1, "emergent_medical"))
	_check("没禁用的动作不被拦", not scenario.is_action_forbidden(1, "end_turn"))
	_check("禁用的动作一条不少（%d）" % scenario.forbidden_actions_of(1).size(),
		scenario.forbidden_actions_of(1).size() == 4)

	# 白名单写了大名单里没有的技能：必须报错（不许静默少给）
	var missing: Dictionary = level.duplicate(true)
	missing["restrictions"] = {"alyosha": {"skills": {"only": ["no_such_skill"]}}}
	var broken: BattleScenario = BattleScenario.from_dict(missing, balance, registry)
	_check("白名单技能不存在要报错（%s）" % str(broken.errors), broken.has_errors())
	_check("缺技能时不静默：errors 里点名", str(broken.errors).contains("no_such_skill"))


## ③ 真实入口：点被禁的动作按钮 -> HUD + Reject 留痕
func _test_real_entry() -> void:
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(8)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)

	# 走真实回合推进：等到「轮到我方」那一刻（on_skill_pressed 认的是 session.current_unit）
	await scene._advance_until_player_turn()
	await _frames(4)
	var actor: UnitState = scene.session.current_unit()
	_check("轮到我方（前置，u%s）" % (str(actor.unit_id) if actor != null else "-"), actor != null)
	if actor == null:
		scene.queue_free()
		return
	actor.set_ap(2)
	# 只给本场战斗加限制（等价于关卡 JSON 里的 restrictions 段；真实数据由 B5 落到关卡文件）
	var config_id: String = str(actor.config_id)
	scene.scenario._restrictions[config_id] = {"actions": ["main_weapon_fire"]}
	scene.scenario._character_skills.erase(actor.unit_id)
	await _frames(2)

	var before: int = Reject.recent().size()
	scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(3)
	var after: Array = Reject.recent()
	_check("点被禁的动作有 Reject 留痕（+%d）" % (after.size() - before), after.size() > before)
	var last: String = str(after[after.size() - 1]) if not after.is_empty() else ""
	_check("留痕里写清了原因（%s）" % last, last.contains("本关不允许"))
	var hud_text: String = scene.hud.hud_label.text if scene.hud != null and scene.hud.hud_label != null else ""
	_check("HUD 也说了（%s）" % hud_text, hud_text.contains("本关不允许"))

	scene.queue_free()
	await _frames(1)


func _first_player(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER:
			continue
		if unit.is_gone() or unit.is_scripted_idle():
			continue
		if scene.grid.get_cell_of(unit.unit_id).x < 0:
			continue
		return unit
	return null


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
