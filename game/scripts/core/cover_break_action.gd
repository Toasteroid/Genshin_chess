class_name CoverBreakAction
extends BattleAction
## 通用动作：打碎施放者身旁 8 格内所有**全身掩体**（IMPASSABLE_COVER，不含门/半身掩体/纯障碍），
## 并顺带对身旁 8 格内所有可破坏道具/高价值物品造成固定伤害（第六章【破坏打击】：道具 1 点）。
## 掩体格子的唯一写入口是 GridState.break_cover（同时发 cover_destroyed 给 MapView 擦贴图）。
## 无掩体且无可破坏道具时拒绝且不扣 AP（不静默）。

const OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]

var caster: UnitState
var grid: GridState = null
var targets: TargetState = null
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var damage_to_targets: int = 1
var rejected_reason: String = ""
var broken_cells: Array[Vector2i] = []
var hit_target_cells: Array[Vector2i] = []


func _init(p_caster: UnitState, p_grid: GridState, p_targets: TargetState,
		p_events: Array = [], p_cost: ApEconomy.Cost = null, p_label: String = "",
		p_damage_to_targets: int = 1) -> void:
	caster = p_caster
	grid = p_grid
	targets = p_targets
	events = p_events
	cost = p_cost
	skill_label = p_label
	damage_to_targets = maxi(1, p_damage_to_targets)


func _adjacent_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if caster == null or grid == null:
		return out
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	if origin.x < 0:
		return out
	for offset: Vector2i in OFFSETS:
		var cell: Vector2i = origin + offset
		if grid.is_inside(cell):
			out.append(cell)
	return out


func step() -> InterruptContext:
	if caster == null or grid == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	var cover_cells: Array[Vector2i] = []
	var target_cells: Array[Vector2i] = []
	for cell: Vector2i in _adjacent_cells():
		if not grid.is_door(cell) and grid.get_cell_kind(cell) == CellKind.Type.IMPASSABLE_COVER:
			cover_cells.append(cell)
		if targets != null and targets.has(cell):
			target_cells.append(cell)
	if cover_cells.is_empty() and target_cells.is_empty():
		_reject("nothing_to_break")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)
	for cell: Vector2i in cover_cells:
		if grid.break_cover(cell):
			broken_cells.append(cell)
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, 0.0,
				"cover_broken", [cell], skill_label))
		else:
			push_warning("CoverBreakAction: 掩体破坏失败 %s（校验通过后仍失败）" % str(cell))
	for cell: Vector2i in target_cells:
		var target_tier: String = targets.tier(cell)
		var target_score: int = targets.score_of(cell)
		var target_hp: int = targets.hp(cell)
		var destroyed: bool = targets.damage(cell, damage_to_targets)
		hit_target_cells.append(cell)
		if destroyed:
			ValuableDestroyedEvents.append_destroyed(events, caster.unit_id, cell,
				target_tier, target_score, target_hp, skill_label)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1,
		float(broken_cells.size()), "cover_break_done", [], skill_label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(p_reason: String) -> void:
	rejected_reason = p_reason
	push_warning("CoverBreakAction rejected: %s（caster=%s）" % [p_reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + p_reason))


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "cover_break(u%d)" % [caster.unit_id if caster != null else -1]
