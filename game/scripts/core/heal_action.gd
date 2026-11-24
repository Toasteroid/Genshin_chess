class_name HealAction
extends BattleAction
## 逻辑层：一次治疗（T-108「使用绷带」，+2HP / 一场一次 / 1 AP 不结束回合）。
##
## 三条纪律：
##   ① AP 先校验后扣（AGENTS §3.4）—— 付不出就整个作废，且**不消耗使用次数**；
##   ② 治疗量 / 次数 / AP 全部来自装备数据（A-04：不按技能名写死）；
##   ③ 状态只经所有者：`UnitState.heal()` / `consume_skill_use()`，本类不碰字段。
##
## 本类不认识 UI、不 await；治疗事件通过 `events` 交给表现层。

var healer: UnitState
var target: UnitState
var amount: int = 0
var skill_id: StringName = &""
var cost: ApEconomy.Cost = null
var events: Array
var healed_amount: int = 0
var _done: bool = false


func _init(
	p_healer: UnitState,
	p_target: UnitState,
	p_amount: int,
	p_skill_id: StringName,
	p_cost: ApEconomy.Cost,
	p_events: Array = []
) -> void:
	healer = p_healer
	target = p_target
	amount = p_amount
	skill_id = p_skill_id
	cost = p_cost if p_cost != null else ApEconomy.minor_action_cost()
	events = p_events


func step() -> InterruptContext:
	if _done:
		return null
	_done = true
	var reason: String = reject_reason()
	if not reason.is_empty():
		_emit_reject(reason)
		complete()
		return null
	healer.spend_ap(cost)
	healer.consume_skill_use(skill_id)
	healed_amount = target.heal(amount)
	if events != null:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, healer.unit_id, target.unit_id, 0.0, "skill:" + str(skill_id)))
		if healed_amount > 0:
			events.append(BattleEvent.make(
				BattleEvent.Kind.HEALED, healer.unit_id, target.unit_id, float(healed_amount), "heal"))
	complete()
	return InterruptContext.make(
		InterruptContext.Point.ACTION_END, healer.unit_id, Vector2i(-1, -1), Vector2i(-1, -1), target.unit_id)


## 为空表示可以执行；否则是**可读的中文原因**（技能栏置灰与拒绝日志共用同一套判定）。
func reject_reason() -> String:
	if healer == null or target == null:
		return "no_target"
	if not healer.is_active():
		return "healer_inactive"
	if not target.is_active():
		return "target_inactive"
	if target.side != healer.side:
		return "target_not_ally"
	if target.get_hp() >= target.get_max_hp():
		return "target_full_hp"
	if amount <= 0:
		return "no_amount"
	if healer.skill_uses_left(skill_id) == 0:
		return "no_uses_left"
	if not ApEconomy.can_purchase(healer.get_ap(), cost):
		return "no_ap"
	return ""


func _emit_reject(reason: String) -> void:
	if events == null:
		return
	events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED,
			healer.unit_id if healer != null else -1,
			-1, 0.0, "rejected:" + reason))


func interrupt_unit_id() -> int:
	return healer.unit_id if healer != null else -1


func interrupt_motive() -> float:
	if healer == null:
		return 0.0
	return healer.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "heal(u%d->u%d via %s)" % [
		healer.unit_id if healer != null else -1,
		target.unit_id if target != null else -1,
		str(skill_id)]
