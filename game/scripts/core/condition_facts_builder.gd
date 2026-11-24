class_name ConditionFactsBuilder
extends RefCounted
## 逻辑层：把 UnitState / InterruptContext 摊成条件语言要的事实快照（ARCHITECTURE §10）。
##
## 依据：A-12 —— systems/conditions **不认识** UnitState，所以「取事实」必须在 core 做。
## 本类就是那条单向边的入口：core 读自己的状态，摊成 shared 的值对象，递给纯函数求值器。
##
## 不做什么：不求值、不做判定。它只回答「此刻这些单位的状态是什么」。


## 一个单位的事实。self_unit 用来填相对标记（is_self / is_ally）。
static func unit_facts(unit: UnitState, self_unit: UnitState) -> ConditionFacts:
	if unit == null:
		return null
	var facts: ConditionFacts = ConditionFacts.new()
	facts.hp = unit.get_hp()
	facts.hp_max = unit.get_max_hp()
	facts.will = int(unit.get_will())
	facts.will_max = unit.get_will_max()
	facts.ap = unit.get_ap()
	facts.ap_max = 2
	facts.shield = unit.get_shield()
	facts.armor = unit.attributes.get_final(AttributeSet.ARMOR)
	facts.def = unit.attributes.get_final(AttributeSet.DEF)
	facts.is_active = unit.is_active()
	facts.is_downed = unit.is_downed()
	facts.is_dead = unit.is_dead()
	facts.is_crouched = unit.is_crouched()
	facts.on_overwatch = unit.is_on_overwatch()
	facts.is_retreating = unit.is_retreating()
	facts.is_self = unit == self_unit
	facts.is_ally = self_unit != null and unit.side == self_unit.side
	var ids: PackedStringArray = PackedStringArray()
	for hediff: HediffInstance in unit.get_hediffs():
		ids.append(hediff.definition.id)
	facts.hediffs = ids
	return facts


## 插入点上下文：self = 模块/技能的拥有者，source = 触发者，target = 受影响者。
## 缺的单位留 null —— 引用缺失槽位的规则会判 false（「槽位缺失 ≠ 命中」）。
static func for_interrupt(
	owner: UnitState,
	context: InterruptContext,
	unit_lookup: Callable
) -> ConditionContext:
	var out: ConditionContext = ConditionContext.new()
	out.self_facts = unit_facts(owner, owner)
	out.source_facts = unit_facts(_lookup(context.actor_id, unit_lookup), owner)
	out.target_facts = unit_facts(_lookup(context.subject_id, unit_lookup), owner)
	out.has_event_context = true
	out.interrupt_point = StringName(InterruptContext.point_name(context.point))
	return out


## 只有自己、没有事件的上下文（「技能按钮能不能点」这类判定）。
static func for_self(unit: UnitState) -> ConditionContext:
	return ConditionContext.single(unit_facts(unit, unit))


static func _lookup(unit_id: int, unit_lookup: Callable) -> UnitState:
	if unit_id < 0 or not unit_lookup.is_valid():
		return null
	return unit_lookup.call(unit_id) as UnitState
