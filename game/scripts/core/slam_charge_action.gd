class_name SlamChargeAction
extends BattleAction
## 安妮西娅【翔坠】蓄力（公用「延迟单体攻击」进入点）：
## 立刻飞起（复用飞行状态：地面敌人对其命中 -50%、失去掩体保护），
## 把「下个自己回合开始时的落点选择 + 相邻 8 格范围近战伤害」登记到施法者自己身上；AP 2 或 1，立刻结束回合。
## 二段（SlamStrikeAction）由玩家在绿色虚线落点里点选，不在回合开始时自动结算。
## 空中蓄力时地面敌人对其命中 -50%、失去掩体保护（与旧行为一致）。

var caster: UnitState
var radius: float = 0.0
var damage: int = 0
var skill_label: String = ""
var events: Array = []
var cost: ApEconomy.Cost = null
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_radius: float,
	p_damage: int,
	p_label: String = "",
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	radius = p_radius
	damage = p_damage
	skill_label = p_label
	events = p_events
	cost = p_cost


func step() -> InterruptContext:
	if caster == null or not caster.is_active():
		_reject("no_caster")
		return null
	if caster.is_flying():
		_reject("already_flying")
		return null
	if caster.has_delayed_strike():
		_reject("already_charging")
		return null
	if radius <= 0.0 or damage <= 0:
		_reject("no_rule_data")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)
	caster.set_flying(1)
	caster.set_delayed_strike(radius, damage, skill_label)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, 0.0,
		"slam_charge", [], skill_label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("SlamChargeAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "slam_charge(u%d)" % (caster.unit_id if caster != null else -1)
