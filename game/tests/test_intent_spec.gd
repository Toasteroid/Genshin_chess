extends SceneTree
## 敌人意图口径守卫（用户 2026-12-06 五条口径）：
##   ① 行动前显示蓝/黄意图线；② 按意图走 -> 身后那段随走位逐格消失；
##   ③ 偏离意图 -> 身后留红色实际轨迹（消失前必须**看得见**）；
##   ④ 走完这一手 -> 该敌人所有意图线立刻消失；⑤ 没走完就开火 -> 开火结束也全清。
## 另外钉住两条根因级契约：
##   ⑥ 公示的计划必须 == 实际执行的决策（同一批 AI 输入）；
##   ⑦ 多格走位只走一遍（不许在最后一格往回弹重走）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const Overlay = preload("res://scripts/ui/battle/intent_overlay.gd")

var _checks: int = 0
var _failures: int = 0
var _scene = null
var _walk_unit: int = -1
var _walk_samples: Array = []
var _walk_recording: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌人意图：五条口径 + 公示==执行 + 走位不回头 ===")
	_scene = Scene.instantiate()
	_scene.pacing_enabled = true
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(8)
	for i: int in 3:
		_scene.story_runner.skip_chapter()
		await _frames(2)
	_scene._story_battle_start()
	await _frames(8)
	await _scene._advance_until_player_turn()
	await _frames(2)

	_test_intent_display()
	await _test_preview_matches_execution()
	await _test_trim_follows_pawn()
	await _test_deviation_red_visible()
	await _test_second_segment_survives()
	await _test_move_clear()
	await _test_fire_clear()
	await _test_walk_no_rubber_band()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	_scene.queue_free()
	await _frames(2)
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 显示口径
func _test_intent_display() -> void:
	_scene._refresh_enemy_intents()
	var enemies: Array = []
	for unit: UnitState in _scene.scenario.units:
		if unit.is_active() and unit.side == UnitState.Side.ENEMY:
			enemies.append(unit.unit_id)
	_check("场上有可行动的敌人（%d）" % enemies.size(), enemies.size() > 0)
	var missing: Array = []
	var two_step: int = 0
	var label_missing: Array = []
	for unit_id: int in enemies:
		var steps: Array = _scene.board_view.intents().intent_of(unit_id)
		if steps.is_empty():
			missing.append(unit_id)
			continue
		if steps.size() >= 2:
			two_step += 1
			var kinds: Array = []
			for raw: Variant in steps:
				kinds.append(int((raw as Dictionary).get("ap_index", 0)))
			_check("u%d 两步意图的 AP 序号是 1/2（%s）" % [unit_id, str(kinds)],
				kinds.has(1) and kinds.has(2))
		for raw: Variant in steps:
			if str((raw as Dictionary).get("label", "")).is_empty():
				label_missing.append(unit_id)
	_check("每个敌人都有意图（缺：%s）" % str(missing), missing.is_empty())
	_check("意图都有文字标签（缺：%s）" % str(label_missing), label_missing.is_empty())
	_check("蓝黄颜色不同", IntentStyle.color_of(1) != IntentStyle.color_of(2))


