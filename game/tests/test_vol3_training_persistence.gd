extends SceneTree
## T14：训练状态在重试/存档快照（JSON 往返）后不破坏。
## 运行：godot --headless --path game -s res://tests/test_vol3_training_persistence.gd
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const BattleSceneClass = preload("res://scripts/ui/battle/battle_scene.gd")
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


func _run() -> void:
	print("=== T14 vol3 训练状态快照/重试往返 ===")
	var scene = BattleScenePack.instantiate()
	scene.level_id = "fairy_village_trainground"
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.result_navigation_enabled = false
	scene.level_exit_enabled = false
	root.add_child(scene)
	await _frames(12)
	# 跳到安妮西娅训练章（有 11 个靶标 + 14 个假人）
	scene.story_runner.skip_chapter()
	await _frames(6)
	_check("进入安妮西娅训练章（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "vol3_2_anisya")
	# 章节快照在下一帧抓取
	for i: int in 30:
		await process_frame
		if not scene.retry_flow.snapshot.is_empty():
			break
	_check("训练章快照已抓取（%s，单位 %d，靶标 %s）" % [
		str(scene.retry_flow.snapshot.get("chapter", "")),
		(scene.retry_flow.snapshot.get("units", []) as Array).size(),
		str((scene.retry_flow.snapshot.get("targets", {}) as Dictionary).size())],
		not scene.retry_flow.snapshot.is_empty()
		and str(scene.retry_flow.snapshot.get("chapter", "")) == "vol3_2_anisya")
	var snap: Dictionary = scene.retry_flow.snapshot.duplicate(true)
	_check("快照含 11 个靶标", (((snap.get("targets", {}) as Dictionary).get("cells", []) as Array)).size() == 11)
	# 破坏训练状态：打掉 T1 靶标 + 扣假人 u6 1 HP
	scene.scenario.targets.damage(Vector2i(29, 74), 1)
	var dummy6: UnitState = scene.scenario.unit_by_id(6)
	var hp6_before: int = dummy6.get_hp() if dummy6 != null else -1
	if dummy6 != null:
		dummy6.apply_damage(1.0)
	_check("训练状态已改变（靶标 11→%d，假人 HP %d→%d）" % [
		scene.scenario.targets.remaining(), hp6_before, dummy6.get_hp() if dummy6 != null else -1],
		scene.scenario.targets.remaining() == 10 and not scene.scenario.targets.has(Vector2i(29, 74))
		and dummy6 != null and dummy6.get_hp() < hp6_before)
	# 存档/读档同链：快照走 JSON 往返（存档写盘同构），再喂给 BattleScene.retry_data 同一条恢复链
	var json_text: String = JSON.stringify(snap)
	var roundtrip: Dictionary = JSON.parse_string(json_text) as Dictionary
	scene.queue_free()
	await _frames(2)
	BattleSceneClass.retry_snapshot = roundtrip
	BattleSceneClass.retry_chapter = str(snap.get("chapter", ""))
	BattleSceneClass.retry_level = "fairy_village_trainground"
	var restored = BattleScenePack.instantiate()
	restored.pacing_enabled = false
	restored.auto_advance = false
	restored.result_navigation_enabled = false
	restored.level_exit_enabled = false
	root.add_child(restored)
	await _frames(16)
	_check("重载回到安妮西娅训练章（%s）" % restored.story_runner.current_chapter(),
		restored.story_runner.current_chapter() == "vol3_2_anisya")
	_check("训练靶标恢复 11 个且 T1 仍在（%d，T1=%s）" % [
		restored.scenario.targets.remaining(), str(restored.scenario.targets.has(Vector2i(29, 74)))],
		restored.scenario.targets.remaining() == 11 and restored.scenario.targets.has(Vector2i(29, 74)))
	var r6: UnitState = restored.scenario.unit_by_id(6)
	_check("假人 u6 HP 恢复到快照值（%d → %d）" % [hp6_before, r6.get_hp() if r6 != null else -1],
		r6 != null and r6.get_hp() == hp6_before and r6.is_scripted_idle())
	var ev: int = restored.story_host.adapter.event_count({"kind": "TARGET_DESTROYED", "unit": 3, "tag": "melee"})
	_check("重载后训练章事件账本从零开始（TARGET_DESTROYED=%d）" % ev, ev == 0)
	_check("重载后仍有 14 个 scripted_idle 假人",
		_count_idle(restored) == 14)
	restored.queue_free()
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
