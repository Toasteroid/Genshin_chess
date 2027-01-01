class_name BattleEvent
extends RefCounted
## 逻辑层：战斗事件（逻辑层 → 表现层的唯一出口）。
##
## 依据 B 方案（用户已确认）：
##   逻辑层只负责把「发生了什么」塞进事件队列，然后立刻返回。
##   表现层自己从队列里取事件、自己 await 动画与台词气泡。
##   逻辑层里不出现任何 await，也不知道 UI 的存在。
##
## 台词气泡也走这一条路：逻辑层只发 LINE_TRIGGER，要不要停顿由表现层决定。


enum Kind {
	ROUND_START,
	ROUND_END,
	TURN_START,
	TURN_END,
	ACTION_PERFORMED,
	MOVED,
	DAMAGE_DEALT,
	SHOT_RESOLVED,
	HEDIFF_DAMAGE,
	HEALED,
	UNIT_DOWNED,
	UNIT_DIED,
	UNIT_EVACUATED,
	UNIT_RETREATED,
	FORCED_RETREAT,
	SHIELD_BROKEN,
	ARMOR_PIERCED,
	OVERWATCH_SET,
	OVERWATCH_TRIGGERED,
	LINE_TRIGGER,
	TARGET_DESTROYED,
	BATTLE_OVER,
	SKILL_USED,
	REVEALED,
	AREA_STRIKE,
	SHIELD_DAMAGED,
	ARMOR_BLOCKED,
	# 多格 / 特殊部位 BOSS 预留（ARCHITECTURE.md §9.4）：部位受损 / 部位被打空。追加在末尾，老枚举值不变。
	PART_DAMAGED,
	PART_DESTROYED,
	# 第六章「作乱」：高价值物品被摧毁（amount=得分，text=品级 A~E，tag=技能 id）。追加在末尾。
	VALUABLE_DESTROYED,
}


var kind: int = Kind.ACTION_PERFORMED
## 事件主体（谁做的 / 谁受影响）
var unit_id: int = -1
## 事件的另一方（被攻击者 / 被目击者等），无则 -1
var other_id: int = -1
## 数值（伤害量 / WILL 变化量 / 削甲量…）
var amount: float = 0.0
## 文本（台词 ID / 原因说明）
var text: String = ""
## 区域事件携带的格子（目前只有 AREA_STRIKE 用；空 = 普通事件）。
## 表现层可据此在整片区域播爆炸/预警；旧事件默认空数组，不改变任何既有行为。
var cells: Array = []
## 归属标签（可选）：技能事件写 skill_id；TARGET_DESTROYED 写触发槽位（main/secondary/melee）。
## 剧本 event_count 用它区分「哪个技能/哪个槽位造成的事件」；旧事件默认空串。
var tag: String = ""


static func make(
	p_kind: int,
	p_unit_id: int = -1,
	p_other_id: int = -1,
	p_amount: float = 0.0,
	p_text: String = "",
	p_cells: Array = [],
	p_tag: String = ""
) -> BattleEvent:
	var event: BattleEvent = BattleEvent.new()
	event.kind = p_kind
	event.unit_id = p_unit_id
	event.other_id = p_other_id
	event.amount = p_amount
	event.text = p_text
	event.cells = p_cells.duplicate()
	event.tag = p_tag
	return event


static func kind_name(p_kind: int) -> String:
	match p_kind:
		Kind.ROUND_START: return "ROUND_START"
		Kind.ROUND_END: return "ROUND_END"
		Kind.TURN_START: return "TURN_START"
		Kind.TURN_END: return "TURN_END"
		Kind.ACTION_PERFORMED: return "ACTION"
		Kind.MOVED: return "MOVED"
		Kind.DAMAGE_DEALT: return "DAMAGE"
		Kind.SHOT_RESOLVED: return "SHOT"
		Kind.HEDIFF_DAMAGE: return "HEDIFF_DMG"
		Kind.HEALED: return "HEAL"
		Kind.UNIT_DOWNED: return "DOWNED"
		Kind.UNIT_DIED: return "DIED"
		Kind.UNIT_EVACUATED: return "EVACUATED"
		Kind.UNIT_RETREATED: return "RETREATED"
		Kind.FORCED_RETREAT: return "FORCED_RETREAT"
		Kind.SHIELD_BROKEN: return "SHIELD_BROKEN"
		Kind.ARMOR_PIERCED: return "ARMOR_PIERCED"
		Kind.OVERWATCH_SET: return "OVERWATCH_SET"
		Kind.OVERWATCH_TRIGGERED: return "OVERWATCH_TRIGGERED"
		Kind.LINE_TRIGGER: return "LINE"
		Kind.TARGET_DESTROYED: return "TARGET_DESTROYED"
		Kind.BATTLE_OVER: return "BATTLE_OVER"
		Kind.SKILL_USED: return "SKILL"
		Kind.REVEALED: return "REVEALED"
		Kind.AREA_STRIKE: return "AREA_STRIKE"
		Kind.SHIELD_DAMAGED: return "SHIELD_DAMAGED"
		Kind.ARMOR_BLOCKED: return "BLOCK"
		Kind.PART_DAMAGED: return "PART_DAMAGED"
		Kind.PART_DESTROYED: return "PART_DESTROYED"
		Kind.VALUABLE_DESTROYED: return "VALUABLE_DESTROYED"
		_: return "UNKNOWN"


func describe() -> String:
	var parts: Array[String] = [kind_name(kind)]
	if unit_id >= 0:
		parts.append("u%d" % unit_id)
	if other_id >= 0:
		parts.append("->u%d" % other_id)
	if amount != 0.0:
		parts.append("%.1f" % amount)
	if not text.is_empty():
		parts.append(text)
	return ":".join(parts)
