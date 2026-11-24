class_name ConditionContext
extends RefCounted
## 数据层（零出边）：一次条件判定的**上下文** —— 三个角色槽位 + 事件上下文。
##
## 依据：2026-11-23 用户补强（「某角色技能开启时」是跨单位的，事实词表要能表达「别人」）。
##
## 三个槽位（命名与 Godot 的 signal 参数一致，读配置时不用换脑子）：
##   self   —— 这条规则/技能/台词的**主人**（「我自己」）
##   source —— 事件的**施动者**（谁开的技能、谁打的人）
##   target —— 事件的**对象**（被打的人、技能的目标）
##
## 槽位可以缺失（null）。引用缺失槽位的规则一律判 false —— 与「事实缺失 ≠ 命中」同一条口径。
##
## 事件上下文（event_kind / damage / …）描述的是**事件本身**，不是某个单位的状态，
## 因此它不接受 target 字段（校验期会报错）。
##
## 不做什么：不读文件、不认 Node、不组装事实（那是 core/condition_facts_builder 的事）。

const TARGET_SELF: StringName = &"self"
const TARGET_SOURCE: StringName = &"source"
const TARGET_TARGET: StringName = &"target"
const TARGETS: Array[StringName] = [TARGET_SELF, TARGET_SOURCE, TARGET_TARGET]
## compare 不写 target 时的默认槽位：规则的主人自己。
const DEFAULT_TARGET: StringName = TARGET_SELF

## 事件上下文类 fact：只有事件里才有值，且**不接受** target。
const EVENT_VOCABULARY: Array[StringName] = [
	&"event_kind", &"damage", &"is_kill", &"skill_id", &"hediff_id", &"interrupt_point",
]

var self_facts: ConditionFacts = null
var source_facts: ConditionFacts = null
var target_facts: ConditionFacts = null

var has_event_context: bool = false
## 取值见 BattleEvent.kind_name() 的输出（DAMAGE / DOWNED / DIED / ACTION / LINE …）
var event_kind: StringName = &""
var damage: float = 0.0
var is_kill: bool = false
var skill_id: StringName = &""
var hediff_id: StringName = &""
## 触发这次判定的插入点名（InterruptContext.point_name()，例如 "MOVE_TILE"）。
## 与 event_kind 分开：event_kind 是战斗事件的名字，interrupt_point 是插入点的名字。
var interrupt_point: StringName = &""


## 只有「自己」的上下文（技能按钮可用性这类判定用）。
static func single(self_f: ConditionFacts) -> ConditionContext:
	var context: ConditionContext = ConditionContext.new()
	context.self_facts = self_f
	return context


static func is_known_target(name: StringName) -> bool:
	return TARGETS.has(name)


static func is_event_fact(fact: StringName) -> bool:
	return EVENT_VOCABULARY.has(fact)


static func is_known_fact(fact: StringName) -> bool:
	return ConditionFacts.is_known(fact) or is_event_fact(fact)


## 取某个槽位的事实快照；槽位缺失返回 null（调用方据此判 false）。
func facts_for(target: StringName) -> ConditionFacts:
	match target:
		TARGET_SELF:
			return self_facts
		TARGET_SOURCE:
			return source_facts
		TARGET_TARGET:
			return target_facts
	return null


func has_target(target: StringName) -> bool:
	return facts_for(target) != null


## 事件类 fact 取值。没有事件上下文或未知 fact 返回 null。
func event_value_of(fact: StringName) -> Variant:
	if not has_event_context:
		return null
	match fact:
		&"event_kind":
			return event_kind
		&"damage":
			return damage
		&"is_kill":
			return is_kill
		&"skill_id":
			return skill_id
		&"hediff_id":
			return hediff_id
		&"interrupt_point":
			return interrupt_point
	return null


func describe() -> String:
	var parts: Array[String] = []
	for target: StringName in TARGETS:
		var facts: ConditionFacts = facts_for(target)
		parts.append("%s=%s" % [target, facts.describe() if facts != null else "<缺失>"])
	if has_event_context:
		parts.append("event=%s dmg=%.1f kill=%s skill=%s" % [
			event_kind, damage, str(is_kill), str(skill_id),
		])
	else:
		parts.append("event=<无>")
	return " | ".join(parts)
