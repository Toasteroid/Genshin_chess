extends SceneTree
## BattlePathfinder 自测（针 AGENTS.md §3.3 与 §7：必须覆盖「有障碍 / 无路径」）。
## 运行：godot --headless --path game -s res://tests/test_battle_pathfinder.gd
##
## 覆盖：
##   1. 无障碍直线 / 斜向（8 连通步数 = 切比雪夫，R-03）
##   2. 有障碍绕行（路径不穿障碍，步数变长）
##   3. 无路径（目标被 8 邻域围死）-> 空路径 + is_reachable false + steps -1
##   4. 占用阻挡：活人阻挡绕行 / 倒地者（occupant_blocks=false）可穿过（R-16）
##   5. 格子类型：可通过掩体可走，不可通过掩体与纯障碍不可走（R-12）
##   6. sync_cell 之后结果立刻变化（证明 update() 时机正确，不是过期拓扑）
##   7. 越界 / 起点被自己占据

const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess BattlePathfinder 自测 ===")
	_test_open_ground()
	_test_diagonal_chebyshev()
	_test_obstacle_detour()
	_test_no_path()
	_test_occupant_blocking()
	_test_cell_kinds()
	_test_dynamic_sync()
	_test_door_aware_route()
	_test_edge_cases()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _make_grid(size: Vector2i = Vector2i(20, 20)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


## 默认策略：一切占用都阻挡（活人）。
func _alive_only(_unit_id: int) -> bool:
	return true


## 倒地者不阻挡（R-16）：只有 id 1 的活人挡路。
func _id1_blocks(unit_id: int) -> bool:
	return unit_id == 1


func _pathfinder(grid: GridState, blocks: Callable) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, blocks)
	return finder


func _contains(path: Array[Vector2i], cell: Vector2i) -> bool:
	for step: Vector2i in path:
		if step == cell:
			return true
	return false


## 路径必须是一串 8 邻接的格子，且每格都可通行。
func _is_contiguous(path: Array[Vector2i], from_cell: Vector2i) -> bool:
	var cursor: Vector2i = from_cell
	for step: Vector2i in path:
		if BoardMetrics.chebyshev(cursor, step) != 1:
			return false
		cursor = step
	return true


# ---------------------------------------------------------------- 1. 无障碍

func _test_open_ground() -> void:
	var grid: GridState = _make_grid()
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	var path: Array[Vector2i] = finder.find_path(Vector2i(1, 1), Vector2i(5, 1))
	_check("空地直线 4 格 -> 步数 4", path.size() == 4)
	_check("路径终点是目标格", path.size() == 4 and path[path.size() - 1] == Vector2i(5, 1))
	_check("路径每步 8 邻接且可从起点接上", _is_contiguous(path, Vector2i(1, 1)))
	_check("可达性为真", finder.is_reachable(Vector2i(1, 1), Vector2i(5, 1)))
	_check("步数与切比雪夫距离一致（3）", finder.steps_between(Vector2i(1, 1), Vector2i(4, 1)) == 3)
	_check("原地不动 -> 空路径", finder.find_path(Vector2i(2, 2), Vector2i(2, 2)).is_empty())
	_check("原地 steps_between = 0", finder.steps_between(Vector2i(2, 2), Vector2i(2, 2)) == 0)


# ---------------------------------------------------------------- 2. 斜向 = 切比雪夫

func _test_diagonal_chebyshev() -> void:
	var grid: GridState = _make_grid()
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	var path: Array[Vector2i] = finder.find_path(Vector2i(0, 0), Vector2i(3, 3))
	_check("斜向 3 格 -> 步数 3（切比雪夫，R-03）", path.size() == 3)
	_check("斜向路径终点正确", path.size() == 3 and path[path.size() - 1] == Vector2i(3, 3))
	_check("斜向每步都是相邻格", _is_contiguous(path, Vector2i(0, 0)))
	# 对照断言：欧氏会算 4 格，切比雪夫算 3 格，这里必须取 3
	_check("与欧氏 floor 度量不同（对照）", BoardMetrics.euclidean_tiles(Vector2i(0, 0), Vector2i(3, 3)) == 4)


# ---------------------------------------------------------------- 3. 有障碍绕行

