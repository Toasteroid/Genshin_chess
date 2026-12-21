class_name ShieldBashAction
extends BattleAction
## 塔卫【钢铁般的至冬人】：正交相邻 4 格内的一名我方单位；
## 不造成伤害；沿「塔卫→目标」方向失衡移动 6 格（复用 Displacement，撞墙/撞单位即停）；
## 命中即附加 Hediff【迷茫】（即使被完全挡住没位移）。结束回合。

const DisplacementClass = preload("res://scripts/core/displacement.gd")
const ImbalanceFieldClass = preload("res://scripts/core/imbalance_field.gd")

var caster: UnitState
var target: UnitState
var grid: GridState
var definition: HediffDefinition
var units: Array = []
var cost: ApEconomy.Cost
var events: Array = []
var cooldown: int = 0
var pushed: int = 0
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_definition: HediffDefinition,
	p_units: Array,
	p_cost: ApEconomy.Cost = null,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	definition = p_definition
	units = p_units
	cost = p_cost if p_cost != null else ApEconomy.fixed_cost(2, true)
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or definition == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if not target.is_active() or target.side == caster.side or not target.can_be_targeted():
		_reject("target_invalid")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("no_cell")
		return null
	if absi(target_cell.x - caster_cell.x) + absi(target_cell.y - caster_cell.y) != 1:
		_reject("not_adjacent")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	var direction: Vector2i = DisplacementClass.direction_between(caster_cell, target_cell)
	var field = ImbalanceFieldClass.new(units, events)
	var result: Dictionary = DisplacementClass.displace(grid, target.unit_id, target_cell, direction, 6, field)
	pushed = int(result.get("moved", 0))
	target.apply_hediff(definition)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, float(pushed),
		"shield_bash", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("ShieldBashAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1, 0.0, "rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "shield_bash(%s -> %s)" % [str(caster), str(target)]