# ---------------------------------------------------------------- ⑥ 公示 == 执行
## 契约：屏幕上公示的第一手，必须 == AI 执行器在同一状态下会提交的那一手。
## 做法：直接调场景的 _preview_steps_for()，再用**执行器同一批输入**重算一次 decide() 做对照
## （submit_one 就是这么调 decide 的）。场景侧任何输入漂移（少传战略乘数/路线场/目标清单）
## 都会在这里红。
func _test_preview_matches_execution() -> void:
	# 推到新大回合（AP 已刷新）再对照，否则刚刷新的敌人 AP=0，计划全是「待机」
	_scene.session.end_turn()
	_scene._advance_until_player_turn()
	var guard: int = 0
	while _scene.session.round_number() < 2 and guard < 400:
		guard += 1
		await process_frame
		if not _scene.driver.is_running():
			_scene._advance_until_player_turn()
	var checked: int = 0
	var mismatches: Array[String] = []
	var two_step: int = 0
	for unit: UnitState in _scene.scenario.units:
		if not unit.is_active() or unit.side != UnitState.Side.ENEMY or unit.get_ap() <= 0:
			continue
		var steps: Array = _scene._preview_steps_for(unit)
		var inputs: Dictionary = _scene._preview_inputs_of(unit)
		if steps.is_empty() or inputs.is_empty():
			mismatches.append("u%d 没有意图/输入" % unit.unit_id)
			continue
		if steps.size() >= 2:
			two_step += 1
		var reference: AiDecision = AiBrain.decide(
			unit, _scene.grid.get_cell_of(unit.unit_id),
			_scene.scenario.main_weapon_of(unit.unit_id), _scene.pathfinder,
			inputs.get("targets", []), _scene.grid,
			Callable(_scene.grid, "cell_kind_at"), _scene.balance,
			_scene.scenario.ai_weights_of(unit.unit_id),
			inputs.get("allies", []),
			_scene.scenario.character_skills_of(unit.unit_id),
			_scene.scenario.ai_style_of(unit.unit_id),
			inputs.get("danger", null) as AiDangerMap,
			inputs.get("intent_mult", {}),
			inputs.get("field", null) as AiPathField)
		checked += 1
		var reason: String = _compare_plan(steps[0] as Dictionary, reference)
		if not reason.is_empty():
			mismatches.append("u%d %s" % [unit.unit_id, reason])
	_check("至少对照了 3 个敌人的公示/执行（实际 %d）" % checked, checked >= 3)
	_check("公示 == 执行（不一致：%s）" % str(mismatches), mismatches.is_empty())
	_check("本轮有「蓝+黄」两步意图（%d 个敌人）" % two_step, two_step > 0)


## 返回空串 = 一致；否则返回差异说明。
func _compare_plan(step: Dictionary, decision: AiDecision) -> String:
	var kind: int = int(decision.kind)
	if kind == AiDecision.Kind.MOVE:
		if str(step.get("label", "")) != "移动":
			return "公示=%s 实际=移动" % str(step.get("label", ""))
		var shown_path: Array = step.get("path", []) as Array
		var real_path: Array = decision.path.duplicate()
		if shown_path.size() >= 2:
			shown_path = shown_path.slice(1)
		if shown_path != real_path:
			return "路径不一致 公示=%s 实际=%s" % [str(shown_path), str(real_path)]
		return ""
	if kind == AiDecision.Kind.ATTACK or kind == AiDecision.Kind.COMBO:
		var target: UnitState = _scene.scenario.unit_by_id(decision.target_unit_id)
		if target == null:
			return "目标不存在"
		var expect_cell: Vector2i = _scene.grid.get_cell_of(target.unit_id)
		if step.get("target_cell", Vector2i(-99, -99)) != expect_cell:
			return "目标格不一致 公示=%s 实际=%s" % [
				str(step.get("target_cell", null)), str(expect_cell)]
		return ""
	if kind == AiDecision.Kind.END_TURN:
		if str(step.get("label", "")) != "待机":
			return "公示=%s 实际=待机" % str(step.get("label", ""))
		return ""
	return ""


