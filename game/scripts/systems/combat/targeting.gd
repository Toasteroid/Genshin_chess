class_name CombatTargeting
extends RefCounted
## 逻辑层：可选中性与掩体加成。纯函数，不持有状态，不引用表现层。
##
## 依据 P0-Ⅲ / P0-Ⅳ（已确认）：
##   1. 可选中 = LoS 畅通  或  目标处于探身状态（探身时无视 LoS 阻挡）
##   2. +20%：目标紧邻可通过掩体格，且该格在射线中间段上（可通过掩体不挡视线）
##   3. +40%：目标处于探身状态，且紧邻位于射线中间段上的不可通过掩体格
##   4. 多个掩体同时满足 -> 取最高值，不叠加
##   5. 「位于射线上」= 该格在起点与终点的 Bresenham 中间段内（不含两端）
##
## 探身状态 = 该单位正处于「监视」中（跨回合火力压制）。自己回合开火不产生探身。
## 用 Callable 读取格子类型，本模块不依赖 GridState，保持无状态。


const _NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]


## 找出目标身边、位于射线上、加成最高的掩体。没有则 kind = OPEN、cell = (-1,-1)。
## 返回 { kind: int, cell: Vector2i } —— UI-11 要标出「是哪一格掩体」，只给类型不够。
static func best_cover(
	attacker_cell: Vector2i,
	target_cell: Vector2i,
	cell_kind_of: Callable
) -> Dictionary:
	var none: Dictionary = {"kind": CellKind.Type.OPEN, "cell": Vector2i(-1, -1)}
	var between: Array[Vector2i] = CombatLineOfSight.cells_between(attacker_cell, target_cell)
	if between.is_empty():
		return none

	var best: Dictionary = none
	for offset: Vector2i in _NEIGHBOR_OFFSETS:
		var neighbor: Vector2i = target_cell + offset
		if not between.has(neighbor):
			continue
		var kind: int = int(cell_kind_of.call(neighbor))
		if not CellKind.is_cover(kind):
			continue
		if kind == CellKind.Type.IMPASSABLE_COVER:
			return {"kind": kind, "cell": neighbor}
		best = {"kind": kind, "cell": neighbor}
	return best


## 只要类型时的便捷入口（保持既有调用方不变）。
static func best_cover_kind(
	attacker_cell: Vector2i,
	target_cell: Vector2i,
	cell_kind_of: Callable
) -> int:
	return int(best_cover(attacker_cell, target_cell, cell_kind_of)["kind"])


## 目标能否被该攻击者选中。
static func can_be_targeted(
	attacker_cell: Vector2i,
	target_cell: Vector2i,
	cell_kind_of: Callable,
	target_is_exposed: bool
) -> bool:
	if target_is_exposed:
		return true
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(cell_kind_of.call(cell)))
	return CombatLineOfSight.has_clear_los(attacker_cell, target_cell, blocking)


## 目标从该攻击者处获得的掩体闪避加成（0.0 / half_bonus / full_bonus）。
## 未探身且被不可通过掩体挡住的目标根本不可选中，此时加成无意义，返回 0。
static func cover_bonus(
	attacker_cell: Vector2i,
	target_cell: Vector2i,
	cell_kind_of: Callable,
	target_is_exposed: bool,
	full_bonus: float,
	half_bonus: float
) -> float:
	match best_cover_kind(attacker_cell, target_cell, cell_kind_of):
		CellKind.Type.IMPASSABLE_COVER:
			return full_bonus if target_is_exposed else 0.0
		CellKind.Type.PASSABLE_COVER:
			return half_bonus
		_:
			return 0.0
