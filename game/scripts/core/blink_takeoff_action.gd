class_name BlinkTakeoffAction
extends BattleAction
## 西蒙【翔闪】：起飞（持续无限）+ 挂【翔闪】Hediff（远程最终命中×0.8；受击 50% 免伤并瞬移 1~4 格）。
## 0 AP、不结束自身回合；CD 9 由技能层写入。
## 事件：ACTION_PERFORMED(unit=施放者, other=-1, 0, "takeoff", [], skill_id)。

var caster: UnitState
var hediff_definition: HediffDefinition
var events: Array = []
var rejected_reason: String = ""
var took_off: bool = false


func _init(p_caster: UnitState, p_hediff: HediffDefinition = null,
		p_events: Array = [], p_skill_id: StringName = &"") -> void:
	caster = p_caster
	hediff_definition = p_hediff
	events = p_events
	skill_id = p_skill_id


func step() -> InterruptContext:
	if caster == null or hediff_definition == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if caster.is_flying():
		_reject("already_flying")
		return null
	caster.set_flying(-1)
	caster.apply_hediff(hediff_definition)
	took_off = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, 0.0,
		"takeoff", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("BlinkTakeoffAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "blink_takeoff(u%d)" % (caster.unit_id if caster != null else -1)
