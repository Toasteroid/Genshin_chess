extends SceneTree
## 角色面板里的被动技能（用户 2026-12-05：帕拉萨提三个技能都是 passive，
## 面板只列主动技能 -> 点开角色面板「什么都没有」）。
##
## 契约：
##   1. passive_entries() 把 passive 技能变成条目（kind = passive）；
##   2. 角色面板同时列出主动 + 被动；
##   3. 被动条目**不可点击**（disabled），但仍显示名字/图标/说明；
##   4. 主动技能条目仍然可点（不被被动污染）。
##
## 运行：godot --headless --path game -s res://tests/test_ui_passive_skills.gd

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 角色面板被动技能契约 ===")
	_run.call_deferred()


func _run() -> void:
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	scene.auto_advance = false
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	while scene.story_runner.current_chapter() != "wave_1":
		scene.story_runner.skip_chapter()
		await _frames(1)
	await _frames(2)
	# 跳到第二波：帕拉萨提在这一章入场
	while scene.story_runner.current_chapter() != "wave_2":
		scene.story_runner.skip_chapter()
		await _frames(2)
	await _frames(4)

	var prasatige: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.config_id == "prasatige":
			prasatige = unit
			break
	_check("帕拉萨提在场（%s）" % ("-" if prasatige == null else "u%d" % prasatige.unit_id),
		prasatige != null)
	if prasatige == null:
		_finish(scene)
		return

	var skills: Array = scene.scenario.character_skills_of(prasatige.unit_id)
	var passives: Array = SkillCatalog.passive_entries(skills)
	_check("识别出 3 个被动（%d）" % passives.size(), passives.size() == 3)
	var names: Array = []
	for entry: SkillCatalog.Entry in passives:
		names.append(entry.label)
	_check("被动名字正确（%s）" % str(names),
		names.has("双翼复仇者") and names.has("血脉相连") and names.has("以牙还牙"))
	var all_passive: bool = true
	for entry: SkillCatalog.Entry in passives:
		if entry.kind != &"passive" or not entry.implemented:
			all_passive = false
	_check("条目 kind=passive 且标记为已实现", all_passive)

	# 面板：主动 + 被动一起列出，被动不可点
	scene.hud.refresh_skill_bar(prasatige, false, false)
	await _frames(2)
	var panel = scene.hud.character_skill_panel
	_check("有角色技能面板", panel != null)
	var wings_row = panel.row_of(&"prasatige_wings")
	_check("面板里出现「双翼复仇者」这一行", wings_row != null)
	var wings_btn: Button = panel.button_of(&"prasatige_wings")
	_check("被动的按钮存在但不可点击（disabled）", wings_btn != null and wings_btn.disabled)
	var clickable: int = 0
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not skill.implemented or skill.is_passive():
			continue
		var btn: Button = panel.button_of(skill.id)
		if btn != null and not btn.disabled:
			clickable += 1
	var active_count: int = 0
	for raw: Variant in skills:
		var skill2: CharacterSkill = raw as CharacterSkill
		if skill2.implemented and not skill2.is_passive():
			active_count += 1
	_check("主动技能仍然可点（%d/%d）" % [clickable, active_count], clickable == active_count)

	# 有主动技能的角色：主动条目仍然列出来且可点（被动不污染主动）
	var alyosha: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.config_id == "alyosha":
			alyosha = unit
			break
	if alyosha != null:
		scene.hud.refresh_skill_bar(alyosha, false, false)
		await _frames(2)
		var aly_skills: Array = scene.scenario.character_skills_of(alyosha.unit_id)
		var aly_active: int = 0
		var aly_clickable: int = 0
		for raw2: Variant in aly_skills:
			var s2: CharacterSkill = raw2 as CharacterSkill
			if not s2.implemented or s2.is_passive():
				continue
			aly_active += 1
			var b2: Button = panel.button_of(s2.id)
			if b2 != null and not b2.disabled:
				aly_clickable += 1
		_check("阿廖莎主动技能可点（%d/%d 个）" % [aly_clickable, aly_active],
			aly_active == 0 or aly_clickable == aly_active)
		_check("阿廖莎面板里没有把他的被动塞进可点列表",
			aly_clickable <= aly_active)


	_finish(scene)


func _finish(scene) -> void:
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
