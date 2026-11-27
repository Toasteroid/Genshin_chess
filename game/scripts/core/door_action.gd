class_name DoorAction
extends BattleAction
## 逻辑层：开/关门。不消耗 AP、不结束回合，只切换 GridState 的门状态。
## 门状态唯一所有者是 GridState；本 Action 只发一次请求。

var _grid: GridState = null
var _unit_id: int = -1
var _cell: Vector2i = Vector2i(-1, -1)
var _sync_cell: Callable = Callable()


func _init(grid: GridState, unit_id: int, cell: Vector2i, sync_cell: Callable = Callable()) -> void:
	_grid = grid
	_unit_id = unit_id
	_cell = cell
	_sync_cell = sync_cell


## 8 邻域内最近的一扇门（固定顺序，保证确定性）；没有返回 (-1,-1)。
static func adjacent_door(grid: GridState, unit_id: int) -> Vector2i:
	if grid == null or not grid.has_unit(unit_id):
		return Vector2i(-1, -1)
	var origin: Vector2i = grid.get_cell_of(unit_id)
	const OFFSETS: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
		Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
	]
	for offset: Vector2i in OFFSETS:
		var cell: Vector2i = origin + offset
		if grid.is_inside(cell) and grid.is_door(cell):
			return cell
	return Vector2i(-1, -1)


func reject_reason() -> String:
	if _grid == null:
		return "没有棋盘"
	if _unit_id < 0 or not _grid.has_unit(_unit_id):
		return "单位不在棋盘上"
	if _cell.x < 0 or not _grid.is_inside(_cell):
		return "门的位置非法"
	if not _grid.is_door(_cell):
		return "这一格不是门"
	var origin: Vector2i = _grid.get_cell_of(_unit_id)
	if maxi(absi(origin.x - _cell.x), absi(origin.y - _cell.y)) > 1:
		return "门不在周围 8 格内"
	return ""


func step() -> InterruptContext:
	var reason: String = reject_reason()
	if not reason.is_empty():
		push_error("DoorAction: " + reason)
		abort()
		return null
	var was_open: bool = _grid.is_door_open(_cell)
	if not _grid.set_door_open(_cell, not was_open):
		push_error("DoorAction: 切换门状态失败 %s" % str(_cell))
		abort()
		return null
	if _sync_cell.is_valid():
		_sync_cell.call(_cell)
	complete()
	return null


func label() -> String:
	return "开门/关门"
