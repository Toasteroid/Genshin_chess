extends SceneTree
## T14：训练对象/操作白名单在重试、快照（JSON 往返）后不破坏；且每个训练只生成自己的靶子/假人。
## 运行：godot --headless --path game -s res://tests/test_vol3_training_persistence.gd
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const BattleSceneClass = preload("res://scripts/ui/battle/battle_scene.gd")
const TRAINEE_TARGET: Vector2i = Vector2i(29, 74)
const AIM_TARGET: Vector2i = Vector2i(27, 78)
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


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


func _new_scene() -> Node:
	var scene = BattleScenePack.instantiate()
	scene.level_id = "fairy_village_trainground"
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.result_navigation_enabled = false
	scene.level_exit_enabled = false
	root.add_child(scene)
	await _frames(12)
	return scene


func _skip_to(scene: Node, chapter_id: String) -> bool:
	var guard: int = 0
	while scene.story_runner.current_chapter() != chapter_id and guard < 10:
		guard += 1
		scene.story_runner.skip_chapter()
		await _frames(5)
	for i: int in 40:
		await process_frame
		if str(scene.retry_flow.snapshot.get("chapter", "")) == chapter_id:
			break
	return scene.story_runner.current_chapter() == chapter_id


func _run() -> void:
	print("=== T14 vol3 训练对象/操作白名单 快照往返 ===")
	# ---- ① 安妮西娅训练：只生成她自己的 10 个靶子，无假人；白名单 [3] ----
	var scene = await _new_scene()
	_check("初始（演习前）没有训练对象（靶 %d / 单位 %d）" % [
		scene.scenario.targets.remaining(), scene.scenario.units.size()],
		scene.scenario.targets.remaining() == 0 and scene.scenario.units.size() == 5)
	_check("跳到安妮西娅训练章", await _skip_to(scene, "vol3_2_anisya"))
	_check("安妮西娅训练只生成 10 个靶子、0 个假人（靶 %d / 单位 %d）" % [
		scene.scenario.targets.remaining(), scene.scenario.units.size()],
		scene.scenario.targets.remaining() == 10 and scene.scenario.units.size() == 5)
	_check("安妮西娅训练操作白名单 = [3]（%s）" % str(scene.session.controlled_units),
		scene.session.controlled_units == [3] and scene.session.is_player_controlled(3)
		and not scene.session.is_player_controlled(1) and not scene.session.is_player_controlled(2))
	var snap: Dictionary = scene.retry_flow.snapshot.duplicate(true)
	_check("训练章快照含 10 个靶子（%d）" % (((snap.get("targets", {}) as Dictionary).get("cells", []) as Array)).size(),
		str(snap.get("chapter", "")) == "vol3_2_anisya"
		and (((snap.get("targets", {}) as Dictionary).get("cells", []) as Array)).size() == 10)
	scene.scenario.targets.damage(TRAINEE_TARGET, 1)
	_check("训练状态已改变（靶标 10→%d，T1 消失）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 9 and not scene.scenario.targets.has(TRAINEE_TARGET))
	var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(snap)) as Dictionary
	scene.queue_free()
	await _frames(2)
	BattleSceneClass.retry_snapshot = roundtrip
	BattleSceneClass.retry_chapter = str(snap.get("chapter", ""))
	BattleSceneClass.retry_level = "fairy_village_trainground"
	var restored = await _new_scene()
	_check("重载回到安妮西娅训练章（%s）" % restored.story_runner.current_chapter(),
		restored.story_runner.current_chapter() == "vol3_2_anisya")
	_check("训练靶标恢复 10 个且 T1 仍在、无假人（靶 %d，T1=%s，单位 %d）" % [
		restored.scenario.targets.remaining(), str(restored.scenario.targets.has(TRAINEE_TARGET)), restored.scenario.units.size()],
		restored.scenario.targets.remaining() == 10 and restored.scenario.targets.has(TRAINEE_TARGET)
		and restored.scenario.units.size() == 5 and _count_idle(restored) == 0)
	_check("重载后操作白名单恢复 [3]（%s）" % str(restored.session.controlled_units),
		restored.session.controlled_units == [3])
	var ev: int = restored.story_host.adapter.event_count({"kind": "TARGET_DESTROYED", "unit": 3, "tag": "melee"})
	_check("重载后训练章事件账本从零开始（TARGET_DESTROYED=%d）" % ev, ev == 0)
	# ---- ② 阿廖莎训练：只生成 1 靶 + 4 假人；白名单 [2]；快照恢复假人状态 ----
	_check("从安妮西娅跳到阿廖莎训练章", await _skip_to(restored, "vol3_3_alyosha"))
	_check("阿廖莎训练只生成 1 个靶子 + 4 个假人（靶 %d / 单位 %d / idle %d）" % [
		restored.scenario.targets.remaining(), restored.scenario.units.size(), _count_idle(restored)],
		restored.scenario.targets.remaining() == 1 and restored.scenario.targets.has(AIM_TARGET)
		and restored.scenario.units.size() == 9 and _count_idle(restored) == 4)
	_check("阿廖莎训练操作白名单 = [2]（%s）" % str(restored.session.controlled_units),
		restored.session.controlled_units == [2] and restored.session.is_player_controlled(2)
		and not restored.session.is_player_controlled(3))
	var snap2: Dictionary = restored.retry_flow.snapshot.duplicate(true)
	var dummy101: UnitState = restored.scenario.unit_by_id(101)
	var hp101_before: int = dummy101.get_hp() if dummy101 != null else -1
	if dummy101 != null:
		dummy101.apply_damage(1.0)
	_check("阿廖莎训练状态已改变（假人 u101 HP %d→%d，已死=%s）" % [
		hp101_before, dummy101.get_hp() if dummy101 != null else -1, str(dummy101.is_dead() if dummy101 != null else false)],
		dummy101 != null and dummy101.get_hp() < hp101_before)
	var roundtrip2: Dictionary = JSON.parse_string(JSON.stringify(snap2)) as Dictionary
	restored.queue_free()
	await _frames(2)
	BattleSceneClass.retry_snapshot = roundtrip2
	BattleSceneClass.retry_chapter = str(snap2.get("chapter", ""))
	BattleSceneClass.retry_level = "fairy_village_trainground"
	var restored2 = await _new_scene()
	_check("重载回到阿廖莎训练章（%s）" % restored2.story_runner.current_chapter(),
		restored2.story_runner.current_chapter() == "vol3_3_alyosha")
	_check("阿廖莎训练快照恢复：1 靶 + 4 假人 + 白名单 [2]（靶 %d / idle %d / ctrl %s）" % [
		restored2.scenario.targets.remaining(), _count_idle(restored2), str(restored2.session.controlled_units)],
		restored2.scenario.targets.remaining() == 1 and restored2.scenario.targets.has(AIM_TARGET)
		and _count_idle(restored2) == 4 and restored2.session.controlled_units == [2])
	var r101: UnitState = restored2.scenario.unit_by_id(101)
	_check("假人 u101 恢复到快照状态并保持 scripted_idle（HP %d / 死=%s / idle=%s）" % [
		r101.get_hp() if r101 != null else -1, str(r101.is_dead() if r101 != null else true),
		str(r101.is_scripted_idle() if r101 != null else false)],
		r101 != null and r101.get_hp() == hp101_before and not r101.is_dead() and r101.is_scripted_idle())
	restored2.queue_free()
	BattleSceneClass.retry_snapshot = {}
	BattleSceneClass.retry_chapter = ""
	BattleSceneClass.retry_level = ""
	await _frames(2)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _count_idle(scene: Node) -> int:
	var n: int = 0
	for u: UnitState in scene.scenario.units:
		if u.is_scripted_idle():
			n += 1
	return n
