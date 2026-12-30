class_name AttackAction
extends BattleAction

const CombatFireServiceClass = preload("res://scripts/core/combat_fire_service.gd")
## 逻辑层：一次「开火」行动。只做行动栈适配，结算统一走 CombatFireService/AttackResolver。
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
## 目标 profile 覆盖（通用策略扩展点；训练假人脚本射击用 guaranteed_hit+damage+shots，空 = 普通单位）
var target_profile_override: Dictionary = {}
## 【权能法度】：这一次开火临时用别的连击数（>0 时覆盖武器自己的 burst；0 = 照武器数据）。
## 只影响这一次行动，不改武器数据、不留状态。
var burst_override: int = 0
## 【一心三用】：主目标之外还要各打一遍的额外目标（元素 = {"unit","cell","exposed"}）。
## 由 AttackAction.select_multi_targets() 统一挑（唯一挑目标的地方），空 = 普通单目标开火。
var extra_targets: Array = []
var events: Array
## 造成伤害后的回调（编排层用它在结算后广播士气损失），可为空
var on_damage: Callable

var result: AttackResolver.VolleyResult = null
## DAMAGE_DEALT 只开一次：否则外部重复 step() 会重复通知中断源。
var _damage_point_opened: bool = false

## 是否把「这一枪怎么判的」打到控制台（诊断开关，默认开）。
## 用户 2026-11-21 要求：命中/闪避/护甲要能逐层看清，否则无法判断是没执行还是没打中。
static var verbose: bool = true

## 结算用的判定链（从 result.chain 取，便于日志解释「为什么没掉血」）
var _last_chain: AttackResolver.VolleyChain = null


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
	p_allow_combo: bool = true,
	p_target_profile_override: Dictionary = {}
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
	target_profile_override = p_target_profile_override


func step() -> InterruptContext:
	if result == null:
		# 先校验 AP 再扣（AGENTS.md §3.4：禁止先扣后验）
		if not ApEconomy.can_purchase(attacker.get_ap(), cost):
			_reject("no_ap")
			complete()
			return null

		result = CombatFireServiceClass.resolve_unit(
			attacker, defender, weapon,
			attacker_cell, defender_cell, defender_is_exposed,
			cell_kind_of, balance, rng, allow_combo, target_profile_override, burst_override
		)

		if not result.rejected_reason.is_empty():
			_reject(result.rejected_reason)
			complete()
			return null

		attacker.spend_ap(cost)
		# 飞行：三次开火后落地（阿廖莎）
		if attacker.is_flying():
			attacker.consume_flying_shot()
		# 冬之凯风：一次性 +4，攻击后消耗
		attacker.remove_hediff("vesna_winter_wind")
		_log_report()
		_emit_events()
		# 【一心三用】：额外目标与主目标同一个原子步（不开放独立插队点），逐发仍走 CombatFireService/AttackResolver。
		_resolve_extras()
		# R-10：命中且武器带连击特效、且还剩弹药 -> 欠一次免费射击（状态归 UnitState）
		if result.combo_available:
			attacker.grant_combo_shot()
			print("[连击] u%d 命中 -> 获得 1 次 0 AP 追击（武器 %s）" % [
				attacker.unit_id, weapon.definition.display_name if weapon != null and weapon.definition != null else "-"])
		# 本步**不 complete**：下一步还要开 DAMAGE_DEALT 插入点（T-101）
		return InterruptContext.make(
			InterruptContext.Point.SHOT_RESOLVED,
			attacker.unit_id,
			attacker_cell,
			defender_cell,
			defender.unit_id
		)

	# 第二步：伤害已经落定，开放 DAMAGE_DEALT 插入点（供「受击后」类反应挂载）
	if not _damage_point_opened:
		_damage_point_opened = true
		complete()
		if result.any_hit:
			return InterruptContext.make(
				InterruptContext.Point.DAMAGE_DEALT,
				attacker.unit_id,
				attacker_cell,
				defender_cell,
				defender.unit_id
			)
		return null

	complete()
	return null


## 把「这一枪到底怎么判的」打到控制台（用户 2026-11-21 要求：命中/闪避/护甲要能逐层看清）。
## 只是日志，不影响任何规则；关掉它用 `AttackAction.verbose = false`。
func _log_report() -> void:
	if not verbose or result == null:
		return
	_last_chain = result.chain
	var chain: AttackResolver.VolleyChain = _last_chain
	if chain == null:
		return
	for line: String in VolleyReport.format_volley(chain, result, attacker, defender):
		print(line)


