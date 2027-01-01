class_name TargetAreaDamageAction
extends BattleAction
## 通用动作：对施放者周围指定切比雪夫范围内的**所有可破坏道具/高价值物品**造成固定伤害。
## 第六章【范围扫击】：8 格邻域、每件 5 点（不含自身格）。AP / 是否结束回合由 cost 决定。
## 无目标时拒绝且不扣 AP（不静默：push_warning + rejected 事件，UI 可读 rejected_reason）。

var caster: UnitState
var grid: GridState = null
var targets: TargetState = null
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var damage: int = 5
var range_tiles: int = 1
var include_self: bool = false
var rejected_reason: String = ""
## 本次实际被打到的格（行优先顺序，供测试/日志）
var hit_cells: Array[Vector2i] = []


func _init(p_caster: UnitState, p_grid: GridState, p_targets: TargetState,
		p_events: Array = [], p_cost: ApEconomy.Cost = null, p_label: String = "",
		p_damage: int = 5, p_range: int = 1, p_include_self: bool = false) -> void:
	caster = p_caster
	grid = p_grid
	targets = p_targets
	events = p_events
	cost = p_cost
	skill_label = p_label
	damage = p_damage
	range_tiles = maxi(1, p_range)
	include_self = p_include_self


func _candidate_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if caster == null or grid == null:
		return out
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	if origin.x < 0:
		return out
	for dy: int in range(-range_tiles, range_tiles + 1):
		for dx: int in range(-range_tiles, range_tiles + 1):
			if dx == 0 and dy == 0 and not include_self:
				continue
			var cell: Vector2i = origin + Vector2i(dx, dy)
			if grid.is_inside(cell):
				out.append(cell)
	return out


func step() -> InterruptContext:
	if caster == null or grid == null or targets == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if damage <= 0:
		_reject("no_rule_data")
		return null
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _candidate_cells():
		if targets.has(cell):
			cells.append(cell)
	if cells.is_empty():
		_reject("no_target_in_area")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)
	for cell: Vector2i in cells:
		var target_tier: String = targets.tier(cell)
		var target_score: int = targets.score_of(cell)
		var target_hp: int = targets.hp(cell)
		var destroyed: bool = targets.damage(cell, damage)
		hit_cells.append(cell)
		if destroyed:
			ValuableDestroyedEvents.append_destroyed(events, caster.unit_id, cell,
				target_tier, target_score, target_hp, skill_label)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(hit_cells.size()),
		"target_sweep", [], skill_label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(p_reason: String) -> void:
	rejected_reason = p_reason
	push_warning("TargetAreaDamageAction rejected: %s（caster=%s）" % [p_reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + p_reason))


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "target_sweep(u%d x%d)" % [caster.unit_id if caster != null else -1, damage]
