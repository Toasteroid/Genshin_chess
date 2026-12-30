extends SceneTree
## 形状策略分派（模块清单 §3.3 / §3.12）：strike_shape → explicit zones（按 GridState 裁边）。
## 几何在 AreaStrikeFormula；这里只验分派 + 裁边 + 未知 shape 静默为空（由调用方报错）。

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== 形状策略 StrikeShapePolicy.zones_for ===")
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 10))
	var band_skill: CharacterSkill = CharacterSkill.from_dict({"id": "probe_band", "name": "band", "kind": "active",
		"effect": "area_strike", "strike_shape": "sword_band", "radius": 0, "damage": 12, "targets": "hostiles"})
	var zones: Array = StrikeShapePolicy.zones_for(band_skill, Vector2i(0, 0), Vector2i(1, 1), grid, 20261231)
	_check("sword_band → 1 个 zone 且非空", zones.size() == 1 and (zones[0] as Array).size() > 0)
	var all_inside: bool = true
	for raw_cell: Variant in (zones[0] as Array):
		if not grid.is_inside(raw_cell as Vector2i):
			all_inside = false
	_check("zone 的格子都裁在图内", all_inside)
	var slash_skill: CharacterSkill = CharacterSkill.from_dict({"id": "probe_slash", "name": "slash", "kind": "active",
		"effect": "area_strike", "strike_shape": "slash", "radius": 3, "damage": 12, "targets": "hostiles"})
	# 用户 2026-12-31 bug 2：偏差打击 = 两条 45° 刀光**贯穿全屏、向前无限延伸**（旧代码 radius=3 → 各 3 格）
	var rays: Array = StrikeShapePolicy.zones_for(slash_skill, Vector2i(5, 5), Vector2i(9, 5), grid, 1)
	# origin (5,5)→target(9,5) 水平 → ±45° 两条射线：NE 走到顶边 y=0（5 格）、SE 走到底边 y=9（4 格）
	_check("slash → 2 个 zone 贯穿到地图边缘（5 格 / 4 格，旧代码各 3 格）",
		rays.size() == 2 and (rays[0] as Array).size() == 5 and (rays[1] as Array).size() == 4)
	var ray0: Array = rays[0] as Array
	var ray1: Array = rays[1] as Array
	_check("slash 射线延伸到地图上下边缘（NE 终点 y=%d / SE 终点 y=%d）" % [
		(ray0[ray0.size() - 1] as Vector2i).y, (ray1[ray1.size() - 1] as Vector2i).y],
		(ray0[ray0.size() - 1] as Vector2i).y == 0 and (ray1[ray1.size() - 1] as Vector2i).y == grid.get_grid_size().y - 1)
	var clipped_rays: Array = StrikeShapePolicy.zones_for(slash_skill, Vector2i(11, 9), Vector2i(11, 5), grid, 1)
	var clipped_all: bool = true
	for raw_zone: Variant in clipped_rays:
		for raw_cell2: Variant in (raw_zone as Array):
			if not grid.is_inside(raw_cell2 as Vector2i):
				clipped_all = false
	_check("贴边的 slash 也被裁在图内", clipped_all and clipped_rays.size() <= 2)
	var par_skill: CharacterSkill = CharacterSkill.from_dict({"id": "probe_parallax", "name": "parallax", "kind": "active",
		"effect": "area_strike", "strike_shape": "parallax", "radius": 4, "damage": 12, "targets": "single"})
	var big: GridState = GridState.new()
	big.set_grid_size(Vector2i(20, 20))
	var par_zones: Array = StrikeShapePolicy.zones_for(par_skill, Vector2i(1, 1), Vector2i(5, 5), big, 1, Vector2i(8, 8))
	_check("parallax → 2 个 9×9 去角区（各 77 格，实际 %d/%d）" % [(par_zones[0] as Array).size(), (par_zones[1] as Array).size()],
		par_zones.size() == 2 and (par_zones[0] as Array).size() == 77 and (par_zones[1] as Array).size() == 77)
	var plain: CharacterSkill = CharacterSkill.from_dict({"id": "probe_plain", "name": "plain", "kind": "active",
		"effect": "area_strike", "radius": 2, "damage": 12, "targets": "single"})
	_check("无 strike_shape → 空数组（走旧的中心 + radius 路径）",
		StrikeShapePolicy.zones_for(plain, Vector2i(1, 1), Vector2i(2, 2), grid, 1).is_empty())
	print("")
	print("检查 %d 项，失败 %d 项" % [_counts[0], _counts[1]])
	quit(1 if int(_counts[1]) > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_counts[0] = int(_counts[0]) + 1
	if ok:
		print("  OK   " + label)
	else:
		_counts[1] = int(_counts[1]) + 1
		print("  FAIL " + label)
