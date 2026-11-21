class_name CombatShield
extends RefCounted
## 逻辑层公式：护盾。纯函数，不持有状态，不引用表现层。
##
## 依据 P0-4（已确认）：
##   技能给盾时  shield_new = max(shield_old, min(shield_old + grant, cap_max))
##   即：技能只能把盾补高，永远不压低已有的护具盾；补高时不超过「该单位拥有的盾技能中最高的上限」。
##
## 用例对照：
##   护具 70 + 钟离(60/60) -> 70   （白放，不被压低）
##   护具 30 + 钟离(60/60) -> 60
##   护具  0 + 莱依拉(45/45) -> 45
##   护具  0 + 莱依拉45 + 蓝砚50 + 钟离60 -> 60
##   护具  0 + 莱依拉45 + 蓝砚50 -> 50
##   盾 20   + 钟离(60/60) -> 60   （可反复补盾）
##   护具 55 + 蓝砚(50/50) -> 55   （白放）
##
## 护盾不受碎甲影响（碎甲只降 ARMOR），护具盾入场给满、掉完不恢复。


## 该单位当前可用的护盾上限：取所有盾技能上限中的最高值。无盾技能时为 0。
static func cap_from(shield_skill_caps: Array) -> float:
	var highest: float = 0.0
	for cap: float in shield_skill_caps:
		highest = maxf(highest, cap)
	return highest


## 施加一次技能护盾，返回新的护盾值。
static func apply_skill_shield(shield_old: float, grant: float, cap_max: float) -> float:
	var raised: float = minf(shield_old + maxf(grant, 0.0), cap_max)
	return maxf(shield_old, raised)


## 扣除护盾，返回剩余护盾（不会为负）。
static func absorb(shield_current: float, amount: float) -> float:
	return maxf(0.0, shield_current - maxf(amount, 0.0))