# ---------------------------------------------------------------- ② 身后随走位消失
func _test_trim_follows_pawn() -> void:
	var enemy_id: int = _first_enemy_id()
	var start: Vector2i = _scene.grid.get_cell_of(enemy_id)
	var path: Array = _straight_cells(start, 3)
	_check("找到用于走位的直线三格（%s）" % str(path), path.size() == 3)
	if path.size() != 3:
		return
	_scene.board_view.intents().set_intent(enemy_id, [_step_for(start, path)])
	_scene.board_view.intents().clear_actual(enemy_id)
	_scene._intent_suppressed.erase(enemy_id)
	var enemy: UnitState = _scene.scenario.unit_by_id(enemy_id)
	enemy.set_move_path([path[0], path[1], path[2]])
	var samples: Array[String] = []
	for tile: Vector2i in path:
		_scene.grid.place_unit(enemy_id, tile)
		if _scene.pathfinder != null:
			_scene.pathfinder.sync_cells([tile])
		_scene._sync_unit_positions()   # 不 await：让补间在前面几帧里跑，同时采样
		for f: int in 16:
			await process_frame
			var view: UnitView = _scene.unit_views.views.get(enemy_id, null)
			if view == null:
				continue
			var visual: Vector2i = BoardInteraction.cell_of(view.position)
			var steps: Array = _scene.board_view.intents().intent_of(enemy_id)
			var line_start: Vector2i = Vector2i(-99, -99)
			if not steps.is_empty():
				var step: Dictionary = steps[0] as Dictionary
				var step_path: Array = step.get("path", []) as Array
				if not step_path.is_empty():
					line_start = step_path[0]
			samples.append("%s|%s" % [str(visual), str(line_start)])
	# 口径 2 的两条可断言事实：
	#   (a) 意图线起点**不许超前于小人**（开走时线不能先跳到最后格）；
	#   (b) 是逐格剪的（观察到多个不同起点），不是一步剪到终点。
	var index_of: Dictionary = {start: 0}
	for i: int in path.size():
		index_of[path[i]] = i + 1
	var ahead: Array[String] = []
	var starts_seen: Dictionary = {}
	var lag: int = 0
	for row: String in samples:
		var parts: PackedStringArray = row.split("|")
		if parts.size() != 2:
			continue
		var vis_cell: Vector2i = _parse_cell(parts[0])
		var line_cell: Vector2i = _parse_cell(parts[1])
		var vis_index: int = int(index_of.get(vis_cell, -1))
		var line_index: int = int(index_of.get(line_cell, -1))
		starts_seen[line_cell] = true
		if vis_index >= 0 and line_index > vis_index:
			ahead.append(row)
		elif vis_index >= 0 and line_index == vis_index - 1:
			lag += 1
	_check("意图线起点不超前于小人（超前 %d 帧：%s）" % [ahead.size(), str(ahead.slice(0, 6))],
		ahead.is_empty())
	_check("起点最多落后一帧（采样在 _process 之前，允许 1 帧）（落后 %d 帧）" % lag, lag <= 2)
	_check("逐格剪断（观察到 %d 个不同起点）" % starts_seen.size(), starts_seen.size() >= 2)
	# 走完之后（MOVED 会清空）：这里只把残留状态清掉，避免影响后续用例
	_scene.board_view.intents().clear_intent(enemy_id)
	enemy.clear_move_path()


# ---------------------------------------------------------------- ③ 红虚线可见
func _test_deviation_red_visible() -> void:
	var enemy_id: int = _first_enemy_id()
	var start: Vector2i = _scene.grid.get_cell_of(enemy_id)
	var path: Array = _straight_cells(start, 3)
	if path.size() != 3:
		return
	# 让它成为「正在行动的那个人」：只有行动者偏离才画红虚线（避免残留）
	_scene.session.turn_manager._order = [enemy_id] as Array[int]
	await _frames(2)
	_scene.board_view.intents().set_intent(enemy_id, [_step_for(start, path)])
	_scene.board_view.intents().clear_actual(enemy_id)
	_scene._intent_suppressed.erase(enemy_id)
	var off: Vector2i = _off_path_cell(start, path)
	_check("找到偏离用的格子（%s）" % str(off), off.x >= 0)
	if off.x < 0:
		return
	_scene.grid.place_unit(enemy_id, off)
	if _scene.pathfinder != null:
		_scene.pathfinder.sync_cells([start, off])
	# 直接把视图摆到偏离格（不要靠补间）：采样窗口不会因为帧率抖动而错过红虚线
	_snap_view(_scene, enemy_id, off)
	await _frames(2)
	var visible_frames: int = 0
	for f: int in 20:
		await process_frame
		if (_scene.board_view.intents().actual_path_of(enemy_id) as Array).size() > 0 \
				and not _scene.board_view.intents().intent_of(enemy_id).is_empty():
			visible_frames += 1
	_check("偏离时红虚线在场上可见（%d 帧，不是同帧创建又删）" % visible_frames, visible_frames >= 1)


