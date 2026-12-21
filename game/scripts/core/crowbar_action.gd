class_name CrowbarAction
extends BattleAction
## 马克西姆【撬棍打击】：只打正交相邻 4 格内的敌人；先位移 1 格（复用 Displacement，落点不合法则击退无效），
## 再造成 1 次必中近战伤害（攻方 DMGMUL/DMGPLUS → 守方 STRIKE_DIM → ARMOR → 下限）。
## AP 2 或 1，立刻结束回合。事件：
##   MOVED（目标被击退时）
##   DAMAGE_DEALT(unit=马克西姆, other=目标, text="crowbar", tag=skill_id)
##   ACTION_PERFORMED(unit=马克西姆, other=目标, text="crowbar_push"/"crowbar_push_blocked", tag=skill_id)

const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")
const DisplacementClass = preload("res://scripts/core/displacement.gd")
const ImbalanceFieldClass = preload("res://scripts/core/imbalance_field.gd")

var caster: UnitState
var target: UnitState
var grid: GridState
var balance: CombatBalance
var units: Array = []
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var base_damage: int = 4
var pushed: bool = false
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_balance: CombatBalance,
	p_units: Array,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_label: String = "",
	p_damage: int = 4
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	balance = p_balance
	units = p_units
	events = p_events
	cost = p_cost
	skill_label = p_label
	base_damage = p_damage


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or balance == null:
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
	var delta: Vector2i = target_cell - caster_cell
	if absi(delta.x) + absi(delta.y) != 1:
		_reject("not_adjacent")
		return null
	if base_damage <= 0:
		_reject("no_rule_data")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	var direction: Vector2i = Vector2i(signi(delta.x), signi(delta.y))
	var field = ImbalanceFieldClass.new(units, events)
	var moved_result: Dictionary = DisplacementClass.displace(grid, target.unit_id, target_cell, direction, 1, field)
	pushed = int(moved_result.get("moved", 0)) > 0
	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	var strike_dim: float = target.attributes.get_final(AttributeSet.STRIKE_DIM)
	var armor_value: float = target.attributes.get_final(AttributeSet.ARMOR)
	var damage: float = CombatDamageClass.final_damage(
		float(base_damage), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor)
	if damage > 0.0:
		target.apply_damage(damage)
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, target.unit_id, damage,
			"crowbar", [], skill_label))
	elif CombatDamageClass.fully_absorbed_by_armor(
			float(base_damage), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor):
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_BLOCKED, caster.unit_id, target.unit_id, 0.0,
			"crowbar", [], skill_label))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id,
		float(damage), "crowbar_push" if pushed else "crowbar_push_blocked", [], skill_label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("CrowbarAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "crowbar(u%d->u%d%s)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1,
		" push" if pushed else ""]
