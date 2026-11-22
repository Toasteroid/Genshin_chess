extends SceneTree
## UI-12-B 几何验收：圆角描边（RangeOutline）+ 瞄准虚线（AimLine）。
##
## 两者都是纯几何，不读棋盘、不改状态 —— 这里直接喂格子集合与格子类型。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== UI-12-B 几何（描边 / 虚线）===")
	_test_components()
	_test_boundary_edges()
	_test_convex_corners()
	_test_blocked_ranges()
	_test_is_blocked()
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


## 边界线段：单格区域 4 条；两块相邻时共享边不算边界
func _test_boundary_edges() -> void:
	var single: Array[Vector2i] = [Vector2i(3, 3)]
	_check("单格区域有 4 条边界线段", RangeOutline.boundary_edges(single).size() == 4)

	var pair: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	_check("横向两格：6 条边界（共享边不算）", RangeOutline.boundary_edges(pair).size() == 6)

	var block: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	_check("2x2 方块：8 条边界", RangeOutline.boundary_edges(block).size() == 8)


## 凸角：单格 4 个凸角；横排两格 4 个凸角（两端各两个）
func _test_convex_corners() -> void:
	var single: Array[Vector2i] = [Vector2i(0, 0)]
	_check("单格有 4 个凸角", RangeOutline.convex_corners(single).size() == 4)
	var pair: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	_check("横向两格还是 4 个凸角", RangeOutline.convex_corners(pair).size() == 4)

	# inward 必须指向区域内侧：左上角内侧是右下 (+1,+1)
	var has_valid_inward: bool = false
	for corner: Dictionary in RangeOutline.convex_corners(single):
		var inward: Vector2 = corner["inward"]
		if absf(inward.x) == 1.0 and absf(inward.y) == 1.0:
			has_valid_inward = true
	_check("凸角的内侧方向是单位对角向量", has_valid_inward)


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


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