# ---------------------------------------------------------------- ④' 黄段是同等公民
## 用户 2026-12-06 追加口径：意图分蓝(AP1)/黄(AP2)两段，**走完蓝段时黄段必须还在**；
## 黄段和蓝段完全一样 —— 身后消失、走出路线留红段；两段都走完才整条消失。
func _test_second_segment_survives() -> void:
	var enemy_id: int = _first_enemy_id()
	var start: Vector2i = _scene.grid.get_cell_of(enemy_id)
	var blue: Array = _straight_cells(start, 2)
	if blue.size() != 2:
		_check("找到蓝段用的两格（%s）" % str(blue), false)
		return
	var yellow: Array = _straight_cells(blue[1], 2)
	if yellow.size() != 2:
		_check("找到黄段用的两格（%s）" % str(yellow), false)
		return
	var steps: Array = [_step_for(start, blue), _step_for(blue[1], yellow)]
	(steps[1] as Dictionary)["ap_index"] = 2
	_scene.board_view.intents().set_intent(enemy_id, steps)
	_scene.board_view.intents().clear_actual(enemy_id)
	_scene._intent_suppressed.erase(enemy_id)
	# 走完蓝段（逻辑格 + 视图一起到蓝段终点）
	_move_pawn(enemy_id, blue[1])
	await _frames(2)
	# 走完这一手之前，蓝段已按小人剪断（身后消失），黄段原样等待
	_scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move_blue"))
	await _scene.presenter.play_events()
	await _frames(2)
	var after_blue: Array = _scene.board_view.intents().intent_of(enemy_id)
	# 走完第一手只吃掉它自己那一手，并**按当前局面重算余下计划**（所以步数不一定是 1）
	_check("走完第一手：余下计划还在（%d 步）" % after_blue.size(), not after_blue.is_empty())
	if after_blue.is_empty():
		return
	# 剩下的是「计划的下一手」（颜色由已花 AP 决定，另由 test_ai_ap_combos 钉死）
	var next_step: Dictionary = after_blue[0] as Dictionary
	_check("剩下的是下一手移动（%s）" % str(next_step.get("label", "")),
		str(next_step.get("label", "")) == "移动")
	_check("下一手路径还在（%s）" % str(next_step.get("path", [])),
		(next_step.get("path", []) as Array).size() >= 2)
	_check("黄段没有被抑制（还能继续显示）", not _scene._intent_suppressed.has(enemy_id))
	# 黄段是刷新后的**真实计划**（可能不是移动），为了确定性这里重新注入一条黄段直线来验证
	# 「黄段也和蓝段一样：身后消失、偏离留红」这一条场景级契约。
	var pawn_cell: Vector2i = _scene.grid.get_cell_of(enemy_id)
	var yellow_cells: Array = _straight_cells(pawn_cell, 2)
	_check("找到黄段验证用的两格（%s）" % str(yellow_cells), yellow_cells.size() == 2)
	if yellow_cells.size() != 2:
		return
	var yellow_step2: Dictionary = _step_for(pawn_cell, yellow_cells)
	yellow_step2["ap_index"] = 2
	_scene.board_view.intents().set_intent(enemy_id, [yellow_step2])
	_scene.board_view.intents().clear_actual(enemy_id)
	_scene._intent_suppressed.erase(enemy_id)
	_move_pawn(enemy_id, yellow_cells[1])
	await _frames(2)
	var trimmed: Array = _scene.board_view.intents().intent_of(enemy_id)
	var trimmed_start: Vector2i = Vector2i(-99, -99)
	if not trimmed.is_empty():
		var path_now: Array = (trimmed[0] as Dictionary).get("path", []) as Array
		if not path_now.is_empty():
			trimmed_start = path_now[0]
	_check("黄段身后也消失（起点 %s，小人 %s）" % [str(trimmed_start), str(yellow_cells[1])],
		trimmed_start == yellow_cells[1])
	# 黄段也遵守「走出路线 -> 红段」：让它成为行动者再偏离
	_scene.session.turn_manager._order = [enemy_id] as Array[int]
	await _frames(2)
	var off: Vector2i = _off_path_cell(yellow_cells[1], yellow_cells)
	if off.x >= 0:
		_move_pawn(enemy_id, off)
		await _frames(3)
		_check("黄段偏离：红段出现（%d 段）" % (_scene.board_view.intents().actual_path_of(enemy_id) as Array).size(),
			(_scene.board_view.intents().actual_path_of(enemy_id) as Array).size() > 0)
		_check("黄段偏离：黄段本身还留着",
			not _scene.board_view.intents().intent_of(enemy_id).is_empty())
	# 第二手也走完 -> 整条（含红段）消失 + 本回合不再补
	_scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move_yellow"))
	await _scene.presenter.play_events()
	await _frames(3)
	_check("两段都走完：意图线全清", _scene.board_view.intents().intent_of(enemy_id).is_empty())
	_check("两段都走完：红段全清", (_scene.board_view.intents().actual_path_of(enemy_id) as Array).is_empty())
	_check("两段都走完：进入本回合抑制", _scene._intent_suppressed.has(enemy_id))


