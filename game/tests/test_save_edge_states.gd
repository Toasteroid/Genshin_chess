extends SceneTree
## 三个边界存档场景：
##   A. 倒地倒计时：存档 -> 读档后「还差几回合起身」不变，并且继续回合推进时正常递减；
##   B. 演出/对话进行中存档：读档后章节一致、单位不重复、对话还能继续；
##   C. 敌方回合中途存档：读档后当前行动者一致，战斗还能继续推进（不卡死）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const SnapshotClass = preload("res://scripts/core/battle_snapshot.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")

var _checks: int = 0
var _failures: int = 0
var _dir: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_dir = "user://saves_edge_%d" % OS.get_process_id()
	print("=== 边界存档：倒地 / 对话中 / 敌方回合 ===")
	var service = SaveServiceClass.new()
	root.add_child(service)
	await process_frame
	service.boot(1, _dir)
	var party: Array[Dictionary] = []
	service.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, party)

	await _case_downed(service)
	await _case_dialogue(service)
	await _case_enemy_turn(service)
	await _case_spawned_chapter(service)

	# 清测试目录
	var folder: DirAccess = DirAccess.open(_dir)
	if folder != null:
		folder.list_dir_begin()
		var n: String = folder.get_next()
		while n != "":
			if not folder.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [_dir, n]))
			n = folder.get_next()
		folder.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))
	service.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- A. 倒地倒计时
func _case_downed(service) -> void:
	var scene = await _battle_to_wave()
	var hero: UnitState = _first_player(scene)
	_check("A. 找到我方单位", hero != null)
	if hero == null:
		scene.queue_free()
		return
	# 直接进倒地：4 回合后起身
	hero.apply_direct_hp_loss(hero.get_hp())
	hero.enter_downed(4)
	await _frames(2)
	var before_turns: int = hero.get_downed_turns_left()
	var snapshot: Dictionary = _capture(scene)
	service.autosave_battle(snapshot, true)
	var restored = await _resume(service)
	var restored_hero: UnitState = restored.scenario.unit_by_id(hero.unit_id)
	_check("A. 读档后仍是倒地（%s）" % str(restored_hero.is_downed()), restored_hero.is_downed())
	_check("A. 倒地倒计时一致（%d -> %d）" % [before_turns, restored_hero.get_downed_turns_left()],
		restored_hero.get_downed_turns_left() == before_turns)
	# 继续推进一个大回合：倒计时应减 1
	for step: int in 12:
		restored.session.end_turn()
		for push: int in 8:
			restored.session.advance()
		await _frames(1)
		if restored_hero.get_downed_turns_left() < before_turns:
			break
	_check("A. 读档后继续推回合，倒计时继续递减（%d -> %d）" % [before_turns,
		restored_hero.get_downed_turns_left()],
		restored_hero.get_downed_turns_left() == before_turns - 1
		or restored_hero.get_downed_turns_left() == before_turns - 2)
	restored.queue_free()
	scene.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- B. 对话/演出中存档
func _case_dialogue(service) -> void:
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	# 开场就是对话：让剧本跑几步（step > 0）但还没进战斗
	for advance: int in 3:
		if scene.story_view.is_busy():
			scene.story_view.advance()
		await _frames(2)
	var chapter_before: String = scene.story_runner.current_chapter()
	var step_before: int = scene.story_runner.current_step()
	var units_before: int = scene.scenario.units.size()
	_check("B. 停在对话中（章节 %s / step %d / 单位 %d）" % [chapter_before, step_before, units_before],
		step_before > 0 and units_before >= 2)
	var snapshot: Dictionary = _capture(scene)
	service.autosave_battle(snapshot, true)
	scene.queue_free()
	await _frames(2)
	var restored = await _resume(service)
	await _frames(4)
	var step_after: int = restored.story_runner.current_step()
	_check("B. 读档后章节一致（%s）" % restored.story_runner.current_chapter(),
		restored.story_runner.current_chapter() == chapter_before)
	# 明确行为：对话从「本章开头」重播（step 归零重跑），不会凭空跳到存档那一刻
	_check("B. 读档从本章开头继续（存档 step %d -> 读档 step %d）" % [step_before, step_after],
		step_after <= step_before)
	_check("B. 读档后单位不重复（%d vs %d）" % [restored.scenario.units.size(), units_before],
		restored.scenario.units.size() == units_before)
	# 对话还能继续推进
	var advanced: bool = false
	for push2: int in 20:
		if restored.story_view.is_busy():
			restored.story_view.advance()
			advanced = true
		await _frames(1)
	_check("B. 读档后对话可以继续推进", advanced)
	restored.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- C. 敌方回合中途存档
