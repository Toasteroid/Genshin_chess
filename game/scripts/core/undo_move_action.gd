class_name UndoMoveAction
extends BattleAction
## 逻辑层：撤销「刚走完的那一步移动」——把人放回原格、把 AP 还原。
##
## 规则（用户 2026-11-21 确认）：
##   · 只有**走完之后这个单位还有 AP**（也就是回合没结束）才允许悔棋；
##   · 走完就耗尽 AP（`UnitTurnAction` 会立刻自动结束该单位回合）时不允许悔棋。
## 这条判定由表现层用 `session.current_unit()` 与 `get_ap()` 判断，本类只负责「执行撤销」。
##
## 为什么做成 Action 而不是直接改状态：
##   · 棋盘移动必须经过行动栈，这样事件/插入点/撤销都还在同一条通道上（A-17 状态所有者）；
##   · 表现层的推进循环每次 `advance()` 后都会 `_sync_unit_positions()`，
##     所以视图会自动跟着「走回去」，不需要额外发事件。

var unit_id: int = -1
var from_cell: Vector2i = Vector2i(-1, -1)
var to_cell: Vector2i = Vector2i(-1, -1)
## 移动前的 AP，撤销时原样还原
var ap_before: int = 0

var _on_restore: Callable
var _restore_ap: Callable
## 通用事务回滚回调：在位置/AP 还原后，把整份战斗状态快照写回（BattleTransaction.restore）。
var _restore_state: Callable


## on_restore(unit_id, from_cell, to_cell)：由调用方把单位放回原格（通常直接调 GridState）。
## restore_ap(unit_id, value)：由调用方把 AP 设回原值（通常调 UnitState.set_ap）。
## restore_state()：可选；通用事务快照整体回滚（不在本类里逐项列副作用）。
func _init(
	p_unit_id: int,
	p_from_cell: Vector2i,
	p_to_cell: Vector2i,
	p_ap_before: int,
	p_on_restore: Callable = Callable(),
	p_restore_ap: Callable = Callable(),
	p_restore_state: Callable = Callable()
) -> void:
	unit_id = p_unit_id
	from_cell = p_from_cell
	to_cell = p_to_cell
	ap_before = p_ap_before
	_on_restore = p_on_restore
	_restore_ap = p_restore_ap
	_restore_state = p_restore_state


func step() -> InterruptContext:
	if _on_restore.is_valid():
		_on_restore.call(unit_id, from_cell, to_cell)
	if _restore_ap.is_valid():
		_restore_ap.call(unit_id, ap_before)
	if _restore_state.is_valid():
		_restore_state.call()
	complete()
	return null   # 撤销不开放插队点：它不该被监视射击之类的反应打断


func label() -> String:
	return "undo_move(u%d %s -> %s, ap=%d)" % [unit_id, str(to_cell), str(from_cell), ap_before]
