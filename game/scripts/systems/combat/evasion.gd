class_name CombatEvasion
extends RefCounted
## 数据层公式：闪避率。纯函数，不持有状态，不引用表现层/逻辑层。
##
## 依据 doc/战棋战斗机制.md：
##   闪避概率 D% = DEF / (DEF + 40)
##   总闪避率   = D% + 掩体加成 - DEF_PEN
##
## 注意：DEF 只提供闪避，不提供减伤。DEF_PEN 是「减闪避百分点」，不是「减 DEF 数值」。
## 所有参数由 data/combat/balance.json 提供，本文件不含可调数值。


## 防御力带来的基础闪避率。DEF <= 0 时视为 0。
static func defense_evasion(defense: float, defense_softness: float) -> float:
	if defense <= 0.0:
		return 0.0
	return defense / (defense + defense_softness)


## 结算命中后的闪避判定概率。
## cover_bonus 与 defense_pen 都是「闪避百分点」（0.40 表示 40%）。
## 结果 clamp 到 [evasion_min, evasion_max]：穿透大于总闪避时截止到 min，不产生负闪避。
static func total_evasion(
	defense: float,
	cover_bonus: float,
	defense_pen: float,
	defense_softness: float,
	evasion_min: float,
	evasion_max: float,
	evasion_bonus: float = 0.0
) -> float:
	var raw: float = defense_evasion(defense, defense_softness) + cover_bonus - defense_pen \
		+ maxf(0.0, evasion_bonus)
	return clampf(raw, evasion_min, evasion_max)


## 命中侧需要乘的系数：(1 - 总闪避率)。
static func evasion_multiplier(
	defense: float,
	cover_bonus: float,
	defense_pen: float,
	defense_softness: float,
	evasion_min: float,
	evasion_max: float,
	evasion_bonus: float = 0.0
) -> float:
	return 1.0 - total_evasion(defense, cover_bonus, defense_pen, defense_softness, evasion_min, evasion_max, evasion_bonus)


## 掩体加成查表。掩体类型由棋盘层判定，本函数只做「类型 -> 加成」的数值映射。
static func cover_bonus_for(cover_kind: String, cover_full: float, cover_half: float) -> float:
	match cover_kind:
		"full":
			return cover_full
		"half":
			return cover_half
		_:
			return 0.0
