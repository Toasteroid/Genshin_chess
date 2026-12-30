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
## occupant unit_id -> side（int）。可选：用于「友军可穿过、敌军挡路」的 pass_side 规则（用户 2026-12-30 第 2 轮 bug 7）。
var _unit_side_lookup: Callable = Callable()
## Vector2i -> int（_SOLID_*）。用于 find_path 临时解除「起点自身占用」后精确还原。
var _solid_reason: Dictionary = {}
## 曾经/当前有单位占用的格（刷新时重算占用固体用）：死亡/倒地/撤离/心控改阵营都不改棋盘格，
## 但会改变 occupant_blocks 结果 —— 只靠 GridState 脏格不够（bug 4 双真相根因）。
var _occupied_cells: Dictionary = {}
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


## 注入「单位 id -> 阵营 side」查询（BattleScenario.make_pathfinder 调用；可不注入 = 无友军穿行规则）。
func set_unit_side_lookup(lookup: Callable) -> void:
	_unit_side_lookup = lookup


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
	_occupied_cells.clear()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			_solid_reason[cell] = _compute_solid_reason(cell)
			_astar.set_point_solid(cell, int(_solid_reason[cell]) != _SOLID_NONE)
			if _grid.get_occupant(cell) >= 0:
				_occupied_cells[cell] = true

	# 拓扑改完统一刷新，保证后续寻路用的不是过期结果（AGENTS.md §3.3）
	_astar.update()
	_ready = true


## 单格同步：改了某个格子的地形或占用之后调用（内部会 update()）。
func sync_cell(cell: Vector2i) -> void:
	if not _ready:
		return
	if not _astar.is_in_boundsv(cell):
		return
	_apply_cell(cell, _compute_solid_reason(cell))
	if _grid.get_occupant(cell) >= 0:
		_occupied_cells[cell] = true
	else:
		_occupied_cells.erase(cell)
	_astar.update()


## 批量同步（例如一次摆放多个单位之后）。
func sync_cells(cells: Array) -> void:
	if not _ready:
		return
	var touched: bool = false
	for cell: Vector2i in cells:
		if not _astar.is_in_boundsv(cell):
			continue
		if _apply_cell(cell, _compute_solid_reason(cell)):
			touched = true
		if _grid.get_occupant(cell) >= 0:
			_occupied_cells[cell] = true
		else:
			_occupied_cells.erase(cell)
	if touched:
		_astar.update()


## 写一格固体到 _solid_reason 与 A*；返回是否真的变化。唯一写入口（rebuild 除外）。
func _apply_cell(cell: Vector2i, reason: int) -> bool:
	var want_solid: bool = reason != _SOLID_NONE
	var old_reason: int = int(_solid_reason.get(cell, _SOLID_NONE))
	if old_reason == reason and _astar.is_point_solid(cell) == want_solid:
		return false
	_solid_reason[cell] = reason
	_astar.set_point_solid(cell, want_solid)
	return true


# ---------------------------------------------------------------- 查询

## A* 网格里**当前缓存**的固体值（不触发刷新；诊断/测试守卫用，业务查询请用 is_cell_solid / solid）。
func cached_solid(cell: Vector2i) -> bool:
	if not _ready or not _astar.is_in_boundsv(cell):
		return true
	return _astar.is_point_solid(cell)


## 该格是否不可通行（地形或占用）。先刷新（消费脏格 + 重算占用格状态）→ 与 A* 同一真相。
func is_cell_solid(cell: Vector2i) -> bool:
	if not _ready or not _astar.is_in_boundsv(cell):
		return true
	refresh()
	return _compute_solid_reason_for(cell, -1) != _SOLID_NONE


func is_terrain_solid(cell: Vector2i) -> bool:
	if _grid == null:
		return true
	return not _grid.is_terrain_walkable(cell)


func is_occupant_solid(cell: Vector2i) -> bool:
	if not _ready:
		return false
	return _compute_solid_reason_for(cell, -1) == _SOLID_OCCUPANT


## 刷新固体（唯一入口，bug 4「双真相」根因修复）：
##   ① 消费 GridState 脏格（任何 place_unit / remove_unit / set_cell_kind —— 含不走 MoveCommit 的位移）；
##   ② 重算所有「有单位占用」的格（临时清理）：死亡 / 倒地 / 撤离 / 心控改阵营只改 UnitState 状态、
##      不标棋盘脏格 —— 旧代码的 A* 仍把尸体当 solid（BFS 却按最新状态算），
##      于是黄区里出现「BFS 12 步可达、A* 绕路 13 步」→ 行动构造失败（u8 -> 108,37）。
##      MoveRange / find_path / is_cell_solid 都先调本方法，保证 BFS 与 A* 同一真相。
func refresh() -> void:
	if _grid == null or not _ready:
		return
	var touched: bool = false
	var candidates: Dictionary = {}
	if _grid.has_method("take_dirty_cells"):
		for cell: Vector2i in _grid.take_dirty_cells():
			if _astar.is_in_boundsv(cell):
				candidates[cell] = true
	if _unit_side_lookup.is_valid() or _occupant_blocks.is_valid():
		for cell: Vector2i in _occupied_cells.keys():
			if _astar.is_in_boundsv(cell):
				candidates[cell] = true
	for cell: Vector2i in candidates.keys():
		var reason: int = _compute_solid_reason(cell)
		if _apply_cell(cell, reason):
			touched = true
		if _grid.get_occupant(cell) >= 0:
			_occupied_cells[cell] = true
		else:
			_occupied_cells.erase(cell)
	if touched:
		_astar.update()


