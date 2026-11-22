extends SceneTree
## UI-12-B 几何验收：圆角描边（RangeOutline）+ 瞄准虚线（AimLine）。
##
## 两者都是纯几何，不读棋盘、不改状态 —— 这里直接喂格子集合与格子类型。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== UI-12-B 几何（描边 / 虚线）===")
	_test_components()
	_test_boundary_loops()
	_test_simplify_and_inset()
	_test_convex_corners()
	_test_blocked_ranges()
	_test_is_blocked()
	_test_red_matches_los()
	_test_supercover_los()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 连通区域：4 邻域切开，斜角不算连通
func _test_components() -> void:
	var cells: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0),
		Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(5, 5),
	]
	var groups: Array = RangeOutline.components(cells)
	_check("4 格连成一块 + 1 格孤立 = 2 个区域（实际 %d）" % groups.size(), groups.size() == 2)
	var sizes: Array[int] = []
	for group: Array in groups:
		sizes.append((group as Array).size())
	sizes.sort()
	_check("两块大小分别是 1 和 4", sizes == [1, 4])

	# 斜向相邻不算连通（XCOM 的描边不该把斜角粘在一起）
	var diagonal: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 1)]
	_check("斜向相邻算两个区域", RangeOutline.components(diagonal).size() == 2)

	_check("空输入返回空", RangeOutline.components([] as Array[Vector2i]).is_empty())


## 边界闭环：单格 4 顶点；横排两格 6 顶点；2x2 方块 4 顶点。
func _test_boundary_loops() -> void:
	var single: Array[Vector2i] = [Vector2i(3, 3)]
	var single_loops: Array = RangeOutline.boundary_loops(single)
	_check("单格区域有 1 个闭环", single_loops.size() == 1)
	if single_loops.size() == 1:
		_check("单格闭环有 4 个顶点（实际 %d）" % (single_loops[0] as Array).size(),
			(single_loops[0] as Array).size() == 4)
		var loop: Array = single_loops[0]
		var consecutive: bool = true
		for index: int in loop.size():
			var a: Vector2i = loop[index]
			var b: Vector2i = loop[(index + 1) % loop.size()]
			if absi(a.x - b.x) + absi(a.y - b.y) != 1:
				consecutive = false
		_check("闭环相邻顶点都是相邻格点（边长 1）", consecutive)

	var pair: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	var pair_loops: Array = RangeOutline.boundary_loops(pair)
	_check("横排两格 = 1 个闭环", pair_loops.size() == 1)
	if pair_loops.size() == 1:
		_check("横排两格闭环有 6 个顶点（实际 %d）" % (pair_loops[0] as Array).size(),
			(pair_loops[0] as Array).size() == 6)

	var block: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	_check("2x2 方块 = 1 个闭环", RangeOutline.boundary_loops(block).size() == 1)


## 共线点会被合并；整体内缩后四条边各自离格边 inset 像素。
func _test_simplify_and_inset() -> void:
	var pair: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	var loop: Array = RangeOutline.boundary_loops(pair)[0]
	_check("横排两格合并共线后剩 4 个拐角（实际 %d）" % RangeOutline.simplify(loop).size(),
		RangeOutline.simplify(loop).size() == 4)

	var single_loop: Array = RangeOutline.boundary_loops([Vector2i(0, 0)] as Array[Vector2i])[0]
	var inset_points: Array[Vector2] = RangeOutline.inset_loop(single_loop, 32.0, 3.0)
	_check("内缩后仍是 4 个点", inset_points.size() == 4)
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_y: float = 1e9
	var max_y: float = -1e9
	for point: Vector2 in inset_points:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_y = minf(min_y, point.y)
		max_y = maxf(max_y, point.y)
	_check("内缩后 x 范围 3~29（实际 %.1f~%.1f）" % [min_x, max_x],
		absf(min_x - 3.0) < 0.01 and absf(max_x - 29.0) < 0.01)
	_check("内缩后 y 范围 3~29（实际 %.1f~%.1f）" % [min_y, max_y],
		absf(min_y - 3.0) < 0.01 and absf(max_y - 29.0) < 0.01)


## 凸角圆弧圆心：单格闭环左上角 -> 圆心应在 (inset+r, inset+r)
func _test_convex_corners() -> void:
	var single_loop: Array = RangeOutline.boundary_loops([Vector2i(0, 0)] as Array[Vector2i])[0]
	var points: Array[Vector2] = RangeOutline.inset_loop(single_loop, 32.0, 3.0)
	var found: bool = false
	for index: int in points.size():
		var previous: Vector2 = points[(index - 1 + points.size()) % points.size()]
		var current: Vector2 = points[index]
		var next: Vector2 = points[(index + 1) % points.size()]
		var center: Vector2 = current + (RangeOutline._inward_normal(previous, current) \
			+ RangeOutline._inward_normal(current, next)) * 8.0
		if absf(center.x - 11.0) < 0.01 and absf(center.y - 11.0) < 0.01:
			found = true
	_check("左上角圆弧圆心 = (3+8, 3+8) = (11,11)", found)


