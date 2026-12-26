extends SceneTree
## 悔棋验收：
##   1) UndoMoveAction 本身：把单位放回原格、还原 AP、一步完成、不开放插队
##   2) 场景判定：走完后**还有 AP** 才能悔棋；走完就结束回合则不能

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 悔棋（undo）===")
	_test_action()
	_run()


## ① 动作本身
func _test_action() -> void:
	var restored: Array = []
	var ap_set: Array = []
	var action: UndoMoveAction = UndoMoveAction.new(
		7, Vector2i(1, 1), Vector2i(4, 2), 2,
		func(id: int, from_cell: Vector2i, to_cell: Vector2i) -> void:
			restored.append([id, from_cell, to_cell]),
		func(id: int, value: int) -> void:
			ap_set.append([id, value]))
	_check("悔棋动作标签可读（%s）" % action.label(), action.label().contains("undo_move"))
	var context: InterruptContext = action.step()
	_check("执行后动作完成", action.is_finished())
	_check("撤销不开放插队点（context 为 null）", context == null)
	_check("调用了「放回原格」（%s）" % str(restored),
		restored.size() == 1 and restored[0][1] == Vector2i(1, 1))
	_check("调用了「还原 AP」（%s）" % str(ap_set), ap_set.size() == 1 and ap_set[0][1] == 2)

	# 没有注入回调时也不能崩
	var bare: UndoMoveAction = UndoMoveAction.new(1, Vector2i.ZERO, Vector2i.ONE, 1)
	bare.step()
	_check("没注入回调也能安全完成", bare.is_finished())


## ①.5 技能栏重建不能把悔棋按钮一起删掉（用户 2026-11-24 报「悔棋按钮没了」）
func _test_button_survives_rebuild(scene) -> void:
	_check("场景建出悔棋按钮", scene.undo_button != null)
	if scene.undo_button == null:
		return
	_check("悔棋按钮挂在技能栏里", scene.undo_button.is_inside_tree())
	# 切到另一个角色时授予技能集合会变 -> SkillBar 重建（真实路径）
	var fake: SkillCatalog.Entry = SkillCatalog.Entry.new()
	fake.id = &"__rebuild_probe__"
	fake.label = "重建探针"
	fake.implemented = true
	fake.granted = true
	fake.kind = &"heal"
	var granted: Array[SkillCatalog.Entry] = [fake]
	scene.skill_bar.build(granted)
	await process_frame
	await process_frame
	_check("重建之后悔棋按钮仍然存在（不是被 queue_free 带走）",
		is_instance_valid(scene.undo_button) and not scene.undo_button.is_queued_for_deletion())
	_check("重建之后悔棋按钮仍在技能栏里", scene.undo_button.is_inside_tree())
	_check("重建之后悔棋按钮可见", scene.undo_button.visible)
	var slots: int = 0
	for child: Node in scene.skill_bar.get_children():
		if child is SkillSlot and not child.is_queued_for_deletion():
			slots += 1
	_check("技能槽 = 通用 11 + 授予 1（实际 %d）" % slots, slots == 12)
	_check("悔棋按钮仍在末尾（顺序没被挤乱）",
		scene.skill_bar.get_children().back() == scene.undo_button)
	# 可用性刷新也要还能作用到它
	scene.hud.refresh_undo_button(false, "探针")
	_check("重建后悔棋按钮的置灰/说明仍可刷新",
		not scene.undo_button.is_available() and scene.undo_button.unavailable_reason() == "探针")


