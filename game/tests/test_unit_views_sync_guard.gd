extends SceneTree
## 回归守卫（2026-12-30 实机崩溃）：BattleUnitViews.sync_positions 在 await 走位补间期间，
## 有单位离场（views.erase）→ 快照里的 key 到恢复时已不在字典 → 直接 views[unit_id] 越界报错、协程中断。
## 事故：薇斯纳【翔风剑】落弹时 u28 被移除 → battle_unit_views.gd:81 Out of bounds get index '28'。
## oracle（换回旧代码会红）：await 期间移除 u12/u14 的视图后，后面的 u13 仍必须被同步到目标格。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")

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
	print("=== sync_positions：await 期间单位离场不得崩溃 ===")
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/charm_ui_click.json"
	battle.pacing_enabled = true
	battle.move_seconds = 0.03
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	for _i: int in 240:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			break
	var grid: GridState = battle.grid
	var views: BattleUnitViews = battle.unit_views
	var moved: Array[int] = [11, 12, 13, 14]
	var targets: Dictionary = {}
	for uid: int in moved:
		var from: Vector2i = grid.get_cell_of(uid)
		# 找一格「可走、无占位、无物件」的相邻格当走位目标（固定 +y 在测试图里可能是墙）
		var to: Vector2i = Vector2i(-1, -1)
		for dir: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var cand: Vector2i = from + dir
			if not grid.is_inside(cand) or not grid.is_terrain_walkable(cand):
				continue
			if grid.get_occupant(cand) >= 0 or grid.is_prop(cand):
				continue
			to = cand
			break
		_check("u%d 找到可走的走位目标格（from=%s to=%s）" % [uid, str(from), str(to)], to.x >= 0)
		grid.remove_unit(uid)
		grid.place_unit(uid, to)
		var unit: UnitState = battle.scenario.unit_by_id(uid)
		unit.set_move_path([to] as Array[Vector2i])
		targets[uid] = to
		views.view_of(uid).snap_to(BoardInteraction.cell_center(from))
	# 启动 sync_positions（第一个有路径的是 u11，会 await 它的补间）
	views.sync_positions()
	await _frames(1)
	# 补间进行中：u12/u14 离场（视图与棋盘登记移除）
	views.despawn(12)
	views.despawn(14)
	# 等同步协程跑完（最长 ~2s；旧代码在 u12 处越界中断，u13 永远停在原格）
	for _j: int in 240:
		await process_frame
		var probe: UnitView = views.view_of(13)
		if probe != null and probe.position.is_equal_approx(BoardInteraction.cell_center(targets[13] as Vector2i)):
			break
	var v13: UnitView = views.view_of(13)
	var want13: Vector2 = BoardInteraction.cell_center(targets[13] as Vector2i)
	_check("await 期间 u12/u14 离场后，后面的 u13 仍被同步到目标格（实际 %s / 期望 %s）" % [str(v13.position) if v13 != null else "缺", str(want13)],
		v13 != null and v13.position.is_equal_approx(want13))
	_check("离场的 u12/u14 视图已清掉", views.view_of(12) == null and views.view_of(14) == null)
	battle.queue_free()
	await _frames(2)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
