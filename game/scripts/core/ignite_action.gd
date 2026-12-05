class_name IgniteAction
extends BattleAction
## 敌方【纵火狂】：自身正前方 3 格内所有单位（不分敌我）按远程命中率命中，命中者获得「燃烧」。
## 命中率复用 CombatHitChance；燃烧数值全部在 data/hediffs/burning.json。

var caster: UnitState
var grid: GridState
var units: Array = []
var direction: Vector2i = Vector2i.ZERO
var definition: HediffDefinition
var cost: ApEconomy.Cost
var rng
var events: Array = []
var skill_id: StringName = &""
var cooldown: int = 0
var rejected_reason: String = ""
var hit_ids: Array[int] = []


func _init(
	p_caster: UnitState,
	p_grid: GridState,
	p_units: Array,
	p_direction: Vector2i,
	p_definition: HediffDefinition,
	p_cost: ApEconomy.Cost,
	p_rng,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0
) -> void:
	caster = p_caster
	grid = p_grid
	units = p_units
	direction = p_direction
	definition = p_definition
	cost = p_cost
	rng = p_rng
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or grid == null or definition == null or rng == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if direction == Vector2i.ZERO:
		_reject("no_direction")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	var shoot: float = caster.attributes.get_final(AttributeSet.SHOOT)
	for distance: int in range(1, 4):
		var cell: Vector2i = origin + direction * distance
		if not grid.is_inside(cell):
			break
		for raw: Variant in units:
			var unit: UnitState = raw as UnitState
			if unit == null or not unit.is_active():
				continue
			if grid.get_cell_of(unit.unit_id) != cell:
				continue
			var chance: float = CombatHitChance.ranged_hit_chance(shoot, distance, 4, 1.0)
			# DeterministicRng 没有 randf()：必须走 roll_chance（它内部推进序列并记录 last_roll）。
			# 这里曾经裸调 rng.randf() —— 纵火狂一开火就把游戏打进调试器断点（真机 2026-12-05）。
			if rng.roll_chance(chance):
				unit.apply_hediff(definition)
				hit_ids.append(unit.unit_id)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(hit_ids.size()),
		"skill:ignite"
	))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "ignite(%s, %s)" % [definition.id if definition != null else "-", str(direction)]
