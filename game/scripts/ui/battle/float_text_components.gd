class_name FloatTextComponents
extends RefCounted
## 表现层：**飘字组件目录** —— 唯一词表：哪种战斗事件 → 显示哪种字。
##
## 新增一种飘字 = 在这里加一个组件函数（纯数据）；不用改 FloatTextLayer、不用改任何触发点。
## 颜色 / 字号 / 寿命全部住在组件里（以前散在 BattleFx 的 7 个 const + 8 个 if 分支）。
## 沿用 R-05 / T-106 / T11：0 伤害不出数字；开火伤害数字来自 SHOT_RESOLVED（每发一条）；
## 其余伤害事件（技能/近战/区域轰炸/反击/Hediff 等）的 DAMAGE_DEALT 必须在这里出字，
## 但攻击/火箭/借机攻击的 DAMAGE_DEALT 是逐发/齐射汇总的重复面，按 DEDUP_TEXTS 跳过，避免双跳。

## 全部组件 id（守卫测试枚举；新增组件必须同时进这里）
const TEXT_IDS: Array[StringName] = [
	&"damage", &"heal", &"armor_break", &"shield_break", &"shield_damage", &"downed", &"died", &"miss", &"overwatch",
	&"skill_use", &"block",
]

const DAMAGE_COLOR: Color = Color(1.0, 0.42, 0.35, 1.0)
const ARMOR_COLOR: Color = Color(0.95, 0.65, 0.25, 1.0)
const SHIELD_COLOR: Color = Color(0.45, 0.75, 1.0, 1.0)
## 护盾削减飘字：银灰色（与 HP 红色飘字对应；2026-12-20 用户口径）
const SHIELD_DAMAGE_COLOR: Color = Color(0.78, 0.80, 0.85, 1.0)
## 护甲完全吸收（BLOCK）飘字：银白色（用户 2026-12-21 口径；比银灰盾伤更亮、略偏冷白）
const BLOCK_COLOR: Color = Color(0.90, 0.92, 0.96, 1.0)
const DOWNED_COLOR: Color = Color(0.72, 0.68, 0.66, 1.0)
const DIED_COLOR: Color = Color(0.75, 0.25, 0.25, 1.0)
const MISS_COLOR: Color = Color(0.78, 0.80, 0.85, 1.0)
const HEAL_COLOR: Color = Color(0.45, 0.9, 0.5, 1.0)
## 技能施放：蓝字「技能：【技能名】」（任何单位用技能都飘）
const SKILL_COLOR: Color = Color(0.42, 0.78, 1.0, 1.0)

const OVERWATCH_TEXT: String = "OVERWATCH"
const OVERWATCH_COLOR: Color = Color(0.45, 0.82, 1.0, 1.0)
const OVERWATCH_OUTLINE: Color = Color(0.04, 0.05, 0.08, 0.95)
const OVERWATCH_FONT_SIZE: int = 11
const OVERWATCH_SECONDS: float = 1.2
## OVERWATCH 挂在血条上方（血量数字之上再高一层），不飘
const OVERWATCH_OFFSET: Vector2 = Vector2(0.0, -46.0)
## 已由 SHOT_RESOLVED 逐发/逐次飘字的开火事件文本：DAMAGE_DEALT 汇总额不再重复出字。
const DAMAGE_EVENT_DEDUP_TEXTS: Array[String] = ["attack", "rocket_burst", "opportunist"]


