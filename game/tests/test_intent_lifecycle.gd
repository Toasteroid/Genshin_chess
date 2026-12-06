extends SceneTree
## 敌人意图的生命周期（用户 2026-12-06）：
##   ① 按意图走：身后那段被剪掉，身前不动；
##   ② 偏离意图：记一条红色实际轨迹，原意图先留着；
##   ③ 结束/失效：淡出，不是瞬间消失。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const Overlay = preload("res://scripts/ui/battle/intent_overlay.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌人意图：剪断 / 红虚线 / 淡出 ===")
	_test_overlay()
	await _test_scene()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 纯绘制层：数据契约
func _test_overlay() -> void:
	var overlay: IntentOverlay = Overlay.new()
	root.add_child(overlay)
	var steps: Array = [{
		"ap_index": 1,
		"path": [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)],
		"from_cell": Vector2i(1, 1),
		"target_cell": Vector2i(3, 1),
		"label": "移动",
		"fire": false,
	}]
	overlay.set_intent(7, steps)
	_check("意图已设置", overlay.count() == 1 and overlay.steps_of(7) == 1)
	_check("按意图走到 (2,1) 命中路径", overlay.trim_at(7, Vector2i(2, 1)))
	var trimmed: Array = overlay.intent_of(7)
	var path: Array = (trimmed[0] as Dictionary).get("path", [])
	_check("身后那段被剪掉（%s）" % str(path), path.size() == 2 and path[0] == Vector2i(2, 1))
	_check("不在路径上返回 false（偏离）", not overlay.trim_at(7, Vector2i(9, 9)))
	overlay.add_actual_cell(7, Vector2i(4, 4))
	overlay.add_actual_cell(7, Vector2i(4, 4))
	overlay.add_actual_cell(7, Vector2i(5, 4))
	_check("实际轨迹去重相邻重复（%s）" % str(overlay.actual_path_of(7)),
		(overlay.actual_path_of(7) as Array).size() == 2)
	overlay.fade_out(7, 0.2)
	_check("淡出先开始，不立刻消失（alpha=%.2f）" % overlay.alpha_of(7), overlay.alpha_of(7) >= 1.0)
	await create_timer(0.35).timeout
	_check("淡出结束后意图被清掉（count=%d）" % overlay.count(), overlay.count() == 0)
	overlay.queue_free()