func _test_obstacle_detour() -> void:
	var grid: GridState = _make_grid()
	# 竖着一堵 3 格高的墙，挡在 (3,0)..(3,2)
	for y: int in 3:
		grid.set_cell_kind(Vector2i(3, y), CellKind.Type.IMPASSABLE_COVER)
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	var wall_cell: Vector2i = Vector2i(3, 1)
	_check("墙格被登记为固体", finder.is_cell_solid(wall_cell) and finder.is_terrain_solid(wall_cell))

	var path: Array[Vector2i] = finder.find_path(Vector2i(2, 1), Vector2i(5, 1))
	_check("有墙时不穿墙", not _contains(path, wall_cell))
	_check("有墙时步数变长（> 直线 3）", path.size() > 3)
	_check("绕行后仍然可达且终点正确", path.size() > 0 and path[path.size() - 1] == Vector2i(5, 1))
	_check("绕行路径连续", _is_contiguous(path, Vector2i(2, 1)))

	# 对照：同一对格子在没有墙时是 3 步
	var open_grid: GridState = _make_grid()
	var open_finder: BattlePathfinder = _pathfinder(open_grid, Callable(self, "_alive_only"))
	_check("无墙时同一对格子只需 3 步（对照）", open_finder.find_path(Vector2i(2, 1), Vector2i(5, 1)).size() == 3)


# ---------------------------------------------------------------- 4. 无路径

func _test_no_path() -> void:
	var grid: GridState = _make_grid()
	var target: Vector2i = Vector2i(5, 5)
	for offset: Vector2i in BoardMetrics.neighbors8(target):
		grid.set_cell_kind(offset, CellKind.Type.BLOCKER)
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	var path: Array[Vector2i] = finder.find_path(Vector2i(1, 1), target)
	_check("目标被围死 -> 空路径", path.is_empty())
	_check("目标被围死 -> is_reachable false", not finder.is_reachable(Vector2i(1, 1), target))
	_check("目标被围死 -> steps_between = -1", finder.steps_between(Vector2i(1, 1), target) == -1)
	# 目标格自身仍是空地，只是走不进去：这说明失败原因是连通性，不是格子固体
	_check("目标格本身不是固体（失败原因是连通性）", not finder.is_terrain_solid(target))


# ---------------------------------------------------------------- 5. 占用阻挡

func _test_occupant_blocking() -> void:
	# 活人挡住直线
	var grid: GridState = _make_grid()
	grid.place_unit(9, Vector2i(3, 1))
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	var blocking_cell: Vector2i = Vector2i(3, 1)
	_check("被活人占的格是固体", finder.is_cell_solid(blocking_cell) and finder.is_occupant_solid(blocking_cell))
	var detour: Array[Vector2i] = finder.find_path(Vector2i(2, 1), Vector2i(5, 1))
	_check("活人挡路 -> 不踩他的格", not _contains(detour, blocking_cell))
	_check("活人挡路 -> 绕行且可达", detour.size() > 3 and detour[detour.size() - 1] == Vector2i(5, 1))

	# 倒地者不阻挡（R-16）
	var downed_grid: GridState = _make_grid()
	downed_grid.place_unit(2, Vector2i(3, 1))
	var downed_finder: BattlePathfinder = _pathfinder(downed_grid, Callable(self, "_id1_blocks"))
	_check("倒地者的格不是固体", not downed_finder.is_cell_solid(blocking_cell))
	var through: Array[Vector2i] = downed_finder.find_path(Vector2i(2, 1), Vector2i(5, 1))
	_check("可以踩过倒地者（R-16）", _contains(through, blocking_cell))
	_check("穿过倒地者时步数回到 3", through.size() == 3)

	# 起点被自己占着也能出发
	var self_grid: GridState = _make_grid()
	self_grid.place_unit(7, Vector2i(1, 1))
	var self_finder: BattlePathfinder = _pathfinder(self_grid, Callable(self, "_alive_only"))
	var from_self: Array[Vector2i] = self_finder.find_path(Vector2i(1, 1), Vector2i(5, 1))
	_check("起点被自己占据时仍能寻路", from_self.size() == 4)
	_check("寻路后起点的固体状态被还原", self_finder.is_cell_solid(Vector2i(1, 1)))


# ---------------------------------------------------------------- 6. 格子类型

