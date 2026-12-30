class_name StrikeShapePolicy
extends RefCounted
## 延迟区域轰炸的「形状策略」（模块清单 §3.12 / §3.3）：把技能数据的 strike_shape 变成 explicit zones。
## 纯装配：几何全在 AreaStrikeFormula（band_cells / sword_band_selection / slash_ray_cells）；本类只按 shape 分派 + 按 GridState 裁边。
## 不认识的 shape / 参数不足 → 空数组（调用方负责报错，禁止静默放行）。

const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")


## 返回 Array（每项是一个 zone 的 Array[Vector2i]，已裁到图内）；shape 为空走旧「中心 + radius」路径（本函数返回空）。
static func zones_for(skill: CharacterSkill, origin: Vector2i, target: Vector2i,
		grid: GridState, seed_value: int, second_target: Vector2i = Vector2i(-1, -1)) -> Array:
	if skill == null or grid == null:
		return []
	var size: Vector2i = grid.get_grid_size()
	match skill.strike_shape:
		"sword_band":
			var sel: Dictionary = AreaStrikeFormulaClass.sword_band_selection(size.x, size.y, seed_value)
			return _clipped([AreaStrikeFormulaClass.band_cells(size.x, size.y,
				sel.get("rows", []), sel.get("cols", []))], grid)
		"parallax":
			# 视差轰炸：两个 9×9 去四角。**中心口径（暂定，待用户确认）**：主中心 = target，次中心 = second_target
			# （调用方给「第二名最近玩家单位所在格」）；没有次中心 → 只落一个区（不假装有两个）。
			var second: Vector2i = second_target if second_target.x >= 0 else target
			return _clipped(AreaStrikeFormulaClass.parallax_zones(target, second,
				maxi(1, int(round(skill.radius)))), grid)
		"slash":
			# 用户 2026-12-31 bug 2：偏差打击的两条 45° 刀光**贯穿全屏、向前无限延伸**（直到地图边缘），
			# 不再是 radius=3 的 3 格短线。长度取「足以走出地图」的步数（对角线/正交都覆盖），再按图裁边。
			var full_len: int = maxi(size.x, size.y) + 2
			var rays: Array = AreaStrikeFormulaClass.slash_ray_cells(origin, target, full_len)
			return _clipped(rays, grid)
	return []


static func _clipped(zones: Array, grid: GridState) -> Array:
	var out: Array = []
	for raw_zone: Variant in zones:
		var cells: Array[Vector2i] = []
		for raw_cell: Variant in (raw_zone as Array):
			if raw_cell is Vector2i and grid.is_inside(raw_cell):
				cells.append(raw_cell)
		if not cells.is_empty():
			out.append(cells)
	return out
