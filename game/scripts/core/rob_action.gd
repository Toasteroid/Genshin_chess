class_name RobAction
extends BattleAction
## 萨拉【劫越】：相邻（切比雪夫 1）敌人时可以发动——不造成伤害，成功率 = 近战命中率
## （与 AttackResolver 的近战命中链同一套：STRIKE 对目标最终闪避）。
## 成功：偷走目标「当前未手持」的那把武器（用户 2026-12-27 确认：目标手持主武器→偷副武器；
## 目标手持副武器→偷主武器；手持槽位唯一来源 = UnitState.held_weapon_slot，最近一次开火使用的武器）
## → 本场不可用（WeaponState.disabled=true）；并把战利品记进 BattleSession.loot_items（仅本场记录 + 日志；
## 未来背包/存档接口见 scripts/systems/inventory/inventory_bridge.gd）。
## AP 2 或 1，立刻结束自身回合。
## 事件：ACTION_PERFORMED(unit=施放者, other=目标, amount=成功率,
##       text="rob_ok"/"rob_fail", tag=skill_id)。

var caster: UnitState
var target: UnitState
var scenario: BattleScenario
var grid: GridState
var balance: CombatBalance
var rng: DeterministicRng
var events: Array = []
var cost: ApEconomy.Cost = null
var loot_callback: Callable = Callable()
var rejected_reason: String = ""
var success: bool = false
var chance: float = 0.0
var stolen_weapon_id: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_scenario: BattleScenario,
	p_grid: GridState,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_skill_id: StringName = &""
) -> void:
	caster = p_caster
	target = p_target
	scenario = p_scenario
	grid = p_grid
	balance = p_balance
	rng = p_rng
	events = p_events
	cost = p_cost
	skill_id = p_skill_id


func step() -> InterruptContext:
	if caster == null or target == null or scenario == null or grid == null \
			or balance == null or rng == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active() or not target.is_active():
		_reject("not_active")
		return null
	if target.side == caster.side:
		_reject("not_enemy")
		return null
	if not target.can_be_targeted():
		_reject("untargetable")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("off_board")
		return null
	if BoardMetrics.chebyshev(caster_cell, target_cell) != 1:
		_reject("not_adjacent")
		return null
	var candidates: Array = _stealable_weapons()
	if candidates.is_empty():
		_reject("no_stealable_weapon")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	chance = AttackResolver.melee_hit_chance_vs(
		caster, CombatTarget.for_unit(target), caster_cell, target_cell, balance)
	success = rng.roll_chance(chance)
	if success:
		var pick: Dictionary = candidates[rng.roll_int(0, candidates.size() - 1)]
		var weapon: WeaponState = pick.get("weapon", null) as WeaponState
		var slot: String = str(pick.get("slot", ""))
		if weapon != null:
			weapon.disabled = true
			stolen_weapon_id = str(weapon.definition.id) if weapon.definition != null else ""
			if loot_callback.is_valid():
				loot_callback.call({
					"thief_id": caster.unit_id,
					"thief_config": caster.config_id,
					"unit_id": target.unit_id,
					"unit_config": target.config_id,
					"weapon_id": stolen_weapon_id,
					"slot": slot,
					"skill_id": str(skill_id),
				})
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance,
			"rob_ok", [], str(skill_id)))
		print("[战报] 劫越：u%d 从 u%d 偷走了 %s（槽位 %s，成功率 %.2f）" % [
			caster.unit_id, target.unit_id, stolen_weapon_id, slot, chance])
	else:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance,
			"rob_fail", [], str(skill_id)))
		print("[战报] 劫越失败：u%d -> u%d（成功率 %.2f）" % [caster.unit_id, target.unit_id, chance])
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 「当前未手持」的武器：按目标 UnitState.held_weapon_slot 取另一槽（main ↔ side）；只收未禁用、可用的那一把。
## 目标手持主武器 → 副武器（side）；目标手持副武器 → 主武器（main）。
func _stealable_weapons() -> Array:
	var out: Array = []
	if target == null or scenario == null:
		return out
	var held_slot: String = target.held_weapon_slot()
	var steal_slot: String = WeaponState.SLOT_SIDE if held_slot == UnitState.HELD_SLOT_MAIN else WeaponState.SLOT_MAIN
	var weapon: WeaponState = scenario.side_weapon_of(target.unit_id) \
		if steal_slot == WeaponState.SLOT_SIDE else scenario.main_weapon_of(target.unit_id)
	if weapon != null and weapon.definition != null and not weapon.disabled:
		out.append({"slot": steal_slot, "weapon": weapon})
	return out


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("RobAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func interrupt_motive() -> float:
	if caster == null:
		return 0.0
	return caster.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "rob(u%d->u%d %s)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1,
		"ok" if success else "fail"]