## ② 场景判定
func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	var scene: Node = packed.instantiate()
	scene.auto_advance = false
	scene.pacing_enabled = false   # 让点击->推进在一个调用内完成，断言才好写
	get_root().add_child(scene)
	await process_frame
	_check("场景建了悔棋按钮", scene.undo_button != null)
	_check("按钮尺寸是 50×50，与技能按钮一致（%s）" % str(scene.undo_button.custom_minimum_size),
		scene.undo_button.custom_minimum_size == Vector2(50, 50))
	_check("开局没有移动过 -> 不能悔棋", not scene.can_undo())

	# 悔棋按钮的存在性先验（技能栏重建会把它带走的老 bug）
	await _test_button_survives_rebuild(scene)

	# 推到玩家回合（手动推进，避免场景的推进循环插队）
	_advance_scene_to_player(scene)
	var actor: UnitState = scene.session.current_unit()
	_check("轮到我方单位（u%d）" % (actor.unit_id if actor != null else -1),
		actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		_finish()
		return

	# 走一步短距离：应留 AP -> 可以悔棋
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var ap_before: int = actor.get_ap()
	var one_ap_cells: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
	var dest: Vector2i = _nearest(one_ap_cells, from_cell)
	_check("找得到一个 1 AP 的可达格", dest != Vector2i(-1, -1))
	if dest == Vector2i(-1, -1):
		_finish()
		return
	scene._on_click(dest)
	_check("移动后位置变了（%s -> %s）" % [str(from_cell), str(dest)],
		scene.grid.get_cell_of(actor.unit_id) == dest)
	_check("短距离移动后还有 AP（AP=%d）" % actor.get_ap(), actor.get_ap() > 0)
	_check("走完后还有 AP -> 可以悔棋", scene.can_undo())
	_check("悔棋按钮此时可用（%s）" % scene.undo_button.unavailable_reason(),
		scene.undo_button.is_available())
	_check("悔棋按钮可用态 modulate 来自 BattleStyle 皮肤入口",
		scene.undo_button.modulate.is_equal_approx(BattleStyleClass.UNDO_AVAILABLE_MODULATE))

	# 悔棋 -> 回到原格 + AP 还原
	scene._try_undo()
	_check("悔棋后回到原格（%s）" % str(scene.grid.get_cell_of(actor.unit_id)),
		scene.grid.get_cell_of(actor.unit_id) == from_cell)
	_check("悔棋后 AP 还原为 %d（实际 %d）" % [ap_before, actor.get_ap()],
		actor.get_ap() == ap_before)
	_check("同一步不能连悔两次（记录已清）", not scene.can_undo())

	# 回归：悔棋后「刚走过的那一格」必须重新回到可移动范围（用户 2026-11-21 报的 bug）。
	# 根因：悔棋直接改 grid 而没同步 BattlePathfinder 的 AStar 固体缓存，
	# 那格仍被当成有人占着 -> 被排除在范围外。
	_check("悔棋后寻路器认为落点已空（不再 solid）",
		not scene.pathfinder.is_cell_solid(dest))
	_check("悔棋后「刚走过的那格」重新出现在可移动范围里",
		scene.board_view.has_range_cell(dest))
	var path_back: Array[Vector2i] = scene.pathfinder.find_path(from_cell, dest)
	_check("悔棋后还能重新走到那一格（路径非空，%d 步）" % path_back.size(),
		not path_back.is_empty())

	# 反例：冲刺走完全部 AP -> 自动结束回合 -> 不能悔棋
	var all_ap_cells: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ALL_AP)
	var dash_dest: Vector2i = _farthest(all_ap_cells, from_cell)
	_check("找得到一个冲刺格（%s）" % str(dash_dest), dash_dest != Vector2i(-1, -1))
	if dash_dest != Vector2i(-1, -1):
		scene._on_click(dash_dest)
		var after: UnitState = scene.session.current_unit()
		_check("冲刺后 AP 归零或已换人（AP=%d，当前 u%d）" % [
			actor.get_ap(), after.unit_id if after != null else -1],
			actor.get_ap() == 0 or after == null or after.unit_id != actor.unit_id)
		_check("走完就结束回合 -> 不能悔棋", not scene.can_undo())
		_check("按钮不可用且给了原因（%s）" % scene.undo_button.unavailable_reason(),
			not scene.undo_button.is_available() and not scene.undo_button.unavailable_reason().is_empty())
		_check("悔棋按钮置灰态 modulate 来自 BattleStyle 皮肤入口",
			scene.undo_button.modulate.is_equal_approx(BattleStyleClass.UNDO_UNAVAILABLE_MODULATE))
	_finish()


func _finish() -> void:
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _advance_scene_to_player(scene) -> void:
	for _i: int in 400:
		var unit: UnitState = scene.session.current_unit()
		if unit != null and unit.side == UnitState.Side.PLAYER:
			scene._begin_player_turn(unit)
			return
		var state: int = scene.session.advance()
		scene.session.drain_events()
		if state == BattleSession.State.BATTLE_OVER:
			return
		# 敌方回合：直接结束它，继续推进到我方
		if state == BattleSession.State.WAITING_INPUT:
			var current: UnitState = scene.session.current_unit()
			if current != null and current.side != UnitState.Side.PLAYER:
				scene.session.end_turn()


func _nearest(cells: Array[Vector2i], from_cell: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = 1 << 30
	for cell: Vector2i in cells:
		if cell == from_cell:
			continue
		var distance: int = absi(cell.x - from_cell.x) + absi(cell.y - from_cell.y)
		if distance < best_distance:
			best_distance = distance
			best = cell
	return best


func _farthest(cells: Array[Vector2i], from_cell: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = -1
	for cell: Vector2i in cells:
		var distance: int = absi(cell.x - from_cell.x) + absi(cell.y - from_cell.y)
		if distance > best_distance:
			best_distance = distance
			best = cell
	return best


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)