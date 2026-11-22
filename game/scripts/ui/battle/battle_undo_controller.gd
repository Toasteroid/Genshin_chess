class_name BattleUndoController
extends RefCounted
## 表现层：悔棋（UI-24 / R-49）—— 只保留**最近一步**，同时还原位置与 AP。
##
## 为什么单独一个模块（TECH-01）：规则很硬（走完还有 AP 才能悔、只能悔一步、必须走 MoveCommit
## 才能同步寻路缓存），而且它是「玩家意图的上下文」，不属于棋盘状态（棋盘所有者仍是 GridState）。
##
## 不做什么：不直接改 GridState（落格交给 MoveCommit.build_undo）、不 await 动画（只 await 宿主推进）。

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var pathfinder: BattlePathfinder = null
var player_source: PlayerActionSource = null
var hud: BattleHud = null
## 悔棋记录：只保留最近一步（位置 + AP），键：unit_id / from_cell / to_cell / ap_before
var record: Dictionary = {}


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_pathfinder: BattlePathfinder,
		p_player_source: PlayerActionSource, p_hud: BattleHud) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	pathfinder = p_pathfinder
	player_source = p_player_source
	hud = p_hud


## 记一步移动（AP 取移动前的值）。
func record_move(unit_id: int, from_cell: Vector2i, to_cell: Vector2i, ap_before: int) -> void:
	record = {
		"unit_id": unit_id,
		"from_cell": from_cell,
		"to_cell": to_cell,
		"ap_before": ap_before,
	}


func on_undo_pressed() -> void:
	try_undo()


func can_undo() -> bool:
	if record.is_empty() or session == null:
		return false
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return false
	if actor.unit_id != int(record["unit_id"]):
		return false   # 已经换人了（走完就结束回合的情况）
	if actor.get_ap() <= 0:
		return false   # 理论上不会再出现，留作双保险
	if grid.get_cell_of(actor.unit_id) != Vector2i(record["to_cell"]):
		return false   # 又走/动过，记录已失效
	return true


## 悔棋不可用的原因（给按钮提示与日志用）。


func undo_blocked_reason() -> String:
	if record.is_empty():
		return "还没有移动过"
	var actor: UnitState = session.current_unit()
	if actor == null:
		return "当前没有行动单位"
	if actor.unit_id != int(record["unit_id"]):
		return "那一步之后回合已结束"
	if actor.get_ap() <= 0:
		return "AP 已耗尽"
	if grid.get_cell_of(actor.unit_id) != Vector2i(record["to_cell"]):
		return "之后又行动过了"
	return ""


## 执行悔棋：放回原格 + 还原 AP，然后推进（视图会跟着走回去）。


func try_undo() -> void:
	if not can_undo():
		hud.set_hud("不能悔棋：%s" % undo_blocked_reason())
		print("[Innertest] 悔棋被拒：%s" % undo_blocked_reason())
		hud.refresh_undo_button(can_undo(), undo_blocked_reason())
		return
	var unit_id: int = int(record["unit_id"])
	var from_cell: Vector2i = record["from_cell"]
	var to_cell: Vector2i = record["to_cell"]
	var ap_before: int = int(record["ap_before"])
	var unit: UnitState = scenario.unit_by_id(unit_id)
	# 走 MoveCommit：落格与寻路拓扑同步只有那一个入口（否则悔棋后那格不可再走）
	var action: UndoMoveAction = MoveCommit.build_undo(
		unit, from_cell, to_cell, ap_before, grid, pathfinder)
	if action == null:
		hud.set_hud("悔棋失败：单位不在了")
		hud.refresh_undo_button(can_undo(), undo_blocked_reason())
		return
	record = {}
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("悔棋：u%d 退回 %s（AP 还原为 %d）" % [unit_id, str(from_cell), ap_before])
	print("[Innertest] 悔棋：u%d 退回 %s，AP=%d" % [unit_id, str(from_cell), ap_before])
	await host._advance_until_player_turn()
