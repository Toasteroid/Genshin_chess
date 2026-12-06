extends SceneTree
## 敌人意图的「新鲜度」守卫：走完一步之后，虚线必须从**新格子**出发。
##
## 2026-12-05 真机截图：蓝色的意图虚线起点飘在敌人上方，不在它脚下。
## 根因：移动动作本身不发 ACTION_PERFORMED，只额外补了一个 MOVED 事件，
##       而 presenter 的 MOVED 分支只播走位动画、不重算意图 -> 意图停留在旧格子上。
##
## 运行：godot --headless --path game -s res://tests/test_ui_intent_freshness.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 意图新鲜度（移动后虚线不许从旧格子出发）===")
	_run.call_deferred()


func _run() -> void:
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	await _frames(2)
	scene._refresh_enemy_intents()
	await _frames(2)

	var overlay = scene.board_view.intents()
	var ids: Array = overlay.unit_ids()
	_check("有敌人的意图可断言（%d 个）" % ids.size(), not ids.is_empty())
	if ids.is_empty():
		_finish(scene)
		return

	var enemy_id: int = int(ids[0])
	var steps: Array = overlay.intent_of(enemy_id)
	_check("意图第一步从敌人当前格子出发",
		steps.size() > 0 and (steps[0] as Dictionary).get("from_cell") == scene.grid.get_cell_of(enemy_id))

	# 模拟「它自己走了一步」：换格 + 补一条 MOVED 事件（AI 移动就是这么发的）
	var from_cell: Vector2i = scene.grid.get_cell_of(enemy_id)
	var to_cell: Vector2i = _free_neighbour(scene, from_cell)
	_check("找得到相邻空格用于模拟移动（%s -> %s）" % [str(from_cell), str(to_cell)],
		to_cell.x >= 0 and scene.grid.is_inside(to_cell))
	if to_cell.x < 0:
		_finish(scene)
		return
	scene.grid.place_unit(enemy_id, to_cell)
	scene.pathfinder.sync_cells([to_cell])
	# 意图线跟的是**小人**（视觉格）：把视图一起挪过去，等价于这一格真的走完了
	var view: UnitView = scene.unit_views.views.get(enemy_id, null)
	if view != null:
		view.snap_to(BoardInteraction.cell_center(to_cell))
	# 让它成为当前行动者：只有行动者偏离才画红虚线（否则「旧线留着」没有解释）
	scene.session.turn_manager._order = [enemy_id] as Array[int]
	# 给它 AP，否则重算出来是空意图，就断言不到「从新格子出发」这件事
	var moved: UnitState = scene.scenario.unit_by_id(enemy_id)
	if moved != null:
		moved.begin_turn(2)
	scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move"))
	await scene.presenter.play_events()
	await _frames(2)

	# 该敌人不是当前行动者：重算会把它清掉（设计如此）。真正的不变量是下面这条：
	# 任何意图的第一步都不得从「它已经不在的格子」出发。
	# 新契约（2026-12-06 两轮）：按意图走 -> 剪成从新格子出发；偏离意图 -> 记红虚线解释旧线。
	# 另外：走完的这一手只吃**自己那一段**（蓝），黄段还留着 —— 它必须同样「不许无解释地停在旧格子」。
	var after: Array = overlay.intent_of(enemy_id)
	var deviated: bool = not (overlay.actual_path_of(enemy_id) as Array).is_empty()
	_check("移动后：要么从新格子出发，要么记为「偏离」（%d 步 / 偏离 %s）" % [after.size(), str(deviated)],
		after.is_empty() or (after[0] as Dictionary).get("from_cell") == to_cell or deviated)
	# 全部意图都要从各自当前格子出发（不只是被移动的那个）
	var stale: int = 0
	for raw_id: Variant in overlay.unit_ids():
		var uid: int = int(raw_id)
		var steps2: Array = overlay.intent_of(uid)
		if steps2.is_empty():
			continue
		if (steps2[0] as Dictionary).get("from_cell") == scene.grid.get_cell_of(uid):
			continue
		# 允许：这条线是「偏离前的原计划」，已经记了红虚线、正在淡出
		if (overlay.actual_path_of(uid) as Array).is_empty():
			stale += 1
	_check("没有「无解释地停在旧格子」的意图（残留 %d 个）" % stale, stale == 0)

	_finish(scene)


func _free_neighbour(scene, cell: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = cell + d
		if not scene.grid.is_inside(c):
			continue
		if scene.grid.is_terrain_walkable(c) and scene.grid.get_occupant(c) < 0:
			return c
	return Vector2i(-1, -1)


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
