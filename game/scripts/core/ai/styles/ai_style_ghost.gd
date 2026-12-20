class_name AiStyleGhost
extends AiCombatStyle
## 幽灵：避免近战、与我方保持距离；显形后立即逃跑。
## 距离越远分越高（封顶 flee_distance），贴身额外重罚；仍可被普通射击价值吸引（fire_bonus/DPR 由 TacticalPosition 通用项给）。

static func id() -> StringName:
	return &"ghost"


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
	return true


static func move_reason() -> String:
	return "ghost_flee"


static func describe() -> String:
	return "ghost(保持距离/显形逃跑；藏匿交给技能策略)"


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
