extends SceneTree
## 「继续战斗」端到端：存档里的快照经 BattleRequest -> battle_scene(retry_data) 回到同一手。
##   ① 快照里的血量/站位被恢复；
##   ② 章节从快照记录处继续（不是从头开始）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const SnapshotClass = preload("res://scripts/core/battle_snapshot.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 继续战斗（存档快照恢复） ===")
	# ① 打一局到 wave_1，打掉一个友军 2 点血，再抓快照
	var first = Scene.instantiate()
	first.pacing_enabled = false
	first.enemy_aim_seconds = 0.0
	first.auto_advance = false
	first.level_id = "fairy_village_01"
	root.add_child(first)
	await _frames(4)
	for i: int in 3:
		first.story_runner.skip_chapter()
		await _frames(2)
	first._story_battle_start()
	await _frames(8)
	var hero: UnitState = first.scenario.unit_by_id(1)
	var hero_cell: Vector2i = first.grid.get_cell_of(1)
	hero.apply_direct_hp_loss(2)
	var hp_after_damage: int = hero.get_hp()
	await _frames(2)
	var snapshot: Dictionary = SnapshotClass.capture(
		first.scenario, first.grid, first.wave_director, first.wave_spawner, "wave_1")
	_check("抓到快照（章节 %s，单位 %d 个）" % [str(snapshot.get("chapter", "")),
		(snapshot.get("units", []) as Array).size()],
		not snapshot.is_empty() and (snapshot.get("units", []) as Array).size() >= 3)
	first.queue_free()
	await _frames(2)

	# ② 当作「存档里的战斗」：BattleRequest 带上快照，重开一局
	BattleRequestClass.set_pending("fairy_village_01",
		"res://data/maps/fairy_village_01.json", [], snapshot)
	var second = Scene.instantiate()
	second.pacing_enabled = false
	second.enemy_aim_seconds = 0.0
	second.auto_advance = false
	root.add_child(second)
	await _frames(10)
	var restored: UnitState = second.scenario.unit_by_id(1)
	_check("我方单位血量从快照恢复（%d vs %d）" % [restored.get_hp(), hp_after_damage],
		restored.get_hp() == hp_after_damage)
	_check("站位从快照恢复（%s vs %s）" % [str(second.grid.get_cell_of(1)), str(hero_cell)],
		second.grid.get_cell_of(1) == hero_cell)
	_check("章节从快照处继续（%s）" % second.story_runner.current_chapter(),
		second.story_runner.current_chapter() == "wave_1")
	second.queue_free()
	await _frames(2)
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
