class_name SplitterFormula
extends RefCounted
## 维萨戈【分裂人】的伤害公式（纯函数，参数来自 CombatBalance/单位属性）。
##
## 依据 doc/人物技能/精英NPC/维萨戈·彼得罗夫三世.md：
##   两段，每段 6 点；第一段**无视 DEF 与闪避**（DEF 只提供闪避），但仍可被护甲减免、被护盾格挡；
##   第二段为普通伤害（吃减伤率与护甲）。
## 本文件只算「每段的最终伤害」，命中/闪避判定由调用方负责（第一段恒定命中）。

const SEGMENTS: int = 2
const PER_SEGMENT: int = 6


## 第一段：无视 DEF/闪避 → 减伤率按 0 计，护甲照常。
static func first_damage(dmg_mul: float, dmg_plus: float, armor: float, damage_floor: float) -> float:
	return CombatDamage.final_damage(float(PER_SEGMENT), dmg_mul, dmg_plus, 0.0, armor, damage_floor)


## 第二段：普通伤害（近距离近战：吃 STRIKE_DIM 与护甲）。
static func second_damage(dmg_mul: float, dmg_plus: float, strike_dim: float, armor: float, damage_floor: float) -> float:
	return CombatDamage.final_damage(float(PER_SEGMENT), dmg_mul, dmg_plus, strike_dim, armor, damage_floor)


## 第二段命中率：STRIKE × (1 - 总闪避)。公式留在 systems/combat，UI 只调用结果。
static func second_hit_chance(strike: float, defender_def: float, balance: CombatBalance) -> float:
	var evasion: float = CombatEvasion.total_evasion(
		defender_def, 0.0, 0.0,
		balance.defense_softness, balance.evasion_min, balance.evasion_max)
	return CombatHitChance.melee_hit_chance(strike, 1.0 - evasion)
