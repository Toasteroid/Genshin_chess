class_name MiddleFingerAction
extends BattleAction
## 马克西姆【竖中指】：目标为副武器射程内的一名单位（敌我均可，不含自己；不可被攻击的敌人不可选）。
## 成功率 = 60% + 自身 WILL×1% − 敌方 WILL×1%（目标为友军时不扣敌方项）；clamp 0..100%。
## 成功：目标挂嘲讽标记（其下一个自己回合开始前由 TauntMoveAction 移动到马克西姆周围 8 格最近空格），
## 马克西姆「下 1 次攻击总闪避率 +60%」。失败：只留事件（taunt_fail）。AP 2 或 1，立刻结束回合。
## 事件：ACTION_PERFORMED(unit=马克西姆, other=目标, amount=成功率, text="taunt_ok"/"taunt_fail", tag=skill_id)。

var caster: UnitState
var target: UnitState
var grid: GridState
var range_tiles: int = -1
var rng: DeterministicRng = null
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var success: bool = false
var chance: float = 0.0
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_range_tiles: int,
	p_rng: DeterministicRng,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_label: String = ""
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	range_tiles = p_range_tiles
	rng = p_rng
	events = p_events
	cost = p_cost
	skill_label = p_label


static func success_chance(caster_will: float, target_will: float, target_is_enemy: bool) -> float:
	var value: float = 0.60 + caster_will * 0.01 - (target_will * 0.01 if target_is_enemy else 0.0)
	return clampf(value, 0.0, 1.0)


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or rng == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active() or not target.is_active():
		_reject("not_active")
		return null
	if target.unit_id == caster.unit_id:
		_reject("self_target")
		return null
	var is_enemy: bool = target.side != caster.side
	if is_enemy and not target.can_be_targeted():
		_reject("untargetable")
		return null
	if range_tiles < 0:
		_reject("no_sidearm")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("off_board")
		return null
	if BoardMetrics.euclidean_tiles(caster_cell, target_cell) > range_tiles:
		_reject("out_of_range")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	chance = success_chance(
		caster.attributes.get_final(AttributeSet.WILL),
		target.attributes.get_final(AttributeSet.WILL),
		is_enemy)
	success = rng.roll_chance(chance)
	if success:
		target.set_taunt(caster.unit_id, skill_label)
		caster.grant_next_attack_evasion(0.60)
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance,
			"taunt_ok", [], skill_label))
	else:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance,
			"taunt_fail", [], skill_label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("MiddleFingerAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "middle_finger(u%d->u%d %s)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1,
		"ok" if success else "fail"]
