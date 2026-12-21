class_name FlailAction
extends BattleAction
## 维萨戈【颅具链枷】：消耗全部「持有头颅」，每层 +1 段，每段 6 点无法被闪避/无视 DEF 的伤害（护甲照常）。
## 随后失去【枭首光环】（自身与所有敌人身上的光环都移除）。AP 2/1，结束回合。

var caster: UnitState
var target: UnitState
var units: Array = []
var balance: CombatBalance
var head_hediff_id: String = "visage_head"
var aura_hediff_id: String = "visage_aura"
var aura_debuff_id: String = "visage_aura_debuff"
var events: Array = []
var cost: ApEconomy.Cost

var segments: int = 1
var damage_per_segment: float = 0.0
var total_hp_damage: int = 0
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_units: Array,
	p_balance: CombatBalance,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	target = p_target
	units = p_units
	balance = p_balance
	events = p_events
	cost = p_cost


func step() -> InterruptContext:
	if caster == null or target == null or caster.is_gone() or target.is_gone():
		_reject("no_target")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	segments = 1 + caster.hediff_stacks(head_hediff_id)
	caster.remove_hediff(head_hediff_id)
	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	var armor: float = target.attributes.get_final(AttributeSet.ARMOR)
	damage_per_segment = CombatDamage.final_damage(6.0, dmg_mul, dmg_plus, 0.0, armor, balance.damage_floor)
	var armor_blocks_all: bool = CombatDamage.fully_absorbed_by_armor(
		6.0, dmg_mul, dmg_plus, 0.0, armor, balance.damage_floor)
	for i: int in segments:
		if target.is_gone():
			break
		var outcome = target.apply_damage(damage_per_segment)
		total_hp_damage += outcome.hp_damage
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, target.unit_id, damage_per_segment, "flail:%d" % (i + 1)
		))
		if armor_blocks_all:
			events.append(BattleEvent.make(
				BattleEvent.Kind.ARMOR_BLOCKED, caster.unit_id, target.unit_id, 0.0, "flail:%d" % (i + 1)
			))
	# 失去枭首光环：自身标记 + 敌人身上的 debuff
	caster.remove_hediff(aura_hediff_id)
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or unit == caster:
			continue
		unit.remove_hediff(aura_hediff_id)
		unit.remove_hediff(aura_debuff_id)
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
	return "flail(u%d->u%d x%d)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1,
		segments,
	]
