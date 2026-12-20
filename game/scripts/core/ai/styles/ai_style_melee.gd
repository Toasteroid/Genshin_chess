class_name AiStyleMelee
extends AiCombatStyle
## 逻辑层：近战模块 —— 主动往敌人脸上冲，贴到武器射程内就打。
##
## 站位价值：
##   距离 <= 武器射程  -> +melee_reach_bonus（到位）
##   还没到位          -> -charge_pull × 剩余格数（只要有更近的格就往那走）
## 射程用武器自己的 max_range（剑=1，长柄/短刀=2），不写死 1。

static func id() -> StringName:
	return &"melee"


static func matches(_actor: UnitState, weapon: WeaponState) -> bool:
	return weapon != null and weapon.definition != null and weapon.definition.is_melee()


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights, route_steps: int = 0) -> float:
	var reach: int = 1
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	# 近战一定要「冲」：用**路线距离**（绕墙、可穿门），否则屋里会朝最近的那面墙撞。
	# 注意：targets 已经被调用方过滤成「这一格打得到的」；打不到时靠 route_steps 继续拉近。
	var nearest: int = route_steps if route_steps > 0 else _nearest_chebyshev(cell, targets, grid)
	if nearest >= (1 << 30):
		return 0.0
	if nearest <= reach:
		return weights.melee_reach_bonus
	return -weights.charge_pull * float(nearest - reach)


static func flee_when_revealed() -> bool:
	return false


static func move_reason() -> String:
	return "charge"


static func describe() -> String:
	return "melee(冲脸：贴到射程内给奖励，未到位按格扣分)"


static func _nearest_chebyshev(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null:
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, target_cell))
	return nearest
