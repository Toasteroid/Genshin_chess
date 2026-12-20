class_name RevealRule
extends RefCounted
## 公用「显形」规则（vol3 幽灵隐现的地基；不写单位/关卡名）。
## Hediff 定义 reveal_enemy_within > 0 时：该单位周围（切比雪夫 ≤ 半径）出现**敌方活跃单位**
## → 移除这个 Hediff（显形是永久的，直到有技能重新施加它）。
## 唯一调用点：BattleSession.advance() 每轮循环开头（移动/传送/生成之后都会走到）。
## 只改 UnitState 的公开入口 remove_hediff，不直接碰字段。

static func apply_reveals(grid: GridState, units: Array) -> Array[Dictionary]:
	var revealed: Array[Dictionary] = []
	if grid == null:
		return revealed
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.is_active():
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		for hediff: HediffInstance in unit.get_hediffs().duplicate():
			if hediff.definition == null:
				continue
			var radius: int = hediff.definition.reveal_enemy_within
			if radius <= 0:
				continue
			if _enemy_within(grid, units, unit, cell, radius):
				var hediff_id: String = str(hediff.definition.id)
				unit.remove_hediff(hediff_id)
				revealed.append({"unit_id": unit.unit_id, "hediff_id": hediff_id})
	return revealed


static func _enemy_within(grid: GridState, units: Array, unit: UnitState, cell: Vector2i, radius: int) -> bool:
	for raw: Variant in units:
		var other: UnitState = raw as UnitState
		if other == null or other.side == unit.side or not other.is_active():
			continue
		var other_cell: Vector2i = grid.get_cell_of(other.unit_id)
		if other_cell.x < 0:
			continue
		var distance: int = maxi(absi(other_cell.x - cell.x), absi(other_cell.y - cell.y))
		if distance <= radius:
			return true
	return false
