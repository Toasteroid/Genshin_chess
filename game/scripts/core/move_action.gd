class_name MoveAction
extends BattleAction
## 逻辑层：逐格移动行动。每走完一格开放一次 MOVE_TILE 插入点，
## 这样「敌人踏入 LoS 的第一格就被监视射击」天然成立。
##
## 与具体棋盘解耦：把「落格」与「是否还活着」通过 Callable 注入，
## 因此本类不依赖 GridState，方便测试与复用。


var unit_id: int = -1
var path: Array[Vector2i] = []

var _index: int = 0
var _on_enter: Callable
var _is_alive: Callable
var _motive: float = 0.0
var _begin_emitted: bool = false
var _end_emitted: bool = false


func _init(
	p_unit_id: int,
	p_path: Array[Vector2i],
	p_on_enter: Callable = Callable(),
	p_is_alive: Callable = Callable(),
	p_motive: float = 0.0
) -> void:
	unit_id = p_unit_id
	path = p_path
	_on_enter = p_on_enter
	_is_alive = p_is_alive
	_motive = p_motive


func step() -> InterruptContext:
	# 移动开始前的插入点（借机攻击之类的「你还没走」时机）
	if not _begin_emitted:
		_begin_emitted = true
		return InterruptContext.make(
			InterruptContext.Point.MOVE_BEGIN, unit_id, path[0], path[0]
		)

	if _index >= path.size():
		complete()
		if not _end_emitted:
			_end_emitted = true
			var last_cell: Vector2i = path[path.size() - 1] if not path.is_empty() else Vector2i(-1, -1)
			return InterruptContext.make(
				InterruptContext.Point.MOVE_END, unit_id, last_cell, last_cell
			)
		return null

	# 被插队行动打死 / 倒地 / 撤离 -> 剩余移动取消
	if _is_alive.is_valid() and not bool(_is_alive.call(unit_id)):
		abort()
		return null

	var from_cell: Vector2i = path[_index - 1] if _index > 0 else path[_index]
	var to_cell: Vector2i = path[_index]
	_index += 1

	if _on_enter.is_valid():
		_on_enter.call(unit_id, to_cell)

	return InterruptContext.make(InterruptContext.Point.MOVE_TILE, unit_id, from_cell, to_cell)


func tiles_done() -> int:
	return _index


func tiles_total() -> int:
	return path.size()


func interrupt_motive() -> float:
	return _motive


func interrupt_unit_id() -> int:
	return unit_id


func label() -> String:
	return "move(u%d %d/%d)" % [unit_id, _index, path.size()]
