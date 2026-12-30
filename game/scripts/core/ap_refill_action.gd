class_name ApRefillAction
extends BattleAction
## 车尔尼【大喘气】：AP 恰等于 require_ap（1）时发动，立刻把自身 AP 回满到 refill_to（2）。
## 0 AP、不结束自身回合；每 2 回合一次由技能 CD 负责（外部 set_skill_cd）。
## 事件：ACTION_PERFORMED(unit=施放者, other=-1, amount=回满后的 AP, "ap_refill", [], skill_id)。

var caster: UnitState
var require_ap: int = 1
var refill_to: int = 2
var events: Array = []
var rejected_reason: String = ""
var refilled: bool = false


func _init(p_caster: UnitState, p_require_ap: int = 1, p_refill_to: int = 2,
		p_events: Array = [], p_skill_id: StringName = &"") -> void:
	caster = p_caster
	require_ap = p_require_ap
	refill_to = p_refill_to
	events = p_events
	skill_id = p_skill_id


func step() -> InterruptContext:
	if caster == null:
		_reject("no_caster")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if caster.get_ap() != require_ap:
		_reject("ap_not_matching")
		return null
	caster.set_ap(refill_to)
	refilled = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(refill_to),
		"ap_refill", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("ApRefillAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "ap_refill(u%d)" % (caster.unit_id if caster != null else -1)
