class_name AiStyleRanged
extends AiCombatStyle
## 逻辑层：远程模块 —— 太远拉近、太近后撤，把敌人卡在**自己射程的边缘**。
##
## 站位价值（距离口径：优先用 AiPathField 的路线距离；没有场时退回欧氏格数）：
##   距离 > 射程          -> -too_far_penalty × 超出格数（拉近）
##   lo <= 距离 <= 射程   -> +band_bonus × 归一化外沿位置（越靠外沿越高）
##   距离 < lo            -> -too_close_penalty × 缺口格数（后撤）
##   lo = round(射程 × band_low_ratio)，全部来自 AiWeights。

static func id() -> StringName:
	return &"ranged"


static func matches(_actor: UnitState, weapon: WeaponState) -> bool:
	return weapon == null or weapon.definition == null or not weapon.definition.is_melee()


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights, route_steps: int = 0) -> float:
	var reach: int = 1
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	# 有距离场就用**路线距离**：屋里的梯度才会指向门，而不是指向离敌人最近的墙角。
	var nearest: int = route_steps if route_steps > 0 else _nearest_euclidean(cell, targets, grid)
	if nearest >= (1 << 30):
		return 0.0
	var lo: int = maxi(1, int(round(float(reach) * weights.band_low_ratio)))
	if nearest > reach:
		return -weights.too_far_penalty * float(nearest - reach)
	if nearest < lo:
		return -weights.too_close_penalty * float(lo - nearest)
	return weights.band_bonus * float(nearest - lo) / float(maxi(1, reach - lo))


## 远程的射程带只在「打得到」时才有意义：隔着墙算带值会把 AI 骗到最近的墙角。
static func band_uses_los() -> bool:
	return true


static func flee_when_revealed() -> bool:
	return false


static func move_reason() -> String:
	return "kite"


static func describe() -> String:
	return "ranged(卡射程边缘：过近后撤、过远拉近)"


static func _nearest_euclidean(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null:
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.euclidean_tiles(cell, target_cell))
	return nearest
