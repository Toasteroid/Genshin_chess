class_name AiDangerMap
extends RefCounted
## 逻辑层：威胁图（danger / influence map）。
##
## 为什么要有它：
##   原来站位打分对**每个候选格 × 每个敌人**重算 LoS/掩体，既慢又只能表达
##   「这个敌人能不能打到我」。威胁图把「每个格子有多危险」一次算成表：
##     · 带上敌人的**射程**（逐格判定没有射程，会把射程外的敌人也算成威胁）；
##     · 能给整片开阔地一个统一的危险度（而不是逐格各算各的）；
##     · 站位打分从 O(格×敌) 降到查表。
##
## 口径（与我方防守视角一致）：
##   正分 = 安全（敌人打不到我 / 有掩体），负分 = 危险。
##   每个敌人：LoS 不通 -> +unseen_bonus；通了 -> -exposure_penalty×威胁权重 + 掩体补偿。
##   不在任何敌人射程内的格子 = 完全安全（+unseen_bonus×敌人数）。
##
## 纯计算、不持有战斗状态；build 一次，按回合缓存（调用方负责缓存生命周期）。

## 威胁权重 = clamp(武器 attack / threat_attack_ref, 0.5, 2.0)：重火力更吓人。
const _MIN_WEIGHT: float = 0.5
const _MAX_WEIGHT: float = 2.0
## 威胁图的格子上限（防御性）：超过就只按包围盒裁剪，避免大地图上算到几十万格。
const _MAX_CELLS: int = 60000

var _values: Dictionary = {}
var _safe_baseline: float = 0.0
var _enemy_count: int = 0
var _round: int = -1
var cells: int = 0


func round_stamp() -> int:
	return _round


func enemy_count() -> int:
	return _enemy_count


## 站在该格的安全分（越正越安全）。表里没有 = 不在任何敌人射程内 = 完全安全。
func value_at(cell: Vector2i) -> float:
	return float(_values.get(cell, _safe_baseline))


## 该格是否被至少一个敌人的视线+射程覆盖（调试/UI 可用来画威胁区）。
func is_covered(cell: Vector2i) -> bool:
	return _values.has(cell) and float(_values[cell]) < _safe_baseline


## 构建威胁图。
## enemy_weapon_of: Callable(unit_id) -> WeaponState（拿不到就按 weights.danger_default_reach 估）。
static func build(
	actor: UnitState,
	enemies: Array,
	grid: GridState,
	cell_kind_of: Callable,
	weights: AiWeights,
	enemy_weapon_of: Callable = Callable(),
	round_number: int = -1
) -> AiDangerMap:
	var map: AiDangerMap = AiDangerMap.new()
	map._round = round_number
	if grid == null or weights == null:
		return map
	map._enemy_count = enemies.size()
	map._safe_baseline = weights.unseen_bonus * float(enemies.size())
	if enemies.is_empty():
		return map

	# 1) 收集每个敌人的「站位 + 射程 + 威胁权重」
	var sources: Array = []   # {cell, reach, weight}
	var min_cell: Vector2i = Vector2i(1 << 30, 1 << 30)
	var max_cell: Vector2i = Vector2i(-(1 << 30), -(1 << 30))
	for raw: Variant in enemies:
		var enemy: UnitState = raw as UnitState
		if enemy == null:
			continue
		var enemy_cell: Vector2i = grid.get_cell_of(enemy.unit_id)
		if enemy_cell.x < 0:
			continue
		var reach: int = maxi(1, weights.danger_default_reach)
		var weight: float = 1.0
		if enemy_weapon_of.is_valid():
			var weapon: WeaponState = enemy_weapon_of.call(enemy.unit_id) as WeaponState
			if weapon != null and weapon.definition != null:
				reach = maxi(1, weapon.definition.max_range)
				weight = clampf(weapon.definition.attack / maxf(0.001, weights.threat_attack_ref),
					_MIN_WEIGHT, _MAX_WEIGHT)
		# 敌人正在监视：进入它的射界会被反应射击，威胁要放大
		if enemy.is_on_overwatch():
			weight *= weights.overwatch_threat_mult
		sources.append({"cell": enemy_cell, "reach": reach, "weight": weight})
		min_cell.x = mini(min_cell.x, enemy_cell.x - reach)
		min_cell.y = mini(min_cell.y, enemy_cell.y - reach)
		max_cell.x = maxi(max_cell.x, enemy_cell.x + reach)
		max_cell.y = maxi(max_cell.y, enemy_cell.y + reach)
	if sources.is_empty():
		return map

	# 2) 只扫「所有敌人射程并集」的包围盒（再裁到棋盘内）
	var size: Vector2i = grid.get_grid_size()
	var x0: int = maxi(0, min_cell.x)
	var y0: int = maxi(0, min_cell.y)
	var x1: int = mini(size.x - 1, max_cell.x)
	var y1: int = mini(size.y - 1, max_cell.y)
	var budget: int = _MAX_CELLS
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			budget -= 1
			if budget <= 0:
				push_warning("AiDangerMap: 威胁图超过 %d 格，已截断（地图/射程异常？）" % _MAX_CELLS)
				return map
			var cell: Vector2i = Vector2i(x, y)
			var total: float = 0.0
			var hot: bool = false
			for raw: Variant in sources:
				var source: Dictionary = raw as Dictionary
				var source_cell: Vector2i = source["cell"]
				var reach: int = int(source["reach"])
				if BoardMetrics.euclidean_tiles(cell, source_cell) > reach:
					continue
				if not CombatTargeting.can_be_targeted(source_cell, cell, cell_kind_of):
					total += weights.unseen_bonus
					continue
				hot = true
				total -= weights.exposure_penalty * float(source["weight"])
				var kind: int = CombatTargeting.best_cover_kind(source_cell, cell, cell_kind_of)
				if kind == CellKind.Type.PASSABLE_COVER:
					total += weights.cover_scale * 0.5
				elif kind == CellKind.Type.IMPASSABLE_COVER:
					total += weights.cover_scale
			if hot:
				map._values[cell] = total
				map.cells += 1
	return map