func _test_cell_kinds() -> void:
	var grid: GridState = _make_grid()
	grid.set_cell_kind(Vector2i(3, 1), CellKind.Type.PASSABLE_COVER)
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))
	var passable: Vector2i = Vector2i(3, 1)
	_check("可通过掩体不是固体", not finder.is_cell_solid(passable))
	var path: Array[Vector2i] = finder.find_path(Vector2i(2, 1), Vector2i(4, 1))
	_check("可通过掩体可以走上去（步数 2）", path.size() == 2 and _contains(path, passable))

	var blocked_grid: GridState = _make_grid()
	blocked_grid.set_cell_kind(Vector2i(3, 1), CellKind.Type.IMPASSABLE_COVER)
	var blocked_finder: BattlePathfinder = _pathfinder(blocked_grid, Callable(self, "_alive_only"))
	_check("不可通过掩体是固体", blocked_finder.is_cell_solid(passable))
	_check("不可通过掩体不能踩（绕行）", not _contains(
		blocked_finder.find_path(Vector2i(2, 1), Vector2i(4, 1)), passable))


# ---------------------------------------------------------------- 7. 动态同步

func _test_dynamic_sync() -> void:
	var grid: GridState = _make_grid()
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))
	var wall: Vector2i = Vector2i(3, 1)

	_check("加墙前是直线 3 步", finder.find_path(Vector2i(2, 1), Vector2i(5, 1)).size() == 3)

	grid.set_cell_kind(wall, CellKind.Type.BLOCKER)
	finder.sync_cell(wall)

	_check("加墙并 sync_cell 后立刻变成绕行", finder.find_path(Vector2i(2, 1), Vector2i(5, 1)).size() > 3)
	_check("sync_cell 后该格变为固体", finder.is_cell_solid(wall))

	grid.set_cell_kind(wall, CellKind.Type.OPEN)
	finder.sync_cell(wall)
	_check("拆墙并 sync_cell 后恢复直线 3 步", finder.find_path(Vector2i(2, 1), Vector2i(5, 1)).size() == 3)
	_check("sync_cell 后该格不再是固体", not finder.is_cell_solid(wall))

	# 单位落格后不 sync 会踩到人 —— 这里验证 sync_cells 批量接口同样生效
	grid.place_unit(5, wall)
	finder.sync_cells([wall])
	_check("批量 sync_cells 后占用格变固体", finder.is_cell_solid(wall))


# ---------------------------------------------------------------- 8. 边界

## 门感知：闭合门挡住普通路径；AI 规划路径必须穿过门，且门格不能是最终目的地。
func _test_door_aware_route() -> void:
	var grid: GridState = _make_grid(Vector2i(12, 8))
	for y: int in 8:
		if y != 4:
			grid.set_cell_kind(Vector2i(5, y), CellKind.Type.IMPASSABLE_COVER)
	grid.set_door(Vector2i(5, 4), CellKind.Type.IMPASSABLE_COVER)
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))
	_check("闭门时普通寻路无路", finder.find_path(Vector2i(2, 4), Vector2i(8, 4)).is_empty())
	var plan: Array[Vector2i] = finder.find_path_through_doors(Vector2i(2, 4), Vector2i(8, 4))
	_check("门感知规划能找到路", not plan.is_empty())
	_check("门感知路径包含门格", _contains(plan, Vector2i(5, 4)))
	grid.set_door_open(Vector2i(5, 4), true)
	finder.sync_cell(Vector2i(5, 4))
	var after: Array[Vector2i] = finder.find_path(Vector2i(2, 4), Vector2i(8, 4))
	_check("开门后普通寻路可穿门", not after.is_empty() and _contains(after, Vector2i(5, 4)))
	_check("门格不是终点", after[after.size() - 1] != Vector2i(5, 4))


func _test_edge_cases() -> void:
	var grid: GridState = _make_grid(Vector2i(10, 8))
	var finder: BattlePathfinder = _pathfinder(grid, Callable(self, "_alive_only"))

	_check("目标越界 -> 空路径", finder.find_path(Vector2i(1, 1), Vector2i(25, 25)).is_empty())
	_check("起点越界 -> 空路径", finder.find_path(Vector2i(-1, 0), Vector2i(5, 5)).is_empty())
	_check("越界 -> steps_between = -1", finder.steps_between(Vector2i(1, 1), Vector2i(25, 25)) == -1)
	_check("棋盘尺寸被正确读取", finder.grid_size() == Vector2i(10, 8))
	_check("角落到对角角落可达", finder.is_reachable(Vector2i(0, 0), Vector2i(9, 7)))
	_check("角落到对角角落步数 = 切比雪夫 9", finder.steps_between(Vector2i(0, 0), Vector2i(9, 7)) == 9)


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