func _emit_events() -> void:
	_emit_events_for(defender, result)


## 一次齐射的事件出口（主目标与额外目标共用，禁止各写一遍）。
func _emit_events_for(target: UnitState, volley: AttackResolver.VolleyResult) -> void:
	if events == null or target == null or volley == null:
		return
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id, target.unit_id, 0.0, "attack"
	))
	if volley.any_hit:
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, attacker.unit_id, target.unit_id,
			float(volley.total_hp_damage), "attack"
		))
	# T-106：每发子弹一条事件，表现层据此逐发跳字（-4 / MISS / -6 依次出现）
	VolleyEvents.emit(volley, attacker, target, events)
	if volley.armor_pierced > 0.0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_PIERCED, target.unit_id, attacker.unit_id, volley.armor_pierced
		))
	if volley.defender_downed:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DOWNED, target.unit_id))
	if volley.defender_died:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DIED, target.unit_id))

	# 受伤事件（每个目标至多算一次），交给编排层广播士气
	if on_damage.is_valid() and volley.total_hp_damage > 0:
		on_damage.call(target)


## 【一心三用】：额外目标逐个走同一条开火链（CombatFireService → AttackResolver），
## 不另写命中/伤害；已经被打掉或不再合法的目标直接跳过（不静默：记一行日志）。
func _resolve_extras() -> void:
	if extra_targets.is_empty():
		return
	for raw: Variant in extra_targets:
		var entry: Dictionary = raw as Dictionary
		var target: UnitState = entry.get("unit") as UnitState
		if target == null or not target.is_active():
			print("[一心三用] 跳过额外目标（已不在场）：%s" % str(entry.get("unit_id", "?")))
			continue
		var extra: AttackResolver.VolleyResult = CombatFireServiceClass.resolve_unit(
			attacker, target, weapon, attacker_cell, entry.get("cell", defender_cell) as Vector2i,
			bool(entry.get("exposed", false)), cell_kind_of, balance, rng, false, {})
		if not extra.rejected_reason.is_empty():
			print("[一心三用] 跳过额外目标 u%d：%s" % [target.unit_id, extra.rejected_reason])
			continue
		if verbose:
			for line: String in VolleyReport.format_volley(extra.chain, extra, attacker, target):
				print(line)
		_emit_events_for(target, extra)


## 【一心三用】挑额外目标的**唯一**地方：攻击者的 multi_shot_targets() - 1 个，
## 只挑合法（AttackResolver.preview_volley.legal = 射程/LoS/掩体链）的，按距离升序、同距 unit_id 升序。
## 命中/合法性一律问 AttackResolver，这里不算任何公式。
static func select_multi_targets(
	attacker: UnitState,
	primary: UnitState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	grid: GridState,
	balance: CombatBalance,
	exposed_of: Callable,
	candidates: Array
) -> Array:
	var out: Array = []
	if attacker == null or grid == null or balance == null or weapon == null or candidates.is_empty():
		return out
	var want: int = attacker.multi_shot_targets() - 1
	if want <= 0:
		return out
	var pool: Array = []
	for raw: Variant in candidates:
		var cand: UnitState = raw as UnitState
		if cand == null or cand == attacker or cand == primary:
			continue
		if not cand.is_active() or not cand.can_be_targeted():
			continue
		var cell: Vector2i = grid.get_cell_of(cand.unit_id)
		if cell.x < 0:
			continue
		var exposed: bool = bool(exposed_of.call(cand)) if exposed_of.is_valid() else false
		var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
			attacker, cand, weapon, attacker_cell, cell, exposed,
			Callable(grid, "cell_kind_at"), balance)
		if not preview.legal:
			continue
		pool.append({"unit": cand, "unit_id": cand.unit_id, "cell": cell, "exposed": exposed,
			"distance": preview.distance})
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = int(a.get("distance", 0))
		var db: int = int(b.get("distance", 0))
		if da != db:
			return da < db
		return int(a.get("unit_id", 0)) < int(b.get("unit_id", 0)))
	for i: int in mini(want, pool.size()):
		out.append(pool[i])
	return out


func _reject(reason: String) -> void:
	if verbose:
		print(VolleyReport.format_rejection(reason, attacker, defender, weapon))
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