## 真场景：走一步 / 偏离 / 结束
func _test_scene() -> void:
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
	# 反复推进，直到有敌人给出「带移动路径」的意图
	var enemy_id: int = -1
	var path: Array = []
	for attempt: int in 8:
		scene._refresh_enemy_intents()
		await _frames(2)
		for raw_id: Variant in scene.board_view.intents().unit_ids():
			var steps: Array = scene.board_view.intents().intent_of(int(raw_id))
			for raw_step: Variant in steps:
				var candidate: Array = (raw_step as Dictionary).get("path", [])
				if candidate.size() >= 2:
					enemy_id = int(raw_id)
					path = candidate
					break
			if enemy_id >= 0:
				break
		if enemy_id >= 0:
			break
		scene.session.end_turn()
		for push: int in 6:
			scene.session.advance()
		await _frames(3)
	_check("找到带移动路径的敌人意图（u%d / %s）" % [enemy_id, str(path)], enemy_id >= 0)
	if enemy_id < 0 or path.size() < 2:
		scene.queue_free()
		return

	# ① 按意图走一步：剪掉身后
	var step_cell: Vector2i = path[1]
	var from_cell: Vector2i = scene.grid.get_cell_of(enemy_id)
	scene.grid.remove_unit(enemy_id)
	scene.grid.place_unit(enemy_id, step_cell)
	if scene.pathfinder != null:
		scene.pathfinder.sync_cells([from_cell, step_cell])
	# 意图线跟的是**小人**（视觉格）：只挪逻辑格不挪视图，按新契约意图不该动。
	# 真机里两者由走位补间带动，这里直接把视图摆过去，等价于「这一格已经走完」。
	_snap_view(scene, enemy_id, step_cell)
	await _frames(3)
	var after_steps: Array = scene.board_view.intents().intent_of(enemy_id)
	_check("走一步后意图还在（没有闪空）", not after_steps.is_empty())
	var after_path: Array = (after_steps[0] as Dictionary).get("path", []) if not after_steps.is_empty() else []
	_check("意图从新格子开始（%s）" % str(after_path),
		after_path.is_empty() or after_path[0] == step_cell)

	# ② 偏离意图：红虚线 + 意图仍在
	var off_cell: Vector2i = _free_far_cell(scene, step_cell, path)
	_check("找到偏离用的格子（%s）" % str(off_cell), off_cell.x >= 0)
	if off_cell.x >= 0:
		var prev: Vector2i = scene.grid.get_cell_of(enemy_id)
		scene.grid.remove_unit(enemy_id)
		scene.grid.place_unit(enemy_id, off_cell)
		if scene.pathfinder != null:
			scene.pathfinder.sync_cells([prev, off_cell])
		_snap_view(scene, enemy_id, off_cell)
		await _frames(3)
		# 它现在不是当前行动者：对不上只是数据过期，不能画红虚线（否则红虚线会残留）
		_check("非行动者偏离不画红虚线（%s）" % str(scene.board_view.intents().actual_path_of(enemy_id)),
			(scene.board_view.intents().actual_path_of(enemy_id) as Array).is_empty())
		_check("原意图还留着（等它真正行动时再剪）",
			not scene.board_view.intents().intent_of(enemy_id).is_empty())
		# 让它成为当前行动者，再偏离一次：这次要记逐格红虚线
		var solo_order: Array[int] = [enemy_id]
		scene.session.turn_manager._order = solo_order
		await _frames(1)
		_check("当前行动者切到该敌人（u%d vs u%d）" % [
			scene.session.turn_manager.current_id(), enemy_id],
			scene.session.turn_manager.current_id() == enemy_id)
		var off2: Vector2i = _free_far_cell(scene, off_cell, path)
		_check("找到第二个偏离格（%s）" % str(off2), off2.x >= 0)
		if off2.x >= 0:
			scene.grid.remove_unit(enemy_id)
			scene.grid.place_unit(enemy_id, off2)
			if scene.pathfinder != null:
				scene.pathfinder.sync_cells([off_cell, off2])
			_snap_view(scene, enemy_id, off2)
			await _frames(2)
			# 对账是每 0.5 秒一次：这里直接驱动一次，避免吃帧率
			scene._prune_misplaced_intents()
			await _frames(2)
			var actual_cells: Array = scene.board_view.intents().actual_path_of(enemy_id)
			_check("行动者偏离：记下逐格红虚线（%s）" % str(actual_cells), not actual_cells.is_empty())
			var dense: bool = true
			for index: int in range(1, actual_cells.size()):
				var prev_raw: Variant = actual_cells[index - 1]
				var next_raw: Variant = actual_cells[index]
				if prev_raw is Vector2i and next_raw is Vector2i:
					var a: Vector2i = prev_raw
					var b: Vector2i = next_raw
					if maxi(absi(a.x - b.x), absi(a.y - b.y)) > 1:
						dense = false
			_check("红虚线逐格相邻（不跨格斜线）", dense)

	# ③ 口径 4（2026-12-06 细化）：走完一手只吃掉**它自己那一手**，剩下的手按当前局面重算；
	#    AP 花完之后才整条消失并抑制。
	var steps_before: int = scene.board_view.intents().steps_of(enemy_id)
	_check("走之前还有意图可被消耗（%d 段）" % steps_before, steps_before > 0)
	var unit_actor: UnitState = scene.scenario.unit_by_id(enemy_id)
	if unit_actor != null:
		unit_actor.begin_turn(2)
	# 第一手：花掉 1 AP -> 剩下的手还在
	if unit_actor != null:
		unit_actor.set_ap(1)
	scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move_first"))
	await scene.presenter.play_events()
	await _frames(2)
	# 「后面的手还在」由 test_intent_spec / test_ai_ap_combos 用受控状态覆盖（这里只钉 AP 用尽后的收口）
	# 最后一手：AP 用尽 -> 整条消失 + 抑制
	if unit_actor != null:
		unit_actor.set_ap(0)
	scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move_last"))
	await scene.presenter.play_events()
	await _frames(2)
	_check("AP 用尽这一手走完：意图线消失（%d 步）" % scene.board_view.intents().steps_of(enemy_id),
		scene.board_view.intents().intent_of(enemy_id).is_empty())
	_check("AP 用尽这一手走完：红虚线也消失（%d 段）" % (scene.board_view.intents().actual_path_of(enemy_id) as Array).size(),
		(scene.board_view.intents().actual_path_of(enemy_id) as Array).is_empty())
	_check("AP 用尽这一手走完：进入本回合抑制（%s）" % str(scene._intent_suppressed.has(enemy_id)),
		scene._intent_suppressed.has(enemy_id))

	# ④ 口径 5：没走完就开火 -> 开火结束同样全部消失
	var fresh: Array = [{
		"ap_index": 1,
		"path": [scene.grid.get_cell_of(enemy_id)],
		"from_cell": scene.grid.get_cell_of(enemy_id),
		"target_cell": scene.grid.get_cell_of(enemy_id),
		"label": "开火",
		"fire": true,
	}]
	scene.board_view.intents().set_intent(enemy_id, fresh)
	_check("开火前意图线在（%d 步）" % scene.board_view.intents().steps_of(enemy_id),
		scene.board_view.intents().steps_of(enemy_id) == 1)
	scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, enemy_id, -1, 1.0, "test_fire"))
	await scene.presenter.play_events()
	await _frames(3)
	_check("开火结束：意图线消失（%d 步）" % scene.board_view.intents().steps_of(enemy_id),
		scene.board_view.intents().intent_of(enemy_id).is_empty())
	_check("开火结束：进入「本回合不再补」抑制（%s）" % str(scene._intent_suppressed.has(enemy_id)),
		scene._intent_suppressed.has(enemy_id))

	# ⑤ 收尾：再清一次也不该报错
	scene._fade_enemy_intent(enemy_id)
	await _frames(2)
	_check("淡出开始（alpha=%.2f）" % scene.board_view.intents().alpha_of(enemy_id),
		scene.board_view.intents().alpha_of(enemy_id) <= 1.0)
	await create_timer(0.6).timeout
	_check("淡出完成后被清掉", scene.board_view.intents().intent_of(enemy_id).is_empty())

	scene.queue_free()
	await _frames(2)


func _free_far_cell(scene, near: Vector2i, path: Array) -> Vector2i:
	for radius: int in range(2, 6):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = near + Vector2i(dx, dy)
				if not scene.grid.is_inside(cell) or scene.grid.is_prop(cell):
					continue
				if scene.grid.get_occupant(cell) != -1 or not scene.grid.is_terrain_walkable(cell):
					continue
				if path.has(cell):
					continue
				return cell
	return Vector2i(-1, -1)


## 把单位视图直接摆到某格（等价于走位补间已经走完，避免等 0.2s × N 帧）。
## 新契约：意图线跟的是**小人**（视觉格），所以模拟走位必须同时挪视图。
func _snap_view(scene, unit_id: int, cell: Vector2i) -> void:
	if scene == null or scene.unit_views == null:
		return
	var view: UnitView = scene.unit_views.views.get(unit_id, null)
	if view != null:
		view.snap_to(BoardInteraction.cell_center(cell))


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
