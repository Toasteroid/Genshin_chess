class_name AiStyleRanged
extends AiCombatStyle
## 逻辑层：远程模块 —— 太远拉近、太近后撤，把敌人卡在**自己射程的边缘**。
##
## 站位价值（距离按欧氏格数，与 AttackResolver 的射程/命中衰减同一口径）：
##   距离 > 射程          -> -too_far_penalty × 超出格数（拉近）
##   lo <= 距离 <= 射程   -> +band_bonus × 归一化外沿位置（越靠外沿越高）
##   距离 < lo            -> -too_close_penalty × 缺口格数（后撤）
##   lo = round(射程 × band_low_ratio)，全部来自 AiWeights。

static func id() -> StringName:
	return &"ranged"


static func matches(_actor: UnitState, weapon: WeaponState) -> bool:
	return weapon == null or weapon.definition == null or not weapon.definition.is_melee()


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights) -> float:
	var reach: int = 1
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	var nearest: int = _nearest_euclidean(cell, targets, grid)
	if nearest >= (1 << 30):
		return 0.0
	var lo: int = maxi(1, int(round(float(reach) * weights.band_low_ratio)))
	if nearest > reach:
		return -weights.too_far_penalty * float(nearest - reach)
	if nearest < lo:
		return -weights.too_close_penalty * float(lo - nearest)
	return weights.band_bonus * float(nearest - lo) / float(maxi(1, reach - lo))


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
