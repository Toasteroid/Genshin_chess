class_name HediffSelfAction
extends BattleAction
## 给自己挂一个 Hediff（代表技能：阿廖莎【精确瞄准·I】等）。
## 只负责：校验 → 扣 AP → unit.apply_hediff → 事件。数值全在 HediffDefinition 里。

var unit: UnitState
var definition: HediffDefinition
var cost: ApEconomy.Cost
var events: Array = []
var applied: bool = false
var rejected_reason: String = ""
var skill_id: StringName = &""
var cooldown: int = 0


func _init(
	p_unit: UnitState,
	p_definition: HediffDefinition,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	unit = p_unit
	definition = p_definition
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.free_action()


func step() -> InterruptContext:
	if unit == null or definition == null:
		_reject("no_hediff")
		return null
	if not unit.is_active():
		_reject("not_active")
		return null
	if not ApEconomy.can_purchase(unit.get_ap(), cost):
		_reject("no_ap")
		return null
	unit.spend_ap(cost)
	unit.apply_hediff(definition)
	if not skill_id.is_empty():
		unit.set_skill_cd(skill_id, cooldown)
	applied = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, float(definition.duration_turns),
		"hediff:" + definition.id
	))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id if unit != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func label() -> String:
	return "hediff_self(%s)" % (definition.id if definition != null else "-")
