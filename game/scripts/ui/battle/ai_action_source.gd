class_name AiActionSource
extends BattleActionSource
## AI 行动来源：把 `core/ai/AiDriver` 包成「行动来源」插口。
##
## 行为与 UI-01 之前的 BattleFlow 完全一致：
##   · AI 提交成功 → true
##   · AI 决定结束回合（END_TURN）或什么都没提交 → false（BattleFlow 负责 end_turn）
##
## 本类只是适配器，**不含任何决策逻辑**（A-22：AI 只产出行动）。

var driver: AiDriver = null
## 便于观察/断言：上一次的决策（AI 的 END_TURN 会被映射成 false）
var last_decision: AiDecision = null


func _init(p_driver: AiDriver = null) -> void:
	driver = p_driver


func submit_next(
	session: BattleSession,
	scenario: BattleScenario,
	pathfinder: BattlePathfinder
) -> bool:
	if driver == null:
		return false
	last_decision = driver.submit_one(session, scenario, pathfinder)
	if last_decision != null and last_decision.kind == AiDecision.Kind.END_TURN:
		return false
	return driver.last_submitted


func label() -> String:
	return "ai"
