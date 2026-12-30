class_name CombatFireService
extends RefCounted
## 所有开火的唯一逻辑入口（单位目标 / 可破坏物目标）。
## 场景、UI、地图适配器只提交目标与请求，不得在自己那里判断射程/LoS/命中/闪避。
##
## 单位目标：委托 AttackResolver（命中/闪避/探身/掩体/伤害的唯一公式链）。
## 可破坏物目标：训练靶必中，但仍共享射程/LoS/AP/弹药规则。

const CombatTargetClass = preload("res://scripts/core/combat_target.gd")

static var _balance: CombatBalance = null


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
	allow_combo: bool = true,
	target_profile_override: Dictionary = {},
	burst_override: int = 0
) -> AttackResolver.VolleyResult:
	var result: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		attacker, defender, weapon, attacker_cell, defender_cell,
		defender_is_exposed, cell_kind_of, balance, rng, allow_combo, target_profile_override,
		burst_override)
	# 真实开火成功（未被拒绝）：记录「最近一次开火使用的武器」为攻击者当前手持槽位（用户 2026-12-27）。
	if result != null and result.rejected_reason.is_empty() and attacker != null:
		attacker.note_weapon_fired(weapon)
	# 「下 1 次攻击总闪避率 +N」：这一次攻击已按加成结算 → 消耗（无论命中/被闪避）
	if result != null and result.rejected_reason.is_empty() and defender != null \
			and defender.evasion_next_attack_bonus() > 0.0:
		defender.consume_next_attack_evasion()
	return result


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
	if not cell_kind_of.is_valid() or attacker_cell.x < 0:
		return "no_los_context"
	if weapon == null:
		return "no_weapon"
	var preview: AttackResolver.VolleyPreview = preview_prop(
		attacker, cell, targets, weapon, attacker_cell, cell_kind_of)
	if preview == null:
		return "no_target_profile"
	var reason: String = preview.reject_reason
	if reason == "no_line_of_sight":
		return "没有视线"
	return reason


## 靶子预判：与单位 preview_volley 共用 _prepare，供 UI 取探身后的判定位置。
static func preview_prop(
	attacker: UnitState,
	cell: Vector2i,
	targets: TargetState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	cell_kind_of: Callable
) -> AttackResolver.VolleyPreview:
	if attacker == null or targets == null or weapon == null:
		return null
	if not cell_kind_of.is_valid() or attacker_cell.x < 0:
		return null
	var target: CombatTarget = CombatTargetClass.for_training_target(targets, cell)
	if target.profile.is_empty():
		return null
	if _balance == null:
		_balance = CombatBalance.load_from()
	# 与单位开火同一套 AttackResolver._prepare：探身、LoS、射程、掩体全在同一链里。
	return AttackResolver.preview_target(
		attacker, target, weapon, attacker_cell, cell, false, cell_kind_of, _balance)


## 真正结算可破坏物开火。返回 {ok, reason, fired, destroyed_now}。
## 不再自己扣弹药/打 HP：训练靶是 CombatTarget 的 guaranteed_hit 策略，
## 实际仍走 AttackResolver 的同一条射程/LoS/弹药链。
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
	if reason.is_empty() and weapon == null:
		reason = "no_weapon"
	if not reason.is_empty():
		return {"ok": false, "reason": reason, "fired": false, "destroyed_now": false}
	var target: CombatTarget = CombatTargetClass.for_training_target(targets, cell)
	if target.profile.is_empty():
		return {"ok": false, "reason": "no_target_profile", "fired": false, "destroyed_now": false}
	if _balance == null:
		_balance = CombatBalance.load_from()
	var result: AttackResolver.VolleyResult = AttackResolver.resolve_target(
		attacker, target, weapon, attacker_cell, cell, false,
		cell_kind_of, _balance, DeterministicRng.new(0), false)
	if not result.rejected_reason.is_empty():
		return {"ok": false, "reason": result.rejected_reason, "fired": false, "destroyed_now": false}
	# 靶场开火同样算「开火使用武器」：同步当前手持槽位（用户 2026-12-27）。
	attacker.note_weapon_fired(weapon)
	attacker.spend_ap(cost)
	# 靶场同样算一次开火：飞行（居高临下）在这里也必须扣次数。
	if attacker.is_flying():
		attacker.consume_flying_shot()
	return {"ok": true, "reason": "", "fired": true, "destroyed_now": result.defender_died}