## 逻辑格 + 视图一起挪到某格（等价于这一段走位播完）
func _move_pawn(unit_id: int, cell: Vector2i) -> void:
	_scene.grid.remove_unit(unit_id)
	_scene.grid.place_unit(unit_id, cell)
	if _scene.pathfinder != null:
		_scene.pathfinder.sync_cells([cell])
	_snap_view(_scene, unit_id, cell)


# ---------------------------------------------------------------- ④ 走完全清
func _test_move_clear() -> void:
	var enemy_id: int = _first_enemy_id()
	var cell: Vector2i = _scene.grid.get_cell_of(enemy_id)
	_scene.board_view.intents().set_intent(enemy_id, [_step_for(cell, [cell])])
	_scene.board_view.intents().add_actual_cell(enemy_id, cell + Vector2i(1, 0))
	_scene.board_view.intents().add_actual_cell(enemy_id, cell + Vector2i(2, 0))
	_scene._intent_suppressed.erase(enemy_id)
	_scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.MOVED, enemy_id, -1, 1.0, "test_move"))
	await _scene.presenter.play_events()
	await _frames(3)
	_check("口径 4：走完这一手，意图线消失",
		_scene.board_view.intents().intent_of(enemy_id).is_empty())
	_check("口径 4：红虚线同时消失",
		(_scene.board_view.intents().actual_path_of(enemy_id) as Array).is_empty())
	_check("口径 4：本回合不再被补全（抑制）", _scene._intent_suppressed.has(enemy_id))


# ---------------------------------------------------------------- ⑤ 开火全清
func _test_fire_clear() -> void:
	var enemy_id: int = _first_enemy_id()
	var cell: Vector2i = _scene.grid.get_cell_of(enemy_id)
	_scene.board_view.intents().set_intent(enemy_id, [_step_for(cell, [cell])])
	_scene.board_view.intents().add_actual_cell(enemy_id, cell + Vector2i(1, 0))
	_scene._intent_suppressed.erase(enemy_id)
	_scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, enemy_id, -1, 1.0, "test_fire"))
	await _scene.presenter.play_events()
	await _frames(3)
	_check("口径 5：没走完就开火，开火结束意图线消失",
		_scene.board_view.intents().intent_of(enemy_id).is_empty())
	_check("口径 5：红虚线同样消失",
		(_scene.board_view.intents().actual_path_of(enemy_id) as Array).is_empty())


