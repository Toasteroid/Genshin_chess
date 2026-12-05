class_name BattlePathfinder
extends RefCounted
## 逻辑层：棋盘寻路（AGENTS.md §3.3 强制使用 AStarGrid2D，禁止通用 AStar2D）。
##
## 职责边界：
##   本类**只读** GridState（格子类型 / 占用），不修改棋盘，也不持有棋盘状态。
##   落格仍由 GridState.place_unit / remove_unit 完成（唯一所有者，A-17）。
##
## 为什么需要这个类：
##   MoveAction 要求调用方**先把路径算好**（R-03 的移动计价也依赖步数），
##   而 AStarGrid2D 是「脏了必须 update()」的有状态对象。
##   把它们关在一个类里，是为了让「过期寻路结果」这个坑只有一处入口。
##
## 三条硬口径：
##   1. rebuild() / sync_cell() 是唯一写入入口，且结尾强制 update()（AGENTS §3.3）。
##   2. 地形不可走（IMPASSABLE_COVER / BLOCKER）与「被阻挡中的单位占用」都是固体；
##      倒地者不阻挡（R-16），由构造时注入的 occupant_blocks 决定，本类不猜。
##   3. 返回的路径**不含起点**，正好是 MoveAction 的 path 参数形态。
##
## 关于切比雪夫（R-03）：
##   AStarGrid2D 内部对斜向的权重由引擎决定（可能是 √2），本类不去改它 ——
##   因为 AP 计价用的是**步数**（path.size()），而 8 连通下最优步数恒等于
##   切比雪夫距离，所以「移动用切比雪夫」这条规则不受引擎权重影响。
##   启发函数固定取 HEURISTIC_CHEBYSHEV：无论斜向是 1 还是 √2 都**不会高估**，
##   因此返回的仍是步数最少的路径。


const _SOLID_NONE: int = 0
const _SOLID_TERRAIN: int = 1
const _SOLID_OCCUPANT: int = 2

const OUT_OF_BOUNDS: Vector2i = Vector2i(-1, -1)


var _grid: GridState = null
var _astar: AStarGrid2D = null
var _occupant_blocks: Callable = Callable()
## Vector2i -> int（_SOLID_*）。用于 find_path 临时解除「起点自身占用」后精确还原。
var _solid_reason: Dictionary = {}
var _ready: bool = false
var _diagonal_mode: int = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES


# ---------------------------------------------------------------- 装配

## occupant_blocks: Callable(unit_id: int) -> bool，返回 true 表示该单位**阻挡**通行。
## 不传时按「一切占用都阻挡」处理（保守，绝不放过穿人）。
func setup(
	p_grid: GridState,
	p_occupant_blocks: Callable = Callable(),
	p_diagonal_mode: int = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
) -> void:
	if p_grid == null:
		push_error("BattlePathfinder: grid 不能为 null")
		return
	_grid = p_grid
	_occupant_blocks = p_occupant_blocks
	_diagonal_mode = p_diagonal_mode
	rebuild()


func is_ready() -> bool:
	return _ready


func grid_size() -> Vector2i:
	return _grid.get_grid_size() if _grid != null else Vector2i.ZERO


## 全量重建：格子尺寸、对角模式、启发函数、全部固体格，最后 update()。
func rebuild() -> void:
	if _grid == null:
		return
	var size: Vector2i = _grid.get_grid_size()
	if size.x <= 0 or size.y <= 0:
		push_error("BattlePathfinder: 非法棋盘尺寸 %s" % str(size))
		return

	_astar = AStarGrid2D.new()
	_astar.set_region(Rect2i(Vector2i.ZERO, size))
	_astar.set_cell_size(Vector2.ONE)
	_astar.set_diagonal_mode(_diagonal_mode)
	_astar.set_default_compute_heuristic(AStarGrid2D.HEURISTIC_CHEBYSHEV)
	_astar.set_default_estimate_heuristic(AStarGrid2D.HEURISTIC_CHEBYSHEV)

	# 顺序很关键（踩过的坑）：必须先 update() 把网格初始化出来，再写固体。
	# 反过来的话，最后那次 update() 会重建 points 数组、把刚写进去的固体全部清掉，
	# 结果是「rebuild 之后一个固体都没有」，只有 sync_cell 才生效 —— 极难发现。
	_astar.update()

	_solid_reason.clear()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			_solid_reason[cell] = _compute_solid_reason(cell)
			_astar.set_point_solid(cell, int(_solid_reason[cell]) != _SOLID_NONE)

	# 拓扑改完统一刷新，保证后续寻路用的不是过期结果（AGENTS.md §3.3）
	_astar.update()
	_ready = true


## 单格同步：改了某个格子的地形或占用之后调用（内部会 update()）。
func sync_cell(cell: Vector2i) -> void:
	if not _ready:
		return
	if not _astar.is_in_boundsv(cell):
		return
	var reason: int = _compute_solid_reason(cell)
	_solid_reason[cell] = reason
	_astar.set_point_solid(cell, reason != _SOLID_NONE)
	_astar.update()


