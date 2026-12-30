class_name HediffAlliesAction
extends BattleAction
## 给「N 名友方单位」挂同一个 Hediff（代表技能：政委【教条】/ 工程兵【信息支援】）。
## 只负责：校验 → 扣 AP → 逐个 apply_hediff → 事件。数值全在 HediffDefinition 里。
## 与 HediffSelfAction 同族（同一条 AP 校验 / CD 写法），区别只是目标是一组单位。

var unit: UnitState
var targets: Array = []
var definition: HediffDefinition
var cost: ApEconomy.Cost
var events: Array = []
var applied: bool = false
var rejected_reason: String = ""
var cooldown: int = 0


func _init(
	p_unit: UnitState,
	p_targets: Array,
	p_definition: HediffDefinition,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	unit = p_unit
	targets = p_targets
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
	var applied_count: int = 0
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		target.apply_hediff(definition)
		applied_count += 1
	if applied_count == 0:
		_reject("no_target")
		return null
	if not skill_id.is_empty():
		unit.set_skill_cd(skill_id, cooldown)
	applied = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, float(applied_count),
		"hediff:" + definition.id
	))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("[技能] %s 被拒：%s" % [str(skill_id), reason])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id if unit != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func label() -> String:
	return "hediff_allies(%s)" % (definition.id if definition != null else "-")
