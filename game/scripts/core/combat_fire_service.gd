class_name CombatFireService
extends RefCounted
## 所有开火的唯一逻辑入口（单位目标 / 可破坏物目标）。
## 场景、UI、地图适配器只提交目标与请求，不得在自己那里判断射程/LoS/命中/闪避。
##
## 单位目标：委托 AttackResolver（命中/闪避/探身/掩体/伤害的唯一公式链）。
## 可破坏物目标：训练靶必中，但仍共享射程/LoS/AP/弹药规则。

const PROP_SHOT_DAMAGE: int = 1


## 单位开火：保持 3v3 既有行为，但让 AttackAction 不再直接触碰公式。
static func resolve_unit(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	rng: DeterministicRng,
	allow_combo: bool = true
) -> AttackResolver.VolleyResult:
	return AttackResolver.resolve_volley(
		attacker, defender, weapon, attacker_cell, defender_cell,
		defender_is_exposed, cell_kind_of, balance, rng, allow_combo)


## 可破坏物开火前的纯校验。训练靶必中，但不是“无视线也能打”。
static func validate_prop(
	attacker: UnitState,
	cell: Vector2i,
	targets: TargetState,
	cost: ApEconomy.Cost,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	cell_kind_of: Callable
) -> String:
	if attacker == null or targets == null:
		return "no_attacker"
	if not targets.has(cell):
		return "no_target"
	if not ApEconomy.can_purchase(attacker.get_ap(), cost):
		return "no_ap"
	if weapon != null and not weapon.has_infinite_ammo() and weapon.ammo <= 0:
		return "no_ammo"
	if cell_kind_of.is_valid() and attacker_cell.x >= 0 \
			and not CombatTargeting.can_be_targeted(attacker_cell, cell, cell_kind_of):
		return "没有视线"
	return ""


## 真正结算可破坏物开火。返回 {ok, reason, fired, destroyed_now}。
static func resolve_prop(
	attacker: UnitState,
	cell: Vector2i,
	targets: TargetState,
	cost: ApEconomy.Cost,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	cell_kind_of: Callable
) -> Dictionary:
	var reason: String = validate_prop(attacker, cell, targets, cost, weapon, attacker_cell, cell_kind_of)
	if not reason.is_empty():
		return {"ok": false, "reason": reason, "fired": false, "destroyed_now": false}
	if weapon != null:
		weapon.spend(1)
	attacker.spend_ap(cost)
	# 靶场同样算一次开火：飞行（居高临下）在这里也必须扣次数。
	if attacker.is_flying():
		attacker.consume_flying_shot()
	var destroyed: bool = targets.damage(cell, PROP_SHOT_DAMAGE)
	return {"ok": true, "reason": "", "fired": true, "destroyed_now": destroyed}
