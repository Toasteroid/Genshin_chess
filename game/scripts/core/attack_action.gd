class_name AttackAction
extends BattleAction
## 逻辑层：一次「开火」行动。把 AttackResolver 的纯结算接到行动栈上。
##
## 已知简化：目前整次开火（含 BURST 多发）算作**一个原子步**，
## 因此 BURST 多发之间还不能插队。要做到「每 1 发子弹一个原子步」，
## 需要把 AttackResolver 拆成「单发结算」接口；这一步留待后续。
## 单发武器（bow / sniper / sword）不受影响。


var attacker: UnitState
var defender: UnitState
var weapon: WeaponState
var attacker_cell: Vector2i
var defender_cell: Vector2i
var defender_is_exposed: bool
var cell_kind_of: Callable
var balance: CombatBalance
var rng: DeterministicRng
var cost: ApEconomy.Cost
var allow_combo: bool
var events: Array
## 造成伤害后的回调（编排层用它在结算后广播士气损失），可为空
var on_damage: Callable

var result: AttackResolver.VolleyResult = null


func _init(
	p_attacker: UnitState,
	p_defender: UnitState,
	p_weapon: WeaponState,
	p_attacker_cell: Vector2i,
	p_defender_cell: Vector2i,
	p_defender_is_exposed: bool,
	p_cell_kind_of: Callable,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_events: Array,
	p_cost: ApEconomy.Cost = null,
	p_allow_combo: bool = true
) -> void:
	attacker = p_attacker
	defender = p_defender
	weapon = p_weapon
	attacker_cell = p_attacker_cell
	defender_cell = p_defender_cell
	defender_is_exposed = p_defender_is_exposed
	cell_kind_of = p_cell_kind_of
	balance = p_balance
	rng = p_rng
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.all_remaining()
	allow_combo = p_allow_combo


func step() -> InterruptContext:
	if result == null:
		# 先校验 AP 再扣（AGENTS.md §3.4：禁止先扣后验）
		if not ApEconomy.can_purchase(attacker.get_ap(), cost):
			_reject("no_ap")
			complete()
			return null

		result = AttackResolver.resolve_volley(
			attacker, defender, weapon,
			attacker_cell, defender_cell, defender_is_exposed,
			cell_kind_of, balance, rng, allow_combo
		)

		if not result.rejected_reason.is_empty():
			_reject(result.rejected_reason)
			complete()
			return null

		attacker.spend_ap(cost)
		_emit_events()
		complete()
		return InterruptContext.make(
			InterruptContext.Point.SHOT_RESOLVED,
			attacker.unit_id,
			attacker_cell,
			defender_cell,
			defender.unit_id
		)

	complete()
	return null


func _emit_events() -> void:
	if events == null:
		return
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id, defender.unit_id, 0.0, "attack"
	))
	if result.any_hit:
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, attacker.unit_id, defender.unit_id,
			float(result.total_hp_damage), "attack"
		))
	if result.armor_pierced > 0.0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_PIERCED, defender.unit_id, attacker.unit_id, result.armor_pierced
		))
	if result.defender_downed:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DOWNED, defender.unit_id))
	if result.defender_died:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DIED, defender.unit_id))

	# 受伤事件（整次开火至多算一次），交给编排层广播士气
	if on_damage.is_valid() and result.total_hp_damage > 0:
		on_damage.call(defender)


func _reject(reason: String) -> void:
	if events != null:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id, defender.unit_id, 0.0, "rejected:" + reason
		))


func interrupt_unit_id() -> int:
	return attacker.unit_id


func interrupt_motive() -> float:
	return attacker.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "attack(u%d->u%d)" % [attacker.unit_id, defender.unit_id]
