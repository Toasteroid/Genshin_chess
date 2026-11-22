class_name AssistRetreatAction
extends BattleAction
## 逻辑层：协助撤退（UI-21 / R-17）。
##
## 规则（RULE §11.3）：
##   · 目标：**相邻 8 格内的倒地队友**；
##   · 消耗**全部剩余 AP 并结束回合**；
##   · 结果：目标**永久离场，但算存活、不算永久死亡** —— 走 `UnitState.evacuate()`。
##
## R-17（协助撤退）与 R-18（剧情强制撤退 `begin_retreat()`）的区别：
##   前者是队友把人救走（HP 归零、不再倒地、算存活）；
##   后者是剧情让敌人跑掉（保 HP、AP 清零）。两者都只是 `_is_retreating = true`。

var helper: UnitState
var target: UnitState
var helper_cell: Vector2i
var target_cell: Vector2i
var events: Array = []
var cost: ApEconomy.Cost

## 是否真的撤走了（被拒绝时为 false）
var evacuated: bool = false
## 被拒绝的原因：no_ap / no_unit / not_adjacent / target_not_downed / wrong_side
var rejected_reason: String = ""


func _init(
	p_helper: UnitState,
	p_target: UnitState,
	p_helper_cell: Vector2i,
	p_target_cell: Vector2i,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	helper = p_helper
	target = p_target
	helper_cell = p_helper_cell
	target_cell = p_target_cell
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.all_remaining()


func step() -> InterruptContext:
	if helper == null or target == null:
		_reject("no_unit")
		return null
	if target.side != helper.side:
		_reject("wrong_side")
		return null
	if not target.is_downed():
		_reject("target_not_downed")
		return null
	# 相邻 8 格（切比雪夫 <= 1）
	if not BoardMetrics.is_adjacent8(helper_cell, target_cell):
		_reject("not_adjacent")
		return null
	# 先校验后扣减（AGENTS.md §3.4）
	if not ApEconomy.can_purchase(helper.get_ap(), cost):
		_reject("no_ap")
		return null

	helper.spend_ap(cost)
	target.evacuate()
	evacuated = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.UNIT_EVACUATED, target.unit_id, helper.unit_id, 0.0, "assist_retreat"))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, helper.unit_id, target.unit_id, 0.0, "assist_retreat"))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, helper.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		helper.unit_id if helper != null else -1, -1, 0.0, "rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return helper.unit_id if helper != null else -1


func interrupt_motive() -> float:
	if helper == null:
		return 0.0
	return helper.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "assist_retreat(u%d -> u%d)" % [
		helper.unit_id if helper != null else -1,
		target.unit_id if target != null else -1]
