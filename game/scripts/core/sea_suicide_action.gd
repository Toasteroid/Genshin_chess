class_name SeaSuicideAction
extends BattleAction
## 沃雅妮莎【与海为敌】：让所有被控制的敌人自杀（留尸，不算击杀），刷新【伴尔共沦】CD，清掉加冕易伤。
## AP 0、不结束回合。

var caster: UnitState
var charm_skill_id: StringName = &"vodyanitsa_charm"
var crown_hediff_id: String = ""
var events: Array = []
var cost: ApEconomy.Cost
var killed_ids: Array[int] = []
## 由调用方注入「单位表」（场景/测试），找不到就跳过该 id
var units: Array = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_charm_skill_id: StringName = &"vodyanitsa_charm",
	p_crown_hediff_id: String = "",
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	charm_skill_id = p_charm_skill_id
	crown_hediff_id = p_crown_hediff_id
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.free_action()


func step() -> InterruptContext:
	if caster == null or caster.is_gone():
		_reject("no_caster")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	var ids: Array[int] = caster.controlled_ids()
	if ids.is_empty():
		_reject("no_controlled")
		return null
	caster.spend_ap(cost)
	for unit_id: int in ids:
		var unit: UnitState = _find_unit(unit_id)
		if unit == null or unit.is_gone():
			continue
		unit.clear_controlled()
		unit.force_death()
		killed_ids.append(unit_id)
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, unit_id, 0.0, "sea_suicide"
		))
	caster.clear_controlled_ids()
	if not crown_hediff_id.is_empty():
		caster.remove_hediff(crown_hediff_id)
	caster.set_skill_cd(charm_skill_id, 0)
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _find_unit(unit_id: int) -> UnitState:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func label() -> String:
	return "sea_suicide(u%d x%d)" % [caster.unit_id if caster != null else -1, killed_ids.size()]
