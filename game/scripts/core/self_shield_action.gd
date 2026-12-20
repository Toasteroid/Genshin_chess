class_name SelfShieldAction
extends BattleAction
## 通用自身护盾技能（异变者【龟裂皮肤】）：AP/次数/CD 由技能数据给；
## 护盾只经 UnitState.apply_skill_shield（受技能盾上限约束）。

var unit: UnitState
var amount: float = 0.0
var cost: ApEconomy.Cost
var events: Array = []
var cooldown: int = 0
var gained: float = 0.0
var rejected_reason: String = ""


func _init(
	p_unit: UnitState,
	p_amount: float,
	p_cost: ApEconomy.Cost = null,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0
) -> void:
	unit = p_unit
	amount = p_amount
	cost = p_cost if p_cost != null else ApEconomy.free_action()
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if unit == null or amount <= 0.0:
		_reject("no_context")
		return null
	if not unit.is_active():
		_reject("not_active")
		return null
	if not ApEconomy.can_purchase(unit.get_ap(), cost):
		_reject("no_ap")
		return null
	unit.spend_ap(cost)
	var before: float = unit.get_shield()
	var after: float = unit.apply_skill_shield(amount)
	gained = after - before
	if not skill_id.is_empty():
		unit.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, gained,
		"shield_gain", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("SelfShieldAction rejected: %s（unit=%s）" % [reason, str(unit)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id if unit != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func label() -> String:
	return "self_shield(%.1f)" % amount
