class_name AiStyleTowerguard
extends AiCombatStyle
## 塔卫：像近战一样向敌方阵型猛冲；额外偏好「站在目标后侧」，
## 使盾击方向（塔卫→目标）指向其他我方单位（即把目标推向我方阵型）。
## 只有正交相邻 4 格才算盾击位（与 ShieldBashAction 同口径）。

static func id() -> StringName:
	return &"towerguard"


static func matches(_actor: UnitState, _weapon: WeaponState) -> bool:
	return false


static func band_uses_los() -> bool:
	return false


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights, route_steps: int = 0) -> float:
	var nearest: int = route_steps if route_steps > 0 else _nearest_chebyshev(cell, targets, grid)
	if nearest >= (1 << 30):
		return 0.0
	var score: float = 0.0
	if _has_orth_adjacent_target(cell, targets, grid):
		score += weights.melee_reach_bonus
	elif nearest <= 1:
		# 斜角相邻能冲到但盾击要求正交相邻：只给部分奖励，避免停在斜角
		score += weights.melee_reach_bonus * 0.4
	else:
		score -= weights.charge_pull * float(nearest - 1)
	if weights.flank_bonus > 0.0 and _is_flank_cell(cell, targets, grid):
		score += weights.flank_bonus
	return score


static func _has_orth_adjacent_target(cell: Vector2i, targets: Array, grid: GridState) -> bool:
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		if absi(target_cell.x - cell.x) + absi(target_cell.y - cell.y) == 1:
			return true
	return false


static func _is_flank_cell(cell: Vector2i, targets: Array, grid: GridState) -> bool:
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		var dx: int = target_cell.x - cell.x
		var dy: int = target_cell.y - cell.y
		if absi(dx) + absi(dy) != 1:
			continue
		for raw_other: Variant in targets:
			var other: UnitState = raw_other as UnitState
			if other == null or other == target or not other.is_active():
				continue
			var other_cell: Vector2i = grid.get_cell_of(other.unit_id)
			if other_cell.x < 0:
				continue
			# 击退方向（塔卫→目标）前方还有另一个我方单位 → 把他往阵型里推
			if (other_cell.x - target_cell.x) * dx + (other_cell.y - target_cell.y) * dy > 0:
				return true
	return false


static func flee_when_revealed() -> bool:
	return false


static func move_reason() -> String:
	return "bulwark_charge"


static func describe() -> String:
	return "towerguard(猛冲 + 绕后盾击位)"


static func _nearest_chebyshev(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, target_cell))
	return nearest
