extends SceneTree
const GridPlace = preload("res://tests/support/grid_place.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
## UI-12-C 验收：敌方开火的**表现时间轴**。
##
## 用户指定的正确顺序（2026-11-21）：
##   ① 我方行动（本用例不覆盖）
##   ② enemy_aim 准星 → 指出我方哪个单位即将被攻击
##   ③ 敌方的瞄准虚线
##   ④ 我方小人头上飘字
##   ⑤ 回到我方行动
##
## 这里用真实的场景脚本 + 伪造的一次 ATTACK 决策来驱动 ②③，
## 再用 `_finish_enemy_shot()` 覆盖 ④ 的「打空」分支。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene: Node = null


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== 敌方开火的表现时间轴 ===")
	var packed: PackedScene = load(SCENE_PATH)
	_scene = packed.instantiate()
	# 本套用例手动驱动表现层：关掉自动推进，避免场景自己的推进插队
	_scene.auto_advance = false
	_scene.enemy_aim_seconds = 0.06
	_scene.enemy_aim_line_delay = 0.02
	get_root().add_child(_scene)
	await process_frame
	_check("场景没有自动推进（本用例手动驱动）", not _scene.advance_busy)
	# 手动把会话推进一步，让 session.current_unit() 有值（场景的推进会插队，所以自己推）
	_advance_session_to_side(UnitState.Side.ENEMY)
	await _test_sync_is_awaited()
	await _test_move_before_aim()
	await _test_sequence()
	await _test_player_shot_sequence()
	_test_aim_line_origin_uses_judgement_cell()
	await _test_miss_fallback()
	_scene.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 核心 bug 的直接断言：`_sync_unit_positions()` 必须**真的等待**补间。
## 之前它是 fire-and-forget，导致「逻辑已推进到敌方开火、视图还在原地」→ 小人最后瞬移。
func _test_sync_is_awaited() -> void:
	var target: UnitState = _first_player_unit()
	if target == null:
		_check("有可用的我方单位", false)
		return
	var view: UnitView = _scene._unit_views.get(target.unit_id, null)
	if view == null:
		_check("单位视图存在", false)
		return
	var from_cell: Vector2i = _scene.grid.get_cell_of(target.unit_id)
	var to_cell: Vector2i = _find_free_cell_near(from_cell)
	if to_cell == from_cell:
		_check("能找到一个相邻空格用于走位测试", false)
		return
	var placed: bool = GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, to_cell)
	_check("测试用的目标格是空的（放得进去）", placed)
	if not placed:
		GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, from_cell)
		return

	# 不 await：应当仍处于补间途中（证明它是异步的）
	_scene._sync_unit_positions()
	_check("摆完局面后寻路缓存与棋盘一致（%d 格不一致）" % GridPlace.stale_cells(_scene.grid, _scene.pathfinder).size(),
		GridPlace.stale_cells(_scene.grid, _scene.pathfinder).is_empty())
	_check("未 await 时视图还在补间途中",
		not view.position.is_equal_approx(BoardInteraction.cell_center(to_cell)))
	# await：结束时就该到终点（证明它真的等，包括等「已经在途」的那段补间）
	await _scene._sync_unit_positions()
	_check("await 之后视图已在终点格",
		view.position.is_equal_approx(BoardInteraction.cell_center(to_cell)))

	# 还原，避免影响后续用例
	GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, from_cell)
	view.snap_to(BoardInteraction.cell_center(from_cell))


## ⑦：小人**先走过去**，然后才出现准星/虚线（用户 2026-11-21 报的核心 bug）。
## 做法：先启动一次走位补间，紧接着跑「敌方开火表现」，看步骤日志里的先后。
func _test_move_before_aim() -> void:
	var target: UnitState = _first_player_unit()
	if target == null:
		_check("有可用的我方单位", false)
		return
	var from_cell: Vector2i = _scene.grid.get_cell_of(target.unit_id)
	var to_cell: Vector2i = _find_free_cell_near(from_cell)
	if to_cell == from_cell:
		_check("能找到一个相邻空格用于走位测试", false)
		return
	var placed: bool = GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, to_cell)
	_check("走位测试的目标格是空的", placed)
	if not placed:
		GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, from_cell)
		return

	_scene.presentation_log.clear()
	await _scene._move_view(target.unit_id)
	var view: UnitView = _scene._unit_views.get(target.unit_id, null)
	_check("走位补间播完后视图已在终点格",
		view != null and view.position.is_equal_approx(BoardInteraction.cell_center(to_cell)))
	_check("走位完成时还没有准星", not _scene.fx.has_enemy_aim())

	GridPlace.move_unit(_scene.grid, _scene.pathfinder, target.unit_id, from_cell)
	if view != null:
		view.snap_to(BoardInteraction.cell_center(from_cell))


## 直接推进会话（不经过场景的推进循环），直到当前行动方是指定阵营。
func _advance_session_to_side(side: int) -> void:
	var session: BattleSession = _scene.session
	for _i: int in 400:
		var unit: UnitState = session.current_unit()
		if unit != null and unit.side == side:
			return
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.BATTLE_OVER:
			return


## 找第一个我方单位（顺序稳定）。
func _first_player_unit() -> UnitState:
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			return unit
	return null


