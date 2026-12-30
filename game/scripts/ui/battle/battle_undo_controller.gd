class_name BattleUndoController
extends RefCounted
## 表现层：悔棋（UI-24 / R-49）—— 只保留**最近一步**，并以底层通用事务快照回滚整份战斗状态
## （位置/AP 以及这一步触发的所有状态变化：显形、Hediff、伤害、弹药、反应消耗等），
## 不在本类里维护"移动会触发什么"的清单。

const BattleTransactionClass = preload("res://scripts/core/battle_transaction.gd")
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
## 悔棋记录：只保留最近一步（位置 + AP + 通用状态事务快照）
var record: Dictionary = {}
## 最近一次事务回滚报告（removed_unit_ids 等；表现层刷新用）
var _last_restore_report: Dictionary = {}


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
	# 捕获**移动前**的完整战斗状态快照（通用事务回滚；不按触发源列清单）。
	var wave_director: Variant = host.get("wave_director") if host != null else null
	var wave_spawner: Variant = host.get("wave_spawner") if host != null else null
	var snapshot: Dictionary = BattleTransactionClass.capture(
		scenario, session, wave_director, wave_spawner)
	record = {
		"unit_id": unit_id,
		"from_cell": from_cell,
		"to_cell": to_cell,
		"ap_before": ap_before,
		"snapshot": snapshot,
	}


func on_undo_pressed() -> void:
	try_undo()


## 清空悔棋记录（剧本传送等整场位移后调用：旧快照的格位/单位状态已失效，不能跨传送悔棋）。
func clear() -> void:
	record = {}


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
	var snapshot_data: Dictionary = record.get("snapshot", {}) as Dictionary
	# 通用事务回滚：任何由这一步移动引起的状态变化都随快照返还（含显形/Hediff/伤害/弹药/反应消耗等）。
	var restore_state: Callable = func() -> void:
		var wave_director: Variant = host.get("wave_director") if host != null else null
		var wave_spawner: Variant = host.get("wave_spawner") if host != null else null
		_last_restore_report = BattleTransactionClass.restore(
			snapshot_data, scenario, session, pathfinder, wave_director, wave_spawner)
		if not (_last_restore_report.get("errors", []) as Array).is_empty():
			push_warning("BattleUndo: 事务回滚有错误：%s" % str(_last_restore_report.get("errors", [])))
	# 走 MoveCommit：落格与寻路拓扑同步只有那一个入口（否则悔棋后那格不可再走）
	var action: UndoMoveAction = MoveCommit.build_undo(
		unit, from_cell, to_cell, ap_before, grid, pathfinder, restore_state)
	if action == null:
		hud.set_hud("悔棋失败：单位不在了")
		hud.refresh_undo_button(can_undo(), undo_blocked_reason())
		return
	record = {}
	_last_restore_report = {}
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("悔棋：u%d 退回 %s（AP 还原为 %d）" % [unit_id, str(from_cell), ap_before])
	print("[Innertest] 悔棋：u%d 退回 %s，AP=%d" % [unit_id, str(from_cell), ap_before])
	await host._advance_until_player_turn()
	var removed_ids: Array = _last_restore_report.get("removed_unit_ids", []) as Array
	if host != null and host.has_method("_refresh_after_transaction_restore"):
		await host._refresh_after_transaction_restore(removed_ids)
