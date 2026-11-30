class_name HeadhuntAction
extends BattleAction
## 维萨戈【枭首】：站在敌人尸体格上割下头颅——销毁尸体、拴到武器上（持有头颅 +1 层）、
## 给战场所有敌人挂【枭首光环】DMGPLUS-1。AP 2/1，结束回合。

var caster: UnitState
var cell: Vector2i = Vector2i(-1, -1)
var corpses: CorpseField
var units: Array = []
var aura_hediff: HediffDefinition
var aura_debuff: HediffDefinition
var head_hediff: HediffDefinition
var events: Array = []
var cost: ApEconomy.Cost
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_cell: Vector2i,
	p_corpses: CorpseField,
	p_units: Array,
	p_aura: HediffDefinition,
	p_aura_debuff: HediffDefinition,
	p_head: HediffDefinition,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	cell = p_cell
	corpses = p_corpses
	units = p_units
	aura_hediff = p_aura
	aura_debuff = p_aura_debuff
	head_hediff = p_head
	events = p_events
	cost = p_cost


func step() -> InterruptContext:
	if caster == null or caster.is_gone() or corpses == null or not corpses.has(cell):
		_reject("no_corpse")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)
	corpses.remove_at(cell)
	if head_hediff != null:
		caster.apply_hediff(head_hediff)
	if aura_hediff != null:
		if not caster.has_hediff(str(aura_hediff.id)):
			caster.apply_hediff(aura_hediff)
		for raw: Variant in units:
			var unit: UnitState = raw as UnitState
			if unit == null or unit.is_gone() or unit == caster:
				continue
			if unit.side == UnitState.Side.ENEMY and aura_debuff != null:
				unit.apply_hediff(aura_debuff)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(caster.hediff_stacks("visage_head")), "headhunt"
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


func interrupt_motive() -> float:
	if caster == null:
		return 0.0
	return caster.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "headhunt(u%d@%d,%d)" % [caster.unit_id if caster != null else -1, cell.x, cell.y]
