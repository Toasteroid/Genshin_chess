class_name CombatHitChance
extends RefCounted
## 逻辑层公式：命中率。纯函数，不持有状态，不引用表现层。
##
## 依据 doc/战棋战斗机制.md：
##   远程：distance <= 4   -> 命中侧系数 1.0
##         distance >  4   -> 命中侧系数 SHOOT^(distance-4)
##   近战：命中侧系数 = STRIKE
##   最终命中率 = 命中侧系数 × (1 - 总闪避率)
##
## distance 一律为「欧氏距离向下取整」的整数格距离（E4：floor）。
## 每把武器可用 accuracy_profile 覆写距离曲线（F 组），曲线表为空时走上面的标准公式。


## 两格之间的整数格距离：欧氏距离 floor 截断。
static func tiles_between(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var delta: Vector2 = Vector2(to_cell - from_cell)
	return int(floor(delta.length()))


## 标准距离曲线：4 格内必中，之后逐格乘 SHOOT。
static func range_multiplier(shoot: float, distance_tiles: int, free_range: int) -> float:
	if distance_tiles <= free_range:
		return 1.0
	return pow(clampf(shoot, 0.0, 1.0), float(distance_tiles - free_range))


## 带武器自定义曲线的距离系数。
## profile 元素格式：{"max_distance": int, "multiplier": float}，表示「距离 <= max_distance 时用 multiplier」。
## 超出曲线覆盖范围的距离回退到标准公式（例如狙击枪只在近距离写死，远距离仍吃 SHOOT 衰减）。
static func range_multiplier_with_profile(
	profile: Array,
	shoot: float,
	distance_tiles: int,
	free_range: int
) -> float:
	var sorted: Array = profile.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("max_distance", 0)) < int(b.get("max_distance", 0)))
	for entry: Dictionary in sorted:
		if distance_tiles <= int(entry.get("max_distance", 0)):
			return clampf(float(entry.get("multiplier", 1.0)), 0.0, 1.0)
	return range_multiplier(shoot, distance_tiles, free_range)


## 远程最终命中率。
static func ranged_hit_chance(
	shoot: float,
	distance_tiles: int,
	free_range: int,
	evasion_multiplier: float,
	accuracy_profile: Array = []
) -> float:
	var range_mult: float = range_multiplier_with_profile(accuracy_profile, shoot, distance_tiles, free_range)
	return clampf(range_mult * evasion_multiplier, 0.0, 1.0)


## 近战最终命中率。STRIKE 是固定百分比，不随距离变化。
static func melee_hit_chance(strike: float, evasion_multiplier: float) -> float:
	return clampf(strike, 0.0, 1.0) * evasion_multiplier


## 被敌方心控（心灵的终结）的命中惩罚：**每 1 点 WILL 降低 per_will 命中率**（绝对百分点）。
## 返回要减掉的百分点（钳制由调用方做）。参数来自数据面 CombatBalance.controlled_hit_penalty_per_will。
static func controlled_penalty(will: float, per_will: float) -> float:
	return maxf(0.0, will * per_will)