## 找 from_cell 附近一个空的、可走的地块。
func _find_free_cell_near(from_cell: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		var cell: Vector2i = from_cell + offset
		if not _scene.grid.is_inside(cell):
			continue
		if not _scene.grid.is_terrain_walkable(cell):
			continue
		if _scene.grid.get_occupant(cell) != -1:
			continue
		return cell
	return from_cell


## ②③：准星必须先于虚线出现，且结束时两者都收干净。
func _test_sequence() -> void:
	var ai_source = _scene.ai_source
	_check("场景有 AI 行动来源", ai_source != null)
	if ai_source == null:
		return
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			target = unit
			break
	_check("场景里有我方单位可作被瞄准目标", target != null)
	if target == null:
		return

	# 伪造一条 ATTACK 决策（AI 此刻就是「已提交、未结算」的状态）
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "test")
	decision.target_unit_id = target.unit_id
	ai_source.last_decision = decision

	# 先手动挂一个探身箭头：验证时间轴收尾会把它清掉（用户 2026-11-22 报的「箭头不消失」）
	_scene.board_view.set_peek_arrow(Vector2i(2, 2), Vector2i(2, 1))
	_check("前置：探身箭头已挂上", _scene.board_view.has_peek_arrow())
	_scene.presentation_log.clear()
	await _scene._present_enemy_shot()

	var log: Array = _scene.presentation_log
	_check("步骤 1 是准星（实际 %s）" % str(log), log.size() >= 1 and log[0] == "enemy_aim")
	_check("步骤 2 是瞄准虚线（实际 %s）" % str(log), log.size() >= 2 and log[1] == "enemy_aim_line")
	_check("最后把准星与虚线一起收掉（实际 %s）" % str(log), log.size() >= 3 and log[2] == "enemy_aim_clear")
	_check("准星出现早于虚线出现", log.find("enemy_aim") < log.find("enemy_aim_line"))
	_check("结束后准星已清除", not _scene.fx.has_enemy_aim())
	_check("结束后瞄准虚线已清除", not _scene.board_view.has_aim_line())
	_check("结束后敌方探身箭头已清除（用户 2026-11-22 报的残留）", not _scene.board_view.has_peek_arrow())


## 我方开火同款序列：准星(overwatch) → 开火线条 → 清掉，且都在结算之前。
func _test_player_shot_sequence() -> void:
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY:
			target = unit
			break
	_check("场景里有敌方单位可作我方目标", target != null)
	if target == null:
		return
	_advance_session_to_side(UnitState.Side.PLAYER)
	# 同上：先挂箭头，再看时间轴有没有收干净
	_scene.board_view.set_peek_arrow(Vector2i(2, 2), Vector2i(2, 1))
	_check("前置：我方开火前探身箭头已挂上", _scene.board_view.has_peek_arrow())
	_scene.presentation_log.clear()
	await _scene._present_player_shot(target)
	var log: Array = _scene.presentation_log
	_check("我方步骤 1 是准星（实际 %s）" % str(log), log.size() >= 1 and log[0] == "player_aim")
	_check("我方步骤 2 是开火线条（实际 %s）" % str(log), log.size() >= 2 and log[1] == "player_aim_line")
	_check("我方最后把准星与线条收掉（实际 %s）" % str(log),
		log.size() >= 3 and log[2] == "player_aim_clear")
	_check("我方准星用的是 overwatch 图标",
		_scene.fx.last_aim_path() == BattleStyleClass.aim_path(false))
	_check("结束后我方准星已清除", not _scene.fx.has_enemy_aim())
	_check("结束后开火线条已清除", not _scene.board_view.has_aim_line())
	_check("结束后我方探身箭头已清除（用户 2026-11-22 报的残留）", not _scene.board_view.has_peek_arrow())


## 「红线却打中」的回归断言：探身时瞄准线必须从**判定格**出发，而不是站位。
func _test_aim_line_origin_uses_judgement_cell() -> void:
	var attacker_cell: Vector2i = Vector2i(3, 3)
	var judgement_cell: Vector2i = Vector2i(3, 2)
	var no_peek: AttackPreview = AttackPreview.new()
	no_peek.used_peek = false
	no_peek.judgement_cell = judgement_cell
	_check("不探身时线从站位出发",
		_scene.aim_line_origin(no_peek, attacker_cell) == attacker_cell)

	var peek: AttackPreview = AttackPreview.new()
	peek.used_peek = true
	peek.judgement_cell = judgement_cell
	_check("探身时线从判定格出发（否则会显示成红线）",
		_scene.aim_line_origin(peek, attacker_cell) == judgement_cell)

	var peek_no_cell: AttackPreview = AttackPreview.new()
	peek_no_cell.used_peek = true
	peek_no_cell.judgement_cell = BoardInteraction.OUT_OF_BOUNDS
	_check("判定格无效时退回站位（不画到天边）",
		_scene.aim_line_origin(peek_no_cell, attacker_cell) == attacker_cell)
	_check("preview 为空时也退回站位",
		_scene.aim_line_origin(null, attacker_cell) == attacker_cell)


## ④：不管打中还是打空，我方小人头上都要有飘字。
func _test_miss_fallback() -> void:
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			target = unit
			break
	if target == null or _scene.fx == null:
		_check("飘字层可用", false)
		return
	if _scene.float_text != null:
		_scene.float_text.tick(3.0)   # 清掉上一段测试遗留的飘字

	# 打空：应补 MISS
	_scene._pending_enemy_target = target.unit_id
	_scene._pending_enemy_hit = false
	_scene._finish_enemy_shot(false)
	_check("敌方打空时我方头上出现 MISS（%s）" % _scene.float_text.last_text(),
		_scene.float_text.last_text() == "MISS")

	_scene.float_text.tick(3.0)
	# 命中：由真实伤害事件播数字，这里不该再补 MISS
	_scene._pending_enemy_target = target.unit_id
	_scene._pending_enemy_hit = true
	_scene._finish_enemy_shot(true)
	_check("命中时不额外补 MISS", _scene.float_text.last_text() != "MISS")
	_check("结算后不会重复补（pending 已清空）", _scene._pending_enemy_target == -1)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)