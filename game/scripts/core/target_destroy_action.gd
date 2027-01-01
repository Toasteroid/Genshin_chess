class_name TargetDestroyAction
extends BattleAction
## 通用动作：无视 HP 直接摧毁**身旁 8 格内 1 个可破坏道具/高价值物品**。
## 第六章【狂野打击】的唯一结算动作；不新建命中链、不算伤害公式。
## 事件：TARGET_DESTROYED + VALUABLE_DESTROYED（经 ValuableDestroyedEvents 统一出口）。

var caster: UnitState
var cell: Vector2i = Vector2i(-1, -1)
var grid: GridState = null
var targets: TargetState = null
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var rejected_reason: String = ""


func _init(p_caster: UnitState, p_cell: Vector2i, p_grid: GridState, p_targets: TargetState,
		p_events: Array = [], p_cost: ApEconomy.Cost = null, p_label: String = "") -> void:
	caster = p_caster
	cell = p_cell
	grid = p_grid
	targets = p_targets
	events = p_events
	cost = p_cost
	skill_label = p_label


## 选格合法性（动作层唯一判定；UI 候选高亮只做同口径预检）
func reject_reason() -> String:
	if caster == null or grid == null or targets == null:
		return "no_rule_context"
	if not caster.is_active():
		return "not_active"
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	if origin.x < 0:
		return "caster_off_board"
	if cell.x < 0 or not grid.is_inside(cell):
		return "cell_invalid"
	var delta: Vector2i = cell - origin
	if maxi(absi(delta.x), absi(delta.y)) != 1:
		return "not_adjacent"
	if not targets.has(cell):
		return "no_target"
	return ""


func step() -> InterruptContext:
	var reason: String = reject_reason()
	if not reason.is_empty():
		_reject(reason)
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)
	var destroyed_tier: String = targets.tier(cell)
	var destroyed_score: int = targets.score_of(cell)
	var destroyed_hp: int = targets.hp(cell)
	if not targets.destroy(cell):
		_reject("destroy_failed")
		return null
	ValuableDestroyedEvents.append_destroyed(events, caster.unit_id, cell,
		destroyed_tier, destroyed_score, destroyed_hp, skill_label)
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(p_reason: String) -> void:
	rejected_reason = p_reason
	push_warning("TargetDestroyAction rejected: %s（caster=%s cell=%s）" % [p_reason, str(caster), str(cell)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + p_reason))


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "target_destroy(u%d -> %s)" % [caster.unit_id if caster != null else -1, str(cell)]
