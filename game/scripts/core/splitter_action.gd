class_name SplitterAction
extends BattleAction
## 维萨戈【分裂人】：两段 6 点伤害，第一段无视 DEF/闪避，第二段普通伤害。
##
## 为什么单独成动作：它是「多段 + 第一段跳过命中链」的近战技能，塞进 AttackAction 会污染 volley 分支。
## 本动作只做：校验 → 扣 AP → 调 SplitterFormula 两段伤害 → 交给 UnitState.apply_damage（护盾→HP）。
## 第二段的命中/闪避判定由调用方预先算好，通过 second_hit 传入（false = 第二段被闪避）。

const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")

var attacker: UnitState
var defender: UnitState
var cost: ApEconomy.Cost
var balance: CombatBalance
var second_hit: bool = true
var second_hit_chance: float = 0.0
var segments: int = 0
var per_segment: int = 0
var rng: DeterministicRng = null
var events: Array = []

var first_damage: float = 0.0
var second_damage: float = 0.0
var first_hp_damage: int = 0
var second_hp_damage: int = 0
var rejected_reason: String = ""


func _init(
	p_attacker: UnitState,
	p_defender: UnitState,
	p_balance: CombatBalance,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_second_hit: bool = true,
	p_rng: DeterministicRng = null,
	p_segments: int = 0,
	p_per_segment: int = 0
) -> void:
	attacker = p_attacker
	defender = p_defender
	balance = p_balance
	events = p_events
	cost = p_cost
	second_hit = p_second_hit
	rng = p_rng
	segments = p_segments
	per_segment = p_per_segment


func step() -> InterruptContext:
	# 先校验后扣减（§3.4）
	if attacker == null or defender == null or balance == null:
		_reject("no_target")
		return null
	if not attacker.is_active() or not defender.is_active():
		_reject("not_active")
		return null
	if segments != 2 or per_segment <= 0:
		_reject("no_rule_data")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(attacker.get_ap(), 2), true)
	if not ApEconomy.can_purchase(attacker.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	attacker.spend_ap(effective_cost)

	var dmg_mul: float = attacker.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = attacker.attributes.get_final(AttributeSet.DMGPLUS)
	var armor: float = defender.attributes.get_final(AttributeSet.ARMOR)
	var strike_dim: float = defender.attributes.get_final(AttributeSet.STRIKE_DIM)
	var floor_value: float = balance.damage_floor

	# 第一段：恒定命中（无视 DEF/闪避），护甲照常
	first_damage = SplitterFormula.first_damage(float(per_segment), dmg_mul, dmg_plus, armor, floor_value)
	var outcome_first = defender.apply_damage(first_damage)
	first_hp_damage = outcome_first.hp_damage
	events.append(BattleEvent.make(
		BattleEvent.Kind.DAMAGE_DEALT, attacker.unit_id, defender.unit_id, first_damage, "splitter:1"
	))
	if CombatDamageClass.fully_absorbed_by_armor(
			float(per_segment), dmg_mul, dmg_plus, 0.0, armor, floor_value):
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_BLOCKED, attacker.unit_id, defender.unit_id, 0.0, "splitter:1"
		))

	# 第二段：命中公式由 systems/combat 计算；有 rng 时动作层自己判定。
	if rng != null:
		second_hit_chance = SplitterFormula.second_hit_chance(
			attacker.attributes.get_final(AttributeSet.STRIKE),
			defender.attributes.get_final(AttributeSet.DEF), balance)
		second_hit = rng.roll_chance(second_hit_chance)
	# 第二段：普通伤害；被闪避则跳过。
	if second_hit and not defender.is_dead():
		second_damage = SplitterFormula.second_damage(float(per_segment), dmg_mul, dmg_plus, strike_dim, armor, floor_value)
		var outcome_second = defender.apply_damage(second_damage)
		second_hp_damage = outcome_second.hp_damage
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, attacker.unit_id, defender.unit_id, second_damage, "splitter:2"
		))
		if CombatDamageClass.fully_absorbed_by_armor(
				float(per_segment), dmg_mul, dmg_plus, strike_dim, armor, floor_value):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ARMOR_BLOCKED, attacker.unit_id, defender.unit_id, 0.0, "splitter:2"
			))

	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, attacker.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id if attacker != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return attacker.unit_id if attacker != null else -1


func interrupt_motive() -> float:
	if attacker == null:
		return 0.0
	return attacker.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "splitter(u%d->u%d)" % [
		attacker.unit_id if attacker != null else -1,
		defender.unit_id if defender != null else -1,
	]