## 批量同步（例如一次摆放多个单位之后）。
func sync_cells(cells: Array) -> void:
	if not _ready:
		return
	var touched: bool = false
	for cell: Vector2i in cells:
		if not _astar.is_in_boundsv(cell):
			continue
		var reason: int = _compute_solid_reason(cell)
		_solid_reason[cell] = reason
		_astar.set_point_solid(cell, reason != _SOLID_NONE)
		touched = true
	if touched:
		_astar.update()


# ---------------------------------------------------------------- 查询

## 该格是否不可通行（地形或占用）。
func is_cell_solid(cell: Vector2i) -> bool:
	if not _ready or not _astar.is_in_boundsv(cell):
		return true
	return _astar.is_point_solid(cell)


func is_terrain_solid(cell: Vector2i) -> bool:
	return int(_solid_reason.get(cell, _SOLID_NONE)) == _SOLID_TERRAIN


func is_occupant_solid(cell: Vector2i) -> bool:
	return int(_solid_reason.get(cell, _SOLID_NONE)) == _SOLID_OCCUPANT


## 找路。返回**不含起点**的格子序列；无路可走返回空数组。
## 起点即使被走的人自己占着也允许出发（临时解除该格的占用固体）。
## ignore_occupants=true：飞行单位「穿人不穿墙」——临时解除所有单位占用，只保留地形阻挡。
func find_path(from_cell: Vector2i, to_cell: Vector2i, ignore_occupants: bool = false) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _ready:
		return result
	if not _astar.is_in_boundsv(from_cell) or not _astar.is_in_boundsv(to_cell):
		return result
	if from_cell == to_cell:
		return result

	var lifted_all: Array[Vector2i] = []
	if ignore_occupants:
		for cell: Vector2i in _solid_reason.keys():
			if int(_solid_reason[cell]) == _SOLID_OCCUPANT:
				lifted_all.append(cell)
				_astar.set_point_solid(cell, false)
		if not lifted_all.is_empty():
			_astar.update()

	# 起点是「自己占着」的格子：临时解除，否则 AStarGrid2D 会直接返回空路径。
	var lifted: bool = is_occupant_solid(from_cell)
	if lifted:
		_astar.set_point_solid(from_cell, false)
		_astar.update()

	var ids: Array = _astar.get_id_path(from_cell, to_cell)

	if lifted:
		_astar.set_point_solid(from_cell, true)
		_astar.update()
	for cell: Vector2i in lifted_all:
		_astar.set_point_solid(cell, true)
	if not lifted_all.is_empty():
		_astar.update()

	if ids.size() <= 1:
		return result
	for index: int in range(1, ids.size()):
		var step: Vector2i = ids[index]
		result.append(step)
	return result


## 这一格是否「不能站」（地形不可走 / 被单位占着）。
## 供一次 BFS 出移动范围时复用同一套固体规则（A-58：单一真相）。
func solid(cell: Vector2i) -> bool:
	if _grid == null:
		return true
	return _compute_solid_reason(cell) != _SOLID_NONE


## 门感知寻路：只给 AI 规划用。把所有闭合门临时视为可通行，
## 找到一条真实路线；执行时仍由 DoorAction 逐扇打开。
func find_path_through_doors(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var closed: Array[Vector2i] = []
	for cell: Vector2i in _grid.door_cells():
		if not _grid.is_door_open(cell) and _astar.is_in_boundsv(cell):
			closed.append(cell)
			_astar.set_point_solid(cell, false)
	if not closed.is_empty():
		_astar.update()
	var path: Array[Vector2i] = find_path(from_cell, to_cell)
	for cell: Vector2i in closed:
		_astar.set_point_solid(cell, true)
	if not closed.is_empty():
		_astar.update()
	return path


func is_reachable(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if from_cell == to_cell:
		return _ready and _astar.is_in_boundsv(from_cell)
	return not find_path(from_cell, to_cell).is_empty()


## 可达时返回步数（= 切比雪夫距离，因为 8 连通最优步数恒等于它），否则 -1。
func steps_between(from_cell: Vector2i, to_cell: Vector2i) -> int:
	if from_cell == to_cell:
		return 0 if is_reachable(from_cell, to_cell) else -1
	var path: Array[Vector2i] = find_path(from_cell, to_cell)
	return -1 if path.is_empty() else path.size()


# ---------------------------------------------------------------- 内部

func _compute_solid_reason(cell: Vector2i) -> int:
	if not _grid.is_terrain_walkable(cell):
		return _SOLID_TERRAIN
	var occupant: int = _grid.get_occupant(cell)
	if occupant == -1:
		return _SOLID_NONE
	if not _occupant_blocks.is_valid():
		return _SOLID_OCCUPANT
	return _SOLID_OCCUPANT if bool(_occupant_blocks.call(occupant)) else _SOLID_NONE