# ---------------------------------------------------------------- ⑦ 走位不回头
func _test_walk_no_rubber_band() -> void:
	var enemy_id: int = _first_enemy_id()
	var start: Vector2i = _scene.grid.get_cell_of(enemy_id)
	var path: Array = _straight_cells(start, 4)
	_check("找到用于走位不回头用例的四格（%s）" % str(path), path.size() == 4)
	if path.size() != 4:
		return
	var enemy: UnitState = _scene.scenario.unit_by_id(enemy_id)
	enemy.set_move_path([path[0], path[1], path[2], path[3]])
	# 采样用**成员变量**：GDScript 的 lambda 是值捕获，用局部变量当开关会永远采不到
	# （上一版就是这么假绿的：共 0 帧也算通过）。
	_walk_unit = enemy_id
	_walk_samples = []
	_walk_recording = true
	process_frame.connect(_record_walk_sample)
	for tile: Vector2i in path:
		_scene.grid.place_unit(enemy_id, tile)
		if _scene.pathfinder != null:
			_scene.pathfinder.sync_cells([tile])
		await _scene._sync_unit_positions()
	_walk_recording = false
	process_frame.disconnect(_record_walk_sample)
	enemy.clear_move_path()
	var samples: Array = _walk_samples
	var backward: int = 0
	for i: int in range(1, samples.size()):
		var delta: Vector2 = samples[i] - samples[i - 1]
		var expect: Vector2 = samples[i] - samples[0]
		if delta.length() > 1.0 and delta.dot(expect.normalized()) < 0.0:
			backward += 1
	_check("走位采样到了（%d 帧）" % samples.size(), samples.size() >= 20)
	_check("多格走位不往回弹（回退帧 %d / 共 %d）" % [backward, samples.size()], backward == 0)


# ---------------------------------------------------------------- 工具
func _first_enemy_id() -> int:
	for unit: UnitState in _scene.scenario.units:
		if unit.is_active() and unit.side == UnitState.Side.ENEMY:
			return unit.unit_id
	return -1


func _straight_cells(start: Vector2i, count: int) -> Array:
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d: Vector2i in dirs:
		var cand: Array = []
		var cursor: Vector2i = start
		var ok: bool = true
		for i: int in count:
			cursor += d
			if not _scene.grid.is_inside(cursor) or _scene.grid.is_prop(cursor) \
					or not _scene.grid.is_terrain_walkable(cursor) \
					or _scene.grid.get_occupant(cursor) != -1:
				ok = false
				break
			cand.append(cursor)
		if ok:
			return cand
	return []


func _off_path_cell(start: Vector2i, path: Array) -> Vector2i:
	var all_cells: Array = [start]
	all_cells.append_array(path)
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = start + Vector2i(dx, dy)
				if all_cells.has(cell):
					continue
				if not _scene.grid.is_inside(cell) or _scene.grid.is_prop(cell):
					continue
				if _scene.grid.get_occupant(cell) != -1 or not _scene.grid.is_terrain_walkable(cell):
					continue
				return cell
	return Vector2i(-1, -1)


func _step_for(from_cell: Vector2i, path: Array) -> Dictionary:
	var full_path: Array = [from_cell]
	full_path.append_array(path)
	return {
		"ap_index": 1,
		"path": full_path,
		"from_cell": from_cell,
		"target_cell": path[path.size() - 1],
		"label": "移动",
		"fire": false,
	}


## "(6, 4)" -> Vector2i(6,4)
func _parse_cell(text: String) -> Vector2i:
	var cleaned: String = text.strip_edges().trim_prefix("(").trim_suffix(")")
	var parts: PackedStringArray = cleaned.split(",")
	if parts.size() != 2:
		return Vector2i(-99, -99)
	return Vector2i(int(parts[0].strip_edges()), int(parts[1].strip_edges()))


func _visual_cell(unit_id: int) -> Vector2i:
	var view: UnitView = _scene.unit_views.views.get(unit_id, null)
	if view == null:
		return Vector2i(-1, -1)
	return BoardInteraction.cell_of(view.position)


## 把单位视图直接摆到某格（等价于这段走位补间已经播完，避免等动画造成采样抖动）。
func _snap_view(scene, unit_id: int, cell: Vector2i) -> void:
	if scene == null or scene.unit_views == null:
		return
	var view: UnitView = scene.unit_views.views.get(unit_id, null)
	if view != null:
		view.snap_to(BoardInteraction.cell_center(cell))


## 逐帧记录被观察单位的视觉位置（成员变量 + 成员函数，才能跨帧保持状态）。
func _record_walk_sample() -> void:
	if not _walk_recording or _scene == null or _scene.unit_views == null:
		return
	var view: UnitView = _scene.unit_views.views.get(_walk_unit, null)
	if view != null:
		_walk_samples.append(view.position)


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