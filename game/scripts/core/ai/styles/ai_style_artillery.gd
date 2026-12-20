class_name AiStyleArtillery
extends AiCombatStyle
## 暴风雪炮手：尽量远离我方单位、不发起近战冲锋；
## 「与友军保持不太远」用 AiWeights.ally_spacing_* + TacticalPosition.spacing_value 通用项。
## 不卡主武器射程带（远程 rifle 的近战/过近惩罚会把它拉向前线）。

static func id() -> StringName:
	return &"artillery"


static func matches(_actor: UnitState, _weapon: WeaponState) -> bool:
	return false


static func band_uses_los() -> bool:
	return false


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights, route_steps: int = 0) -> float:
	var nearest: int = route_steps if route_steps > 0 else _nearest_euclidean(cell, targets, grid)
	if nearest >= (1 << 30):
		return 0.0
	var keep: int = maxi(weights.flee_distance, 0)
	var score: float = weights.flee_per_tile * float(mini(nearest, keep))
	if nearest <= 2:
		score -= weights.too_close_penalty * float(3 - nearest)
	return score


static func flee_when_revealed() -> bool:
	return false


static func move_reason() -> String:
	return "artillery_retreat"


static func describe() -> String:
	return "artillery(远离我方：距离越远分越高；不冲锋)"


static func _nearest_euclidean(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.euclidean_tiles(cell, target_cell))
	return nearest
