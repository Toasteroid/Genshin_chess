extends SceneTree
## 第一波 / 第二波章节守卫：
## 剧本 spawn 维萨戈/帕拉萨提；kill_count / wave_cleared 触发；换弹步骤；章节顺序。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第一波 / 第二波章节 ===")
	# 数据层：章节顺序 + 步骤引用
	var raw: Dictionary = ConfigLoader.read_json("res://data/maps/%s.json" % LEVEL)
	var ids: Array = (raw["script"]["chapters"] as Array).map(func(c: Dictionary) -> String: return str(c.get("id", "")))
	_check("章节顺序 tutorial_1/2/3 + wave_1/2/3（%s）" % str(ids),
		ids == ["tutorial_1", "tutorial_2", "tutorial_3", "wave_1", "wave_2", "wave_3"])
	var wave1: Dictionary = (raw["script"]["chapters"] as Array)[3]
	var wave2: Dictionary = (raw["script"]["chapters"] as Array)[4]
	_check("第一波 spawn 维萨戈", _has_spawn(wave1, "visage"))
	_check("第二波 spawn 帕拉萨提", _has_spawn(wave2, "prasatige"))
	_check("第一波等击杀 + 波次清空", _has_wait(wave1, "kill_count") and _has_wait(wave1, "wave_cleared"))
	_check("第二波等波次清空", _has_wait(wave2, "wave_cleared"))
	_check("第一波有换弹要求", _has_wait(wave1, "reloaded"))

	# 真场景：跳过教学 → 号角 → 第一波入场 → 清空 → 第二波友军入场
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	# 跳过教学三章，进入第一波
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(3)
	_check("进入第一波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_1")
	var visage: UnitState = _find(scene, "维萨戈·彼得罗夫三世")
	_check("维萨戈由剧本入场（%s）" % ("无" if visage == null else "u%d" % visage.unit_id), visage != null)
	_check("维萨戈是我方", visage != null and visage.side == UnitState.Side.PLAYER)

	# 杀一个敌人：kill_count 触发（旁白台词出现）
	var enemy: UnitState = _first_enemy(scene)
	_check("场上有敌人", enemy != null)
	if enemy != null:
		enemy.apply_direct_hp_loss(enemy.get_hp() + 999)
	await _frames(6)
	await _drain_dialogue(scene, 12)
	_check("击杀后剧情继续（没有卡在等待）", scene.story_runner.current_chapter() == "wave_1")

	# 清空第一波 → 进入换弹/第二波
	_kill_all_enemies(scene)
	await _frames(10)
	await _drain_dialogue(scene, 20)
	# 换弹步骤：回到我方回合再按 R（弹夹满时也算完成，不卡流程）
	await scene._advance_until_player_turn()
	await _frames(4)
	if scene.session.current_unit() != null and scene.session.current_unit().unit_id == 1:
		scene.intents.try_reload()
		await _frames(8)
	var guard: int = 0
	while guard < 30 and scene.story_runner.current_chapter() == "wave_1":
		scene.story_view.advance()
		await _frames(2)
		guard += 1
	_check("第一波清空后进入第二波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_2")
	var prasatige: UnitState = _find(scene, "帕拉萨提·诺维亚六世")
	_check("帕拉萨提由剧本入场（%s）" % ("无" if prasatige == null else "u%d" % prasatige.unit_id), prasatige != null)

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _has_spawn(chapter: Dictionary, config: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		if str(step.get("op", "")) == "spawn_unit":
			var entry: Dictionary = step.get("entry", {})
			if str(entry.get("config", "")) == config:
				return true
	return false


func _has_wait(chapter: Dictionary, kind: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		var w: Variant = step.get("wait", null)
		if w is Dictionary and str((w as Dictionary).get("type", "")) == kind:
			return true
	return false


func _find(scene, name: String) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if scene.scenario.name_of(unit.unit_id) == name and not unit.is_gone():
			return unit
	return null


func _first_enemy(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			return unit
	return null


func _kill_all_enemies(scene) -> void:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			unit.apply_direct_hp_loss(unit.get_hp() + 999)
	scene.wave_director.notify_wave_cleared(1)


func _drain_dialogue(scene, limit: int) -> void:
	var guard: int = 0
	while guard < limit and scene.story_view.is_busy():
		scene.story_view.advance()
		await _frames(2)
		guard += 1


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