## 战斗事件 → 组件；返回 null = 这条事件不出字（0 伤害 / 不关心的事件）。
static func for_event(kind: int, amount: float, text: String) -> FloatTextComponent:
	match kind:
		BattleEvent.Kind.SHOT_RESOLVED:
			if amount > 0.0:
				return damage(amount)
			if text == "miss":
				return miss()
			return null
		BattleEvent.Kind.HEALED:
			if amount > 0.0:
				return heal(amount)
			return null
		BattleEvent.Kind.HEDIFF_DAMAGE:
			if amount > 0.0:
				return damage(amount)
			return null
		BattleEvent.Kind.DAMAGE_DEALT:
			# T11 飘字收口：技能/近战/区域/反击等非逐发开火伤害全部走飘字模块。
			if amount <= 0.0 or DAMAGE_EVENT_DEDUP_TEXTS.has(text):
				return null
			return damage(amount)
		BattleEvent.Kind.ARMOR_PIERCED:
			if amount > 0.0:
				return armor_break(amount)
			return null
		BattleEvent.Kind.SHIELD_BROKEN:
			return shield_break()
		BattleEvent.Kind.SHIELD_DAMAGED:
			if amount > 0.0:
				return shield_damage(amount)
			return null
		BattleEvent.Kind.ARMOR_BLOCKED:
			return block()
		BattleEvent.Kind.UNIT_DOWNED:
			return downed()
		BattleEvent.Kind.UNIT_DIED:
			return died()
		BattleEvent.Kind.SKILL_USED:
			if text.is_empty():
				return null
			return skill_use(text)
	return null


static func damage(amount: float) -> FloatTextComponent:
	return FloatTextComponent.make(&"damage", "-%d" % int(round(amount)), DAMAGE_COLOR)


static func heal(amount: float) -> FloatTextComponent:
	return FloatTextComponent.make(&"heal", "+%d" % int(round(amount)), HEAL_COLOR)


static func armor_break(amount: float) -> FloatTextComponent:
	return FloatTextComponent.make(&"armor_break", "破甲 -%d" % int(round(amount)), ARMOR_COLOR)


static func shield_break() -> FloatTextComponent:
	return FloatTextComponent.make(&"shield_break", "破盾", SHIELD_COLOR)


static func shield_damage(amount: float) -> FloatTextComponent:
	return FloatTextComponent.make(&"shield_damage", "-%d" % int(round(amount)), SHIELD_DAMAGE_COLOR)


static func downed() -> FloatTextComponent:
	return FloatTextComponent.make(&"downed", "倒地", DOWNED_COLOR)


static func died() -> FloatTextComponent:
	return FloatTextComponent.make(&"died", "阵亡", DIED_COLOR)


static func miss() -> FloatTextComponent:
	return FloatTextComponent.make(&"miss", "MISS", MISS_COLOR)


## 伤害被护甲完全吸收：银白色 BLOCK（与 MISS 同走飘字层，不走任何旁路绘制）
static func block() -> FloatTextComponent:
	return FloatTextComponent.make(&"block", "BLOCK", BLOCK_COLOR)


## 任何单位使用技能：蓝字「技能：【技能名】」（名字由表现层解析后传进来）。
static func skill_use(display_name: String) -> FloatTextComponent:
	return FloatTextComponent.make(&"skill_use", "技能：【%s】" % display_name, SKILL_COLOR)


static func overwatch(seconds: float = OVERWATCH_SECONDS) -> FloatTextComponent:
	var component: FloatTextComponent = FloatTextComponent.make(&"overwatch", OVERWATCH_TEXT, OVERWATCH_COLOR)
	component.outline_color = OVERWATCH_OUTLINE
	component.font_size = OVERWATCH_FONT_SIZE
	component.lifetime = maxf(seconds, 0.05)
	component.rise_speed = 0.0
	component.spawn_offset = OVERWATCH_OFFSET
	return component


## 每种组件一个样本（守卫测试：9 个 id 都能造出来、文案非空、id 与 TEXT_IDS 一一对应）。
static func samples() -> Array[FloatTextComponent]:
	var out: Array[FloatTextComponent] = []
	out.append(damage(1.0))
	out.append(heal(1.0))
	out.append(armor_break(1.0))
	out.append(shield_break())
	out.append(shield_damage(2.0))
	out.append(downed())
	out.append(died())
	out.append(miss())
	out.append(overwatch())
	out.append(skill_use("绷带"))
	out.append(block())
	return out
