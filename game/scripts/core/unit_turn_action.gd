class_name UnitTurnAction
extends BattleAction
## 逻辑层：一个单位回合的「主体」阶段——等待玩家/AI 提交行动。
##
## B 方案的关键：本动作**自己不会完成**，它 needs_external_input() 为 true，
## BattleDirector 因此会暂停推进，把控制权交回 BattleSession。
## 玩家/AI 每提交一个行动，就被压到这个动作之上；行动跑完后回到这里再判断一次：
##   AP 归零 / 单位倒下 / 被请求结束回合 -> 本动作完成
##
## 这里没有任何 await；「等玩家」是编排层的事。


var unit: UnitState
var _end_requested: bool = false


func _init(p_unit: UnitState) -> void:
	unit = p_unit


func needs_external_input() -> bool:
	if is_finished():
		return false
	if _end_requested:
		return false
	# 已经无法行动时不该继续阻塞，否则会卡住「自动结束回合」的判定
	if not unit.is_active():
		return false
	# R-10：连击欠下的那一枪**不结束回合**（AP 已经为 0，但还能再打一发）
	if unit.get_ap() <= 0 and not unit.has_combo_shot():
		return false
	return true


func step() -> InterruptContext:
	if _end_requested:
		# 玩家放弃剩余 AP（含放弃连击欠账）
		unit.clear_combo_shots()
		complete()
		return null

	# 单位失去行动能力（倒下 / 撤退 / 死亡）：欠账一并作废
	if not unit.is_active():
		unit.clear_combo_shots()
		complete()
		return null

	# AP 耗尽 -> 自动结束回合（已确认规则）；但 R-10 的连击欠账没清之前不结束
	if unit.get_ap() <= 0 and not unit.has_combo_shot():
		complete()
		return null

	# 继续等外部输入
	return null


## 玩家点了「结束回合 / 放弃剩余 AP」。
func request_end_turn() -> void:
	_end_requested = true


func label() -> String:
	return "unit_turn(u%d, ap=%d)" % [unit.unit_id, unit.get_ap()]
