extends SceneTree
## vol4 训练假人三套独立配置（用户 2026-12-27 修正口径）：
##   · 102 西蒙专属：HP20 / SHOOT=100% / training_rifle / 反击 3×1，命中走正常防御闪避链（不再 guaranteed_hit），伤害走正常伤害链；
##   · 104 维萨戈专属 20 血假人：SHOOT=1% / 不反击（只作为【颅具链枷】目标）；与 6 血被动假人 103 横向分开摆放；
##   · 105 萨拉专属：HP20 / SHOOT=1% / 连发步枪+制式手枪 / 不反击（剧本第 88 行 force_miss 开火一次）；
##   · 103 保持通用被动假人（HP6 不攻击）。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 训练假人三套配置（真实章节 + 命中属性/反击归属）===")
	_test_configs()
	await _test_real_chapters()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _has_counter_module(session: BattleSession, owner_id: int) -> bool:
	for raw: Variant in session.reaction_modules():
		var mod: ReactionModule = raw as ReactionModule
		if mod != null and mod.module_id() == "counter_fire" and mod.owner_unit() != null and mod.owner_unit().unit_id == owner_id:
			return true
	return false


func _test_configs() -> void:
	var ids: Array[String] = ["vol4_training_dummy", "vol4_training_dummy_attack", "vol4_training_dummy_visage", "vol4_training_dummy_sara"]
	var seen_ids: Array[String] = []
	for cfg_id: String in ids:
		var data: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % cfg_id)
		seen_ids.append(str(data.get("id", "")))
	_check("四个假人单位配置存在且 id 与文件名一致（101/103 通用 + 三套专属）", seen_ids == ids)
	var simon: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_attack.json")
	var visage: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_visage.json")
	var sara: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_sara.json")
	_check("西蒙假人：SHOOT=100% / HP20 / training_rifle / 带 training_counter",
		absf(float((simon.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 1.0) < 0.0001
		and int((simon.get("level1", {}) as Dictionary).get("HP", -1)) == 20
		and str((simon.get("equipment", {}) as Dictionary).get("main", "")) == "training_rifle"
		and simon.get("reactions", []) == ["training_counter"])
	_check("维萨戈 20 血假人独立配置：SHOOT=1% / HP20 / 不反击（reactions 空）",
		absf(float((visage.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and int((visage.get("level1", {}) as Dictionary).get("HP", -1)) == 20
		and (visage.get("reactions", []) as Array).is_empty())
	_check("萨拉假人独立配置：SHOOT=1% / HP20 / 连发步枪 + 制式手枪 / 不反击",
		absf(float((sara.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and int((sara.get("level1", {}) as Dictionary).get("HP", -1)) == 20
		and str((sara.get("equipment", {}) as Dictionary).get("main", "")) == "burst_rifle"
		and str((sara.get("equipment", {}) as Dictionary).get("side", "")) == "standard_pistol"
		and (sara.get("reactions", []) as Array).is_empty())
	var generic: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy.json")
	_check("103/101 通用被动假人保持 HP6 / 无武器 / 无反应",
		int((generic.get("level1", {}) as Dictionary).get("HP", -1)) == 6
		and (generic.get("reactions", []) as Array).is_empty())


func _test_real_chapters() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	# 跳到西蒙章（102）
	for _i: int in 2:
		battle.story_runner.skip_chapter()
		await _frames(8)
	_check("到达西蒙章 vol4_3_semion（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_3_semion")
	var d102: UnitState = battle.scenario.unit_by_id(102)
	_check("西蒙章 102：config=vol4_training_dummy_attack / SHOOT=1.0 / 已登记 counter_fire 反击",
		d102 != null and d102.config_id == "vol4_training_dummy_attack"
		and absf(d102.attributes.get_final(AttributeSet.SHOOT) - 1.0) < 0.0001
		and _has_counter_module(battle.session, 102))
	# 跳到维萨戈章（103 + 104）
	battle.story_runner.skip_chapter()
	await _frames(10)
	_check("到达维萨戈章 vol4_4_visage（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_4_visage")
	var d103: UnitState = battle.scenario.unit_by_id(103)
	var d104: UnitState = battle.scenario.unit_by_id(104)
	var c103: Vector2i = battle.grid.get_cell_of(103)
	var c104: Vector2i = battle.grid.get_cell_of(104)
	_check("维萨戈章真实落位：103 @%s（%s，HP6）/ 104 @%s（%s，HP20）" % [
		str(c103), str(d103.config_id) if d103 != null else "null", str(c104), str(d104.config_id) if d104 != null else "null"],
		d103 != null and d104 != null and c103 == Vector2i(20, 74) and c104 == Vector2i(17, 74)
		and d103.config_id == "vol4_training_dummy" and d104.config_id == "vol4_training_dummy_visage"
		and d103.get_max_hp() == 6 and d104.get_max_hp() == 20)
	_check("维萨戈两个假人横向分开且顺序正确：6血103在右(20,74)离维萨戈(30,74)更近、20血104在左(17,74)，同排相差 %d 格" % absi(c103.x - c104.x),
		c103.y == c104.y and absi(c103.x - c104.x) >= 2 and c103.x > c104.x
		and absi(30 - c103.x) < absi(30 - c104.x))
	_check("维萨戈 104：SHOOT=1% 且没有登记任何 counter_fire 反击（只作为颅具链枷目标）；103 也没有反击",
		d104 != null and absf(d104.attributes.get_final(AttributeSet.SHOOT) - 0.01) < 0.0001
		and not _has_counter_module(battle.session, 104) and not _has_counter_module(battle.session, 103))
	# 跳到萨拉章（105）
	battle.story_runner.skip_chapter()
	await _frames(10)
	_check("到达萨拉章 vol4_5_yevgeniya（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_5_yevgeniya")
	var d105: UnitState = battle.scenario.unit_by_id(105)
	_check("萨拉章 105：config=vol4_training_dummy_sara / SHOOT=1% / 连发步枪+制式手枪 / 不反击",
		d105 != null and d105.config_id == "vol4_training_dummy_sara"
		and absf(d105.attributes.get_final(AttributeSet.SHOOT) - 0.01) < 0.0001
		and battle.scenario.main_weapon_of(105) != null
		and str(battle.scenario.main_weapon_of(105).definition.id) == "burst_rifle"
		and battle.scenario.side_weapon_of(105) != null
		and str(battle.scenario.side_weapon_of(105).definition.id) == "standard_pistol"
		and not _has_counter_module(battle.session, 105))
	battle.queue_free()
	await _frames(3)
