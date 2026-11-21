class_name BattleActionSource
extends RefCounted
## 表现层的「行动来源」插口（UI-01）。
##
## 为什么需要它：
##   原先 `BattleFlow` 里硬编码了 `AiDriver`，玩家接管时就得改推进循环本身。
##   现在循环只认这个接口 —— AI 与玩家都是它的实现，换驱动不改循环（A-05 / A-22）。
##
## 契约（只有一条）：
##   submit_next() 返回 **true** 表示「已经往栈里压了一个行动」；
##   返回 **false** 表示「这一回合没有行动可提交」，由 BattleFlow 调 session.end_turn()。
##
## 本类不持有任何战斗状态，也不推进循环。

## 一次只提交一个行动。返回 false 时调用方负责结束当前单位回合。
func submit_next(
	_session: BattleSession,
	_scenario: BattleScenario,
	_pathfinder: BattlePathfinder
) -> bool:
	push_error("BattleActionSource.submit_next 未实现（子类必须覆写）")
	return false


## 供日志/调试区分来源类型。
func label() -> String:
	return "base"
