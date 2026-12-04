class_name HighGroundAction
extends BattleAction
## 阿廖莎【居高临下】：立刻进入飞行状态，三次开火后落地。AP 0，不结束回合。

var caster: UnitState
var shots: int = 0
var events: Array = []
var cost: ApEconomy.Cost
var rejected_reason: String = ""
var takeoff_hediff: HediffDefinition = null


func _init(p_caster: UnitState, p_events: Array = [], p_shots: int = 0,
		p_cost: ApEconomy.Cost = null, p_takeoff_hediff: HediffDefinition = null) -> void:
	caster = p_caster
	events = p_events
	shots = p_shots
	cost = p_cost if p_cost != null else ApEconomy.free_action()
	takeoff_hediff = p_takeoff_hediff


func step() -> InterruptContext:
	if caster == null or caster.is_gone():
		_reject("no_caster")
		return null
	if caster.is_flying():
		_reject("already_flying")
		return null
	if shots <= 0:
		_reject("no_shots_data")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	caster.set_flying(shots)
	if takeoff_hediff != null:
		var instance: HediffInstance = caster.apply_hediff(takeoff_hediff)
		instance.remaining_turns = maxi(1, shots)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, float(shots), "high_ground"
	))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "high_ground(u%d)" % (caster.unit_id if caster != null else -1)
