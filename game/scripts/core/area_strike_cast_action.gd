class_name AreaStrikeCastAction
extends BattleAction
## 敌方【燃烧羽翼】蓄力：选一名我方活跃单位所在格为中心，登记 21 格预警区与下回合落弹；
## 立即结束自身回合（AP 由调用方按「有 2 花 2、否则花 1」给 fixed_cost）。无 CD。
## 落弹由既有的 AreaStrikeAction 在施法者下个自己回合开始前执行（T4）。

const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")

var caster: UnitState
var center: Vector2i
var grid: GridState
var units: Array = []
var events: Array = []
var cost: ApEconomy.Cost
var skill_label: String = "area_strike"
var damage: int = 12
var radius: int = 2
var cooldown: int = 0
var cells: Array = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_center: Vector2i,
	p_grid: GridState,
	p_units: Array,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_label: String = "area_strike",
	p_damage: int = 12,
	p_radius: int = 2,
	p_cooldown: int = 0
) -> void:
	caster = p_caster
	center = p_center
	grid = p_grid
	units = p_units
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.fixed_cost(2, true)
	skill_label = p_label
	damage = p_damage
	radius = p_radius
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or grid == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if caster.has_area_strike():
		_reject("already_pending")
		return null
	if not grid.is_inside(center):
		_reject("no_target_center")
		return null
	if not _center_has_enemy_unit():
		_reject("no_target_center")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	var raw_cells: Array = AreaStrikeFormulaClass.cells_for(center, radius, true)
	var inside: Array = []
	for raw: Variant in raw_cells:
		if raw is Vector2i and grid.is_inside(raw):
			inside.append(raw)
	if inside.is_empty():
		_reject("no_cells")
		return null
	caster.spend_ap(cost)
	caster.set_area_strike(center, inside, damage, skill_label)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	cells = inside.duplicate()
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(inside.size()),
		"area_strike_cast", [], str(skill_label)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _center_has_enemy_unit() -> bool:
	var occupant_id: int = grid.get_occupant(center)
	if occupant_id < 0:
		return false
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.is_active():
			continue
		if unit.unit_id == occupant_id and unit.side != caster.side:
			return true
	return false


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("AreaStrikeCastAction rejected: %s（caster=%s center=%s）" % [reason, str(caster), str(center)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "area_strike_cast(%s @%s)" % [skill_label, str(center)]
