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
		# 半掩体只对正上/正下/正左/正右相邻生效；对角贴不算（用户 2026-11-27）
		if offset.x != 0 and offset.y != 0:
			continue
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
##
## **R-14 修正（2026-11-22，用户实机报「红线却打中」）**：以前只要 `target_is_exposed`（= 在监视中）
## 就直接 `return true`，等于「监视者可以被隔墙打」——瞄准线红成一片，子弹照样飞过去。
## 正确的是：**探身不改变「能不能被看到」这件事，只改变「看哪一格」**。
## 调用方传进来的 `target_los_cell` 本来就已经是判定位置（探身时是掩体外侧那格，R-47），
## 所以这里只做一件事：**从攻击方到这一格有没有 LoS**。
static func can_be_targeted(
	attacker_cell: Vector2i,
	target_los_cell: Vector2i,
	cell_kind_of: Callable
) -> bool:
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(cell_kind_of.call(cell)))
	return CombatLineOfSight.has_clear_los(attacker_cell, target_los_cell, blocking)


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