func _case_enemy_turn(service) -> void:
	var scene = await _battle_to_wave()
	# 推到敌方回合：结束我方回合直到当前行动者是敌人
	var enemy_id: int = -1
	for step: int in 30:
		var current: int = scene.session.turn_manager.current_id()
		var actor: UnitState = scene.scenario.unit_by_id(current)
		if actor != null and actor.side == UnitState.Side.ENEMY:
			enemy_id = current
			break
		scene.session.end_turn()
		for push: int in 6:
			scene.session.advance()
		await _frames(1)
	_check("C. 推到敌方回合（当前 u%d）" % enemy_id, enemy_id >= 0)
	if enemy_id < 0:
		scene.queue_free()
		return
	var round_before: int = scene.session.round_number()
	var snapshot: Dictionary = _capture(scene)
	service.autosave_battle(snapshot, true)
	scene.queue_free()
	await _frames(2)
	var restored = await _resume(service)
	await _frames(4)
	_check("C. 读档后当前行动者仍是敌人（u%d）" % restored.session.turn_manager.current_id(),
		restored.session.turn_manager.current_id() == enemy_id)
	_check("C. 读档后回合数一致（%d）" % restored.session.round_number(),
		restored.session.round_number() == round_before)
	# 战斗能继续推进：连续 advance 不应卡死/报错
	var state_after: int = restored.session.advance()
	_check("C. 读档后 advance 正常返回（state=%d）" % state_after, state_after >= 0)
	restored.queue_free()
	await _frames(2)


# ------------------------------------------------- D. 已经 spawn 过敌人的章节里存档
## 风险点：读档会从「本章开头」重播，如果本章里有 spawn/battle_start 这类有副作用的步骤，
## 重播就可能把敌人再刷一遍。这一组专门盯「读档后单位数不增加」。
func _case_spawned_chapter(service) -> void:
	var scene = await _battle_to_wave()
	await _frames(6)
	var units_before: int = scene.scenario.units.size()
	var enemies_before: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY:
			enemies_before += 1
	_check("D. 第一波已入场（单位 %d / 敌人 %d）" % [units_before, enemies_before],
		enemies_before > 0)
	var chapter_before: String = scene.story_runner.current_chapter()
	var snapshot: Dictionary = _capture(scene)
	service.autosave_battle(snapshot, true)
	scene.queue_free()
	await _frames(2)
	var restored = await _resume(service)
	await _frames(6)
	var enemies_after: int = 0
	for unit2: UnitState in restored.scenario.units:
		if unit2.side == UnitState.Side.ENEMY:
			enemies_after += 1
	_check("D. 读档后章节一致（%s）" % restored.story_runner.current_chapter(),
		restored.story_runner.current_chapter() == chapter_before)
	_check("D. 读档后敌人没有翻倍（%d -> %d）" % [enemies_before, enemies_after],
		enemies_after == enemies_before)
	_check("D. 读档后总单位数一致（%d -> %d）" % [units_before, restored.scenario.units.size()],
		restored.scenario.units.size() == units_before)
	restored.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- 工具
func _battle_to_wave():
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)
	return scene


func _capture(scene) -> Dictionary:
	return SnapshotClass.capture(scene.scenario, scene.grid, scene.wave_director,
		scene.wave_spawner, scene.story_runner.current_chapter(), scene.session)


func _resume(service):
	var snapshot: Dictionary = service.pending_battle()
	BattleRequestClass.set_pending("fairy_village_01",
		"res://data/maps/fairy_village_01.json", [], snapshot)
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	root.add_child(scene)
	await _frames(10)
	return scene


func _first_player(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and not unit.is_dead() and not unit.is_gone():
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
