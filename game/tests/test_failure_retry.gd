extends SceneTree
## 失败重试 UI：本章快照存在 + 战败后出现「重试本章」按钮。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 失败重试 UI / 章节快照 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	# 跳过前三章到第一波（跳过不会执行 battle_start，手动放行）
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	_check("进入第一波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_1")
	scene._story_battle_start()
	await _frames(8)
	_check("本章快照已抓取（%s）" % scene.retry_flow.snapshot.get("chapter", ""),
		not scene.retry_flow.snapshot.is_empty() and str(scene.retry_flow.snapshot.get("chapter", "")) == "wave_1")
	_check("快照含单位（%d）" % (scene.retry_flow.snapshot.get("units", []) as Array).size(),
		(scene.retry_flow.snapshot.get("units", []) as Array).size() >= 3)

	# 全灭我方 → 战败
	for unit: UnitState in scene.session.units:
		if unit.side == UnitState.Side.PLAYER:
			unit.force_death()
	scene.session._check_battle_over()
	scene._maybe_show_retry()
	await _frames(2)
	_check("战败判定", scene.session.is_over() and scene.session.over_text() == "defeat")
	_check("重试按钮出现", scene.retry_flow.layer != null and scene.retry_flow.layer.visible)
	_check("按钮文案", scene.retry_flow.button != null and scene.retry_flow.button.text == "重试本章")

	# 模拟「重试本章」后的重载：用快照喂给一个新场景
	var snapshot: Dictionary = scene.retry_flow.snapshot.duplicate(true)
	scene.queue_free()
	await _frames(2)
	BattleScene.retry_snapshot = snapshot
	BattleScene.retry_chapter = "wave_1"
	BattleScene.retry_level = "fairy_village_01"
	var restored = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	restored.pacing_enabled = false
	restored.auto_advance = false
	get_root().add_child(restored)
	await _frames(12)
	_check("重载后回到第一波（%s）" % restored.story_runner.current_chapter(),
		restored.story_runner.current_chapter() == "wave_1")
	_check("重载后单位回填", restored.scenario.unit_by_id(1) != null and restored.scenario.unit_by_id(1).is_active())
	_check("重载后快照可再次抓取", not restored.retry_flow.snapshot.is_empty())
	restored.queue_free()
	BattleScene.retry_snapshot = {}
	BattleScene.retry_chapter = ""
	BattleScene.retry_level = ""
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
