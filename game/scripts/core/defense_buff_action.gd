class_name DefenseBuffAction
extends BattleAction
## 敌方【防御强化】：自身 + 直线距离最近的一名友军 DEF+2（Hediff 数值来自数据）。
## 只做：校验 → 扣 AP → apply_hediff → 冷却/事件；不写公式。

var caster: UnitState
var targets: Array[UnitState] = []
var definition: HediffDefinition
var cost: ApEconomy.Cost
var events: Array = []
var skill_id: StringName = &""
var cooldown: int = 0
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_targets: Array[UnitState],
	p_definition: HediffDefinition,
	p_cost: ApEconomy.Cost,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0
) -> void:
	caster = p_caster
	targets = p_targets
	definition = p_definition
	cost = p_cost
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or definition == null:
		_reject("no_hediff")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	for target: UnitState in targets:
		if target == null or not target.is_active():
			continue
		target.apply_hediff(definition)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(targets.size()),
		"skill:defense"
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
	return "defense_buff(%s)" % (definition.id if definition != null else "-")
