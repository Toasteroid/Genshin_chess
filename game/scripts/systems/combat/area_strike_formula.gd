class_name AreaStrikeFormula
extends RefCounted
## 延迟区域轰炸（燃烧羽翼等）的公用纯函数：
##   · cells_for：5x5 去四角 = 21 格（可参数化为任意半径 / 是否去角）
##   · damage：必中，但伤害端与 AttackResolver 同口径
##     （攻方 DMGMUL / DMGPLUS → 防方 SHOOT_DIM（远程）→ ARMOR → damage_floor）。
## 必中 = 不看命中/闪避/掩体（本作掩体只作用于命中端）；防御端的减伤与护甲照常。
## 不引用 core/systems 其它类（只吃数值参数，保持 systems/combat 不依赖 core 的规则）。

static func cells_for(center: Vector2i, radius: int = 2, skip_corners: bool = true) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius < 0:
		return out
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if skip_corners and absi(dx) == radius and absi(dy) == radius:
				continue
			out.append(center + Vector2i(dx, dy))
	return out


static func damage(base: float, dmg_mul: float, dmg_plus: float, shoot_dim: float, armor: float, damage_floor: float) -> float:
	return CombatDamage.final_damage(base, dmg_mul, dmg_plus, shoot_dim, armor, damage_floor)
