class_name NetThrowAction
extends BattleAction
## 车尔尼【掷网】：向主武器射程内的一名敌人扔出渔网——必定命中（不投命中/闪避骰），
## 给目标挂【被困网中】（无法移动、最终闪避×0.5、下个自身回合整回合解网）。
## AP 2 或 1，立刻结束自身回合；每场战斗使用次数由 UnitState.skill_uses 记录（成功才扣）。
## 事件：ACTION_PERFORMED(unit=施放者, other=目标, 0, "net", [], skill_id)。

var caster: UnitState
var target: UnitState
var grid: GridState
var range_tiles: float = 0.0
var hediff_definition: HediffDefinition
var events: Array = []
var cost: ApEconomy.Cost = null
var rng: DeterministicRng = null
var rejected_reason: String = ""
var applied: bool = false


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_range_tiles: float,
	p_hediff: HediffDefinition,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_skill_id: StringName = &""
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	range_tiles = p_range_tiles
	hediff_definition = p_hediff
	events = p_events
	cost = p_cost
	skill_id = p_skill_id


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or hediff_definition == null:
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
	if target.has_hediff(str(hediff_definition.id)):
		_reject("already_netted")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("off_board")
		return null
	var distance: float = BoardMetrics.euclidean_tiles(caster_cell, target_cell)
	if distance > range_tiles + 0.0001:
		_reject("out_of_range")
		return null
	# 射程超过 1 格才要求视线（1 格 = 贴身投网，与近战同口径）
	if range_tiles > 1.0 and not CombatTargeting.can_be_targeted(
			caster_cell, target_cell, Callable(grid, "cell_kind_at")):
		_reject("no_line_of_sight")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	if not skill_id.is_empty() and caster.skill_uses_left(skill_id) == 0:
		_reject("no_uses_left")
		return null
	caster.spend_ap(effective_cost)
	target.apply_hediff(hediff_definition)
	applied = true
	if not skill_id.is_empty():
		caster.consume_skill_use(skill_id)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, 0.0,
		"net", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("NetThrowAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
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
	return "net_throw(u%d->u%d)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1]
