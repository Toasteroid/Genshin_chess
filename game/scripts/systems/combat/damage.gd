class_name CombatDamage
extends RefCounted
## 逻辑层公式：伤害链。纯函数，不持有状态，不引用表现层。
##
## 依据 doc/战棋战斗机制.md：
##   输出端 = ATTACK × (1 + DMGMUL) + DMGPLUS
##   防御端 = 输出端 × (1 - SHOOT_DIM 或 STRIKE_DIM) - ARMOR
##   最终伤害下限 0（A1：允许为 0，护甲/减伤可完全吸收）
##
## 判定顺序由外部编排：命中 -> 闪避 -> 本文件的伤害链 -> 护盾 -> HP。
## 碎甲在「整次攻击的伤害全部结算完毕之后」才生效（E1），因此本文件不改护甲。


## 输出端：攻击方增益后的基础伤害。
static func output(attack: float, dmg_mul: float, dmg_plus: float) -> float:
	return attack * (1.0 + dmg_mul) + dmg_plus


## 最终伤害。dim 为被攻击方对应的减伤率（远程用 SHOOT_DIM，近战用 STRIKE_DIM）。
static func final_damage(
	attack: float,
	dmg_mul: float,
	dmg_plus: float,
	dim: float,
	armor: float,
	damage_floor: float
) -> float:
	var raw: float = output(attack, dmg_mul, dmg_plus)
	var after_dim: float = raw * (1.0 - clampf(dim, 0.0, 1.0))
	var after_armor: float = after_dim - maxf(armor, 0.0)
	return maxf(after_armor, damage_floor)


## 本次伤害是否被护甲**完全吸收**（BLOCK 飘字判定，唯一公式）：
## 减伤后仍有正伤害（> damage_floor），但护甲把它压到下限（0）；减伤/免疫把伤害变 0 不算护甲格挡。
static func fully_absorbed_by_armor(attack: float, dmg_mul: float, dmg_plus: float,
		dim: float, armor: float, damage_floor: float) -> bool:
	var after_dim: float = output(attack, dmg_mul, dmg_plus) * (1.0 - clampf(dim, 0.0, 1.0))
	var armor_value: float = maxf(armor, 0.0)
	if armor_value <= 0.0 or after_dim <= 0.0:
		return false
	var final_value: float = maxf(after_dim - armor_value, damage_floor)
	return final_value <= 0.0 and after_dim > maxf(damage_floor, 0.0)


## 碎甲：本场战斗永久降低护甲，不可削到负数（A3）。
static func apply_armor_pierce(armor: float, pierce_sum: float) -> float:
	return maxf(0.0, armor - maxf(pierce_sum, 0.0))


## 把已算好的最终伤害分摊到「护盾 -> HP」（SHIELD 在 HP 之前承伤，扣减方式一致）。
## 返回 [护盾剩余, HP 剩余, 溢出到 HP 的伤害]。
static func apply_to_shield_and_hp(shield: float, hp: float, amount: float) -> Array[float]:
	var dealt: float = maxf(amount, 0.0)
	var shield_after: float = maxf(0.0, shield - dealt)
	var overflow: float = maxf(0.0, dealt - maxf(shield, 0.0))
	return [shield_after, maxf(0.0, hp - overflow), overflow]