## 阻挡区间：中间隔一格墙时，红色段应落在中间那格
func _test_blocked_ranges() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	for y: int in 10:
		for x: int in 10:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")

	var spans: Array[Vector2] = AimLine.blocked_ranges(Vector2i(2, 2), Vector2i(6, 2), kind_of)
	_check("中线上有阻挡格 -> 产生 1 段红色区间（实际 %d）" % spans.size(), spans.size() == 1)
	if spans.size() == 1:
		var span: Vector2 = spans[0]
		# A 格心 x=2.5，阻挡格 x∈[3,4]，B 格心 x=6.5 -> 红色段正好是 0.125~0.375
		_check("红色段覆盖的是阻挡格那一段（%.3f ~ %.3f，期望 0.125~0.375）" % [span.x, span.y],
			absf(span.x - 0.125) < 0.02 and absf(span.y - 0.375) < 0.02)
		_check("红色段长度约 1 格 / 总长 4 格 ≈ 0.25（实际 %.3f）" % (span.y - span.x),
			absf((span.y - span.x) - 0.25) < 0.05)

	var clear_spans: Array[Vector2] = AimLine.blocked_ranges(Vector2i(2, 2), Vector2i(6, 2),
		Callable(GridState.new(), "cell_kind_at"))
	_check("没有阻挡时没有红色段", clear_spans.is_empty())

	grid.set_cell_kind(Vector2i(5, 2), CellKind.Type.IMPASSABLE_COVER)
	var two: Array[Vector2] = AimLine.blocked_ranges(Vector2i(2, 2), Vector2i(6, 2), kind_of)
	_check("两处阻挡 -> 两段（实际 %d）" % two.size(), two.size() == 2)
	_check("两段之间不重叠", two.size() < 2 or two[0].y <= two[1].x + 0.001)

	_check("起点=终点时没有线段",
		AimLine.blocked_ranges(Vector2i(2, 2), Vector2i(2, 2), kind_of).is_empty())


func _test_is_blocked() -> void:
	var spans: Array[Vector2] = [Vector2(0.4, 0.6)]
	_check("区间内判定为阻挡", AimLine.is_blocked(0.5, spans))
	_check("区间外判定为不阻挡", not AimLine.is_blocked(0.2, spans))
	_check("端点算阻挡（闭区间）", AimLine.is_blocked(0.4, spans) and AimLine.is_blocked(0.6, spans))
	_check("空区间永不阻挡", not AimLine.is_blocked(0.5, [] as Array[Vector2]))


## 口径（2026-11-21 用户裁决，对齐 XCOM）：**LoS 用 supercover —— 线碰到任何阻挡格就算不通**。
## 这条测试守住三件事：① 对称（A→B 与 B→A 同结论）② 红段 ⇔ LoS ③ 擦角也算挡。
func _test_supercover_los() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(8, 8))
	for y: int in 8:
		for x: int in 8:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	# 单个掩体放在对角线的「角」上：擦角必须算挡（旧 Bresenham 会漏）
	grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.IMPASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(kind_of.call(cell)))
	var asymmetric: int = 0
	var red_mismatch: int = 0
	for y0: int in 8:
		for x0: int in 8:
			var a: Vector2i = Vector2i(x0, y0)
			for y1: int in 8:
				for x1: int in 8:
					var b: Vector2i = Vector2i(x1, y1)
					if a == b:
						continue
					if CombatLineOfSight.has_clear_los(a, b, blocking) \
							!= CombatLineOfSight.has_clear_los(b, a, blocking):
						asymmetric += 1
					if CombatLineOfSight.has_clear_los(a, b, blocking) \
							== (not AimLine.blocked_ranges(a, b, kind_of).is_empty()):
						red_mismatch += 1
	_check("LoS 完全对称（不一致 %d 对）" % asymmetric, asymmetric == 0)
	_check("红段 ⇔ LoS 被挡（不一致 %d 对）" % red_mismatch, red_mismatch == 0)
	# 具体一例：从 (3,5) 到 (5,3) 斜穿 (4,4) 的角
	_check("斜线擦过掩体角 -> 视线不通",
		not CombatLineOfSight.has_clear_los(Vector2i(3, 5), Vector2i(5, 3), blocking))
	_check("反向同样不通（对称）",
		not CombatLineOfSight.has_clear_los(Vector2i(5, 3), Vector2i(3, 5), blocking))
	_check("擦角的那一段会显示红色",
		not AimLine.blocked_ranges(Vector2i(3, 5), Vector2i(5, 3), kind_of).is_empty())


## 不变量：**红段 ⇔ LoS 真的被挡**。
## 曾经的 bug：红段用「线段与所有格子矩形求交」，把只被擦到角的格子也算进去，
## 真实地图 25440 对里误报 2398 对（9.4%），表现就是「线是红的，敌人照样打中」。
func _test_red_matches_los() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	for y: int in 10:
		for x: int in 10:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(7, 2), CellKind.Type.PASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(kind_of.call(cell)))
	var mismatches: int = 0
	var first_bad: String = ""
	for y0: int in 10:
		for x0: int in 10:
			var a: Vector2i = Vector2i(x0, y0)
			for y1: int in 10:
				for x1: int in 10:
					var b: Vector2i = Vector2i(x1, y1)
					if a == b:
						continue
					var clear: bool = CombatLineOfSight.has_clear_los(a, b, blocking)
					var red: bool = not AimLine.blocked_ranges(a, b, kind_of).is_empty()
					if clear == red:
						mismatches += 1
						if first_bad.is_empty():
							first_bad = "%s -> %s（LoS 通=%s，红段=%s）" % [str(a), str(b), str(clear), str(red)]
	_check("红段与 LoS 判定完全一致（不一致 %d 例，首例 %s）" % [mismatches, first_bad],
		mismatches == 0)
	# 正例：真的被挡时必须有红段
	var blocked: Array[Vector2] = AimLine.blocked_ranges(Vector2i(2, 4), Vector2i(6, 4), kind_of)
	_check("穿过掩体的线有红段", blocked.size() == 1)
	_check("掩体在射线上时 LoS 不通",
		not CombatLineOfSight.has_clear_los(Vector2i(2, 4), Vector2i(6, 4), blocking))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