## 找路。返回**不含起点**的格子序列；无路可走返回空数组。
## 起点即使被走的人自己占着也允许出发（临时解除该格的占用固体）。
## ignore_occupants=true：飞行单位「穿人不穿墙」——临时解除所有单位占用，只保留地形阻挡。
## pass_side >= 0：同阵营（side == pass_side）的**活单位**挡路规则临时解除（友军可穿过、但不可停留，
## 目标格若被占仍不可达）；敌军/地形照样挡路（用户 2026-12-30 第 2 轮 bug 7）。
func find_path(from_cell: Vector2i, to_cell: Vector2i, ignore_occupants: bool = false,
		pass_side: int = -1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _ready:
		return result
	refresh()
	if not _astar.is_in_boundsv(from_cell) or not _astar.is_in_boundsv(to_cell):
		return result
	if from_cell == to_cell:
		return result

	var lifted_cells: Array[Vector2i] = []
	var lifted_set: Dictionary = {}
	if ignore_occupants:
		for cell: Vector2i in _occupied_cells.keys():
			if int(_solid_reason.get(cell, _SOLID_NONE)) == _SOLID_OCCUPANT and not lifted_set.has(cell):
				lifted_cells.append(cell)
				lifted_set[cell] = true
	elif pass_side >= 0 and _unit_side_lookup.is_valid():
		for cell: Vector2i in _occupied_cells.keys():
			if cell == to_cell:
				continue
			if int(_solid_reason.get(cell, _SOLID_NONE)) != _SOLID_OCCUPANT:
				continue
			var occupant: int = _grid.get_occupant(cell)
			if occupant >= 0 and int(_unit_side_lookup.call(occupant)) == pass_side:
				lifted_cells.append(cell)
				lifted_set[cell] = true
	for cell: Vector2i in lifted_cells:
		_astar.set_point_solid(cell, false)
	if not lifted_cells.is_empty():
		_astar.update()

	# 起点是「自己占着」的格子：临时解除，否则 AStarGrid2D 会直接返回空路径。
	var lifted_start: bool = is_occupant_solid(from_cell) and not lifted_set.has(from_cell)
	if lifted_start:
		_astar.set_point_solid(from_cell, false)
		_astar.update()

	var ids: Array = _astar.get_id_path(from_cell, to_cell)

	if lifted_start:
		_astar.set_point_solid(from_cell, true)
	for cell: Vector2i in lifted_cells:
		_astar.set_point_solid(cell, true)
	if lifted_start or not lifted_cells.is_empty():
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
	return solid_for(cell, -1)


## 带穿行规则的固体判定（MoveRange / AI 站位共用；唯一公式见 _compute_solid_reason_for）：
##   ignore_units=true → 只看地形；否则活单位阻挡，但同阵营（side == pass_side）单位可穿过。
func solid_for(cell: Vector2i, pass_side: int = -1, ignore_units: bool = false) -> bool:
	if _grid == null:
		return true
	if ignore_units:
		return not _grid.is_terrain_walkable(cell)
	return _compute_solid_reason_for(cell, pass_side) != _SOLID_NONE


## 门感知寻路：只给 AI 规划用。把所有闭合门临时视为可通行，
## 找到一条真实路线；执行时仍由 DoorAction 逐扇打开。
func find_path_through_doors(from_cell: Vector2i, to_cell: Vector2i, pass_side: int = -1) -> Array[Vector2i]:
	refresh()
	var closed: Array[Vector2i] = []
	for cell: Vector2i in _grid.door_cells():
		if not _grid.is_door_open(cell) and _astar.is_in_boundsv(cell):
			closed.append(cell)
			_astar.set_point_solid(cell, false)
	if not closed.is_empty():
		_astar.update()
	var path: Array[Vector2i] = find_path(from_cell, to_cell, false, pass_side)
	for cell: Vector2i in closed:
		_astar.set_point_solid(cell, true)
	if not closed.is_empty():
		_astar.update()
	return path


func is_reachable(from_cell: Vector2i, to_cell: Vector2i, ignore_occupants: bool = false,
		pass_side: int = -1) -> bool:
	if from_cell == to_cell:
		return _ready and _astar.is_in_boundsv(from_cell)
	return not find_path(from_cell, to_cell, ignore_occupants, pass_side).is_empty()


## 可达时返回步数（= 切比雪夫距离，因为 8 连通最优步数恒等于它），否则 -1。
func steps_between(from_cell: Vector2i, to_cell: Vector2i, ignore_occupants: bool = false,
		pass_side: int = -1) -> int:
	if from_cell == to_cell:
		return 0 if is_reachable(from_cell, to_cell) else -1
	var path: Array[Vector2i] = find_path(from_cell, to_cell, ignore_occupants, pass_side)
	return -1 if path.is_empty() else path.size()


# ---------------------------------------------------------------- 内部

func _compute_solid_reason(cell: Vector2i) -> int:
	return _compute_solid_reason_for(cell, -1)


## 固体唯一公式：地形 → 占用（不死/不倒/不撤离）→ pass_side 同阵营单位可穿过。
func _compute_solid_reason_for(cell: Vector2i, pass_side: int) -> int:
	if not _grid.is_terrain_walkable(cell):
		return _SOLID_TERRAIN
	var occupant: int = _grid.get_occupant(cell)
	if occupant == -1:
		return _SOLID_NONE
	if _occupant_blocks.is_valid() and not bool(_occupant_blocks.call(occupant)):
		return _SOLID_NONE
	if pass_side >= 0 and _unit_side_lookup.is_valid():
		var side_value: Variant = _unit_side_lookup.call(occupant)
		if side_value != null and int(side_value) == pass_side:
			return _SOLID_NONE
	return _SOLID_OCCUPANT
