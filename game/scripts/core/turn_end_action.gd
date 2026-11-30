class_name TurnEndAction
extends BattleAction
## 逻辑层：一个单位回合的「结束」阶段。
##
## 原子步拆两步：
##   step 1 —— 开 TURN_END 插入点（让反应技能响应「某人回合结束」）
##   step 2 —— 清 AP、清监视、把该单位移出本大回合行动轴


var unit: UnitState
var turn_manager: TurnManager
var events: Array

var _opened: bool = false


func _init(p_unit: UnitState, p_turn_manager: TurnManager, p_events: Array) -> void:
	unit = p_unit
	turn_manager = p_turn_manager
	events = p_events


func step() -> InterruptContext:
	if not _opened:
		_opened = true
		return InterruptContext.make(InterruptContext.Point.TURN_END, unit.unit_id)

	if turn_manager != null:
		if not turn_manager.is_pending_wait():
			turn_manager.note_turn_ended(unit)
		turn_manager.end_turn()
	if events != null:
		events.append(BattleEvent.make(BattleEvent.Kind.TURN_END, unit.unit_id))
	complete()
	return null


func interrupt_unit_id() -> int:
	return unit.unit_id


func interrupt_motive() -> float:
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "turn_end(u%d)" % unit.unit_id
