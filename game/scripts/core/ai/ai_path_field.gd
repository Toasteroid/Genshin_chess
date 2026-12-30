class_name AiPathField
extends RefCounted
## 逻辑层：路径距离场（multi-source BFS over the walkable graph）。
##
## 为什么需要它（用户 2026-12-05 报障）：
##   站位打分原来用**直线距离**衡量「离敌人多远」。屋里有墙时这个数完全没有方向感：
##     · 屋里的人会先贴到「离敌人直线最近的墙角」，而不是朝门走；
##     · 走到门口后又发现「出门会让直线距离变大」，于是干脆不动 —— 卡死在门口。
##   正确口径是**沿可走路线的距离**（门当可开=可过），这样：
##     · 屋里的梯度指向门，而不是指向墙；
##     · 出门会让距离单调变小，AI 才会真的走出去。
##
## 纯计算、只读棋盘；按回合缓存（持有者是 AiDriver），不是游戏状态。

## 没算到的格（超出 max_steps 或不可达）
const UNREACHABLE: int = 1 << 30
## max_steps <= 0 = 不设步数上限，BFS 覆盖整张地图的可达区域。
## 生产调用方传 0；显式正数仍按上限截断（小图单测用）。

const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var _distances: Dictionary = {}
var _max_steps: int = 0
var _sources: int = 0


## 从一组「目标单位所在格」出发，算整张棋盘的路线距离。
## flying=true 时按飞行口径（忽略地形，只看棋子占位）。
static func build(grid: GridState, pathfinder: BattlePathfinder, targets: Array,
		max_steps: int = 80, flying: bool = false) -> AiPathField:
	var field: AiPathField = AiPathField.new()
	if grid == null or targets.is_empty():
		return field
	var limit: int = max_steps
	if limit <= 0:
		limit = maxi(1, grid.get_grid_size().x * grid.get_grid_size().y)
	field._max_steps = limit
	var frontier: Array[Vector2i] = []
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		if cell.x < 0 or field._distances.has(cell):
			continue
		field._distances[cell] = 0
		frontier.append(cell)
		field._sources += 1
	if field._sources == 0:
		return field
	var head: int = 0
	while head < frontier.size():
		var cell: Vector2i = frontier[head]
		head += 1
		var steps: int = int(field._distances[cell])
		if steps >= limit:
			continue
		for dir: Vector2i in DIRS:
			var next: Vector2i = cell + dir
			if field._distances.has(next) or not grid.is_inside(next):
				continue
			if not _passable(next, grid, pathfinder, flying):
				continue
			if dir.x != 0 and dir.y != 0:
				# 与 TacticalPosition.gather / AStar 的对角规则一致：两条正交边也要能过
				if not _passable(Vector2i(cell.x + dir.x, cell.y), grid, pathfinder, flying) \
						or not _passable(Vector2i(cell.x, cell.y + dir.y), grid, pathfinder, flying):
					continue
			field._distances[next] = steps + 1
			frontier.append(next)
	return field


## 门按「可以打开、可以过」算（开门 0 AP）；其它格子**只看地形，不看单位占位**。
## 为什么不能把占位算进来：本场是路线**梯度**（给走位打分用），不是实际移动路径。
## 把单位当障碍会让施法者自己脚下格永远 UNREACHABLE、移动后又出现空洞——
## 评分里「不可达格」与「可达但更远格」互相竞争，就会原地折返。
## 实际落点是否被占由 TacticalPosition.gather / BattlePathfinder 负责。
static func _passable(cell: Vector2i, grid: GridState, pathfinder: BattlePathfinder,
		flying: bool) -> bool:
	if grid.is_door(cell):
		return true
	if flying:
		return true
	if pathfinder != null and pathfinder.is_ready() and pathfinder.is_terrain_solid(cell):
		return false
	return grid.is_terrain_walkable(cell)


## 某格到最近目标的路线距离（格数）。UNREACHABLE = 算不到。
func value_at(cell: Vector2i) -> int:
	return int(_distances.get(cell, UNREACHABLE))


func has(cell: Vector2i) -> bool:
	return _distances.has(cell)


func reached_cells() -> int:
	return _distances.size()


func max_steps() -> int:
	return _max_steps


func source_count() -> int:
	return _sources
