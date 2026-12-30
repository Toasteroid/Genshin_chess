extends SceneTree
## 测试辅助自身的验收：`tests/support/grid_place.gd`
##
## 目的：证明「缓存一致性守卫」**真的能抓到**过期缓存，
## 而不是一个永远返回空的安慰性断言（用户 2026-11-21 要求「一并测试」）。

const GridPlace = preload("res://tests/support/grid_place.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 测试辅助：落格与寻路缓存一致性 ===")
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(6, 6))
	for y: int in 6:
		for x: int in 6:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	var pathfinder: BattlePathfinder = BattlePathfinder.new()
	pathfinder.setup(grid, func(_unit_id: int) -> bool: return true)

	_check("初始状态缓存一致", GridPlace.stale_cells(grid, pathfinder).is_empty())

	# ① 用辅助落格 -> 缓存立刻一致
	var placed: bool = GridPlace.move_unit(grid, pathfinder, 1, Vector2i(2, 2))
	_check("辅助落格成功", placed)
	_check("落格后寻路器认为该格是固体", pathfinder.is_cell_solid(Vector2i(2, 2)))
	_check("落格后缓存一致", GridPlace.stale_cells(grid, pathfinder).is_empty())

	# ② 故意绕过辅助直接腾空 -> 守卫必须报出这一格（证明它有牙齿）
	grid.remove_unit(1)
	var stale: Array[Vector2i] = GridPlace.stale_cells(grid, pathfinder)
	_check("绕过辅助腾空后，守卫能抓到 1 格过期（实际 %d）" % stale.size(), stale.size() == 1)
	_check("抓到的那格正是 (2,2)（实际 %s）" % (str(stale[0]) if stale.size() > 0 else "无"),
		stale.size() == 1 and stale[0] == Vector2i(2, 2))

	# ③ 手动同步后恢复一致
	pathfinder.sync_cells([Vector2i(2, 2)])
	_check("手动 sync 之后恢复一致", GridPlace.stale_cells(grid, pathfinder).is_empty())

	# ④ 移动到已被占的格子要失败（不能悄悄覆盖别人的位置）
	GridPlace.move_unit(grid, pathfinder, 2, Vector2i(3, 3))
	var blocked: bool = GridPlace.move_unit(grid, pathfinder, 1, Vector2i(3, 3))
	_check("落格到已占格返回 false", not blocked)
	_check("被占格仍属于单位 2", grid.get_occupant(Vector2i(3, 3)) == 2)

	# ⑤ 穿墙移动（改成不可通行）也应被拒，且缓存保持一致
	grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.IMPASSABLE_COVER)
	pathfinder.sync_cells([Vector2i(4, 4)])
	var onto_wall: bool = GridPlace.move_unit(grid, pathfinder, 1, Vector2i(4, 4))
	_check("落格到不可通行格返回 false", not onto_wall)
	_check("该格仍是地形固体", pathfinder.is_terrain_solid(Vector2i(4, 4)))
	_check("这批操作之后缓存仍一致", GridPlace.stale_cells(grid, pathfinder).is_empty())

	# ⑥ pathfinder 传 null 时不崩（有些用例不涉及寻路）
	var null_safe: bool = GridPlace.move_unit(grid, null, 1, Vector2i(1, 1))
	_check("pathfinder 为 null 时也能落格", null_safe)
	_check("null 情况下 stale_cells 返回空", GridPlace.stale_cells(grid, null).is_empty())

	# ⑦ 新不变量（2026-12-30 第 2 轮 bug 4 根因修复）：绕过辅助直接改棋盘后，
	#    A* 缓存虽然会暂时过期（守卫仍能抓到），但**任何固体查询都会自动 refresh 自愈**
	#    （旧代码：只能靠手动 sync，忘记就 BFS/A* 双真相 → 黄区格不可执行）。
	var stale_raw: Array[Vector2i] = GridPlace.stale_cells(grid, pathfinder)
	_check("绕过辅助直接落格（u1 @ (1,1)）后缓存守卫仍抓到 1 格过期（实际 %s）" % str(stale_raw),
		stale_raw.size() == 1 and stale_raw[0] == Vector2i(1, 1))
	_check("新不变量：固体查询自动刷新自愈（is_cell_solid(1,1)=%s 且 stale=0）" % str(pathfinder.is_cell_solid(Vector2i(1, 1))),
		pathfinder.is_cell_solid(Vector2i(1, 1)) and GridPlace.stale_cells(grid, pathfinder).is_empty())

	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
