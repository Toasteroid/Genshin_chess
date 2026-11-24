class_name PlayerActionSource
extends BattleActionSource
## 玩家行动来源：界面层把玩家意图压进来，本类只负责「交出去」。
##
## 阶段说明（UI-01）：
##   本任务只把**插口**立起来，还没有玩家 UI 可等。因此 `submit_next()` 在
##   「没有待提交意图」时**直接返回 false**，由 BattleFlow 结束当前单位回合 ——
##   这样在没有 UI 的情况下也不会把推进循环卡死。
##   UI-03/UI-06 接线后，界面层调用 `push_action()`；若要「挂起等玩家」，
##   再在那一层用 await（A-05 允许表现层 await），**不要**让本类自己去猜 UI 存在。
##
## 本类不持有战斗状态、不判断规则、不碰 session 以外的任何对象。

## 已排队但尚未交给 session 的行动（同一时刻只允许一个）
var _pending: BattleAction = null
## 玩家是否点了「结束回合 / 放弃剩余 AP」
var _end_requested: bool = false
## 这个结束请求是**替哪个单位**点的（-1 = 不限定）。
## 为什么要记：过渡动画期间点的请求不能作废（否则「点了没反应」），
## 但也**绝不能**跑去结束下一个单位的回合（否则双击吃掉队友回合）。
var _end_request_unit_id: int = -1


## 界面层提交一个玩家意图。
func push_action(action: BattleAction) -> void:
	if action == null:
		return
	_pending = action


## 界面层请求结束回合。`unit_id` = 点的时候轮到谁（推荐传）。
func request_end_turn(unit_id: int = -1) -> void:
	_end_requested = true
	_end_request_unit_id = unit_id


func has_pending_action() -> bool:
	return _pending != null


func is_end_requested() -> bool:
	return _end_requested


## 这个结束请求是否属于 `unit_id`（未绑定的老请求视为通用）。
func end_requested_for(unit_id: int) -> bool:
	return _end_requested and (_end_request_unit_id < 0 or _end_request_unit_id == unit_id)


## 丢弃一个已经过期的结束请求（点的时候是别的单位）。
func clear_end_request() -> void:
	_end_requested = false
	_end_request_unit_id = -1


func submit_next(
	session: BattleSession,
	_scenario: BattleScenario,
	_pathfinder: BattlePathfinder
) -> bool:
	if _end_requested:
		_end_requested = false
		_end_request_unit_id = -1
		# 结束回合 = 放弃已排队的意图。**必须一起清掉**：
		# 否则这一发会躺到下一个单位身上被执行（2026-11-24 实测到的脏状态）。
		_pending = null
		return false            # 由 BattleFlow 调 end_turn
	if _pending == null:
		return false            # 没有玩家意图：本轮让出（避免无 UI 时死锁）
	var action: BattleAction = _pending
	_pending = null
	return session.submit(action)


func label() -> String:
	return "player"
