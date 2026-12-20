class_name MoveAction
extends BattleAction
## 逻辑层：逐格移动行动。每走完一格开放一次 MOVE_TILE 插入点，
## 这样「敌人踏入 LoS 的第一格就被监视射击」天然成立。
##
## 与具体棋盘解耦：把「落格」与「是否还活着」通过 Callable 注入，
## 因此本类不依赖 GridState，方便测试与复用。


var unit_id: int = -1
var path: Array[Vector2i] = []
## 本次移动的 AP 代价（R-27）。为 null 表示不收费（既有调用方保持原行为）。
var ap_cost: ApEconomy.Cost = null
## 扣费失败时的原因，供编排层/表现层读取（如 "no_ap"）。
var rejected_reason: String = ""

var _index: int = 0
var _on_enter: Callable
var _is_alive: Callable
var _motive: float = 0.0
var _begin_emitted: bool = false
var _end_emitted: bool = false
## 已为哪个 _index 发过 MOVE_TILE_PRE（落格之前的插入点；借机攻击用）
var _pre_index: int = -1
var _cost_paid: bool = false
var _spend_ap: Callable


## spend_ap 由调用方注入（通常是 Callable(unit, "spend_ap")）：
## 本类刻意不依赖 UnitState，扣费规则只存在于状态所有者 + ApEconomy 里（A-13 / A-17）。
func _init(
	p_unit_id: int,
	p_path: Array[Vector2i],
	p_on_enter: Callable = Callable(),
	p_is_alive: Callable = Callable(),
	p_motive: float = 0.0,
	p_ap_cost: ApEconomy.Cost = null,
	p_spend_ap: Callable = Callable()
) -> void:
	unit_id = p_unit_id
	path = p_path
	_on_enter = p_on_enter
	_is_alive = p_is_alive
	_motive = p_motive
	ap_cost = p_ap_cost
	_spend_ap = p_spend_ap


func step() -> InterruptContext:
	# AP 在第一步先付清：付不出就整个移动作废（不允许「走了一半才发现没 AP」）
	if not _cost_paid:
		_cost_paid = true
		if not _pay_move_cost():
			return null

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
	# 落格**之前**的插入点（借机攻击 = 离开之前开火）：每个格子只发一次
	if _pre_index < _index:
		_pre_index = _index
		return InterruptContext.make(
			InterruptContext.Point.MOVE_TILE_PRE, unit_id, from_cell, to_cell
		)
	_index += 1

	if _on_enter.is_valid():
		_on_enter.call(unit_id, to_cell)

	return InterruptContext.make(InterruptContext.Point.MOVE_TILE, unit_id, from_cell, to_cell)


## 扣移动 AP。公式在 ApEconomy.move_cost()，本类只负责「在哪一刻扣」。
## 先校验后扣减由状态所有者的 spend_ap() 保证（AGENTS.md §3.4）。
func _pay_move_cost() -> bool:
	if ap_cost == null:
		return true
	if not _spend_ap.is_valid():
		push_error("MoveAction: 指定了 ap_cost 却没有注入 spend_ap")
		rejected_reason = "no_ap"
		abort()
		return false
	if not bool(_spend_ap.call(ap_cost)):
		rejected_reason = "no_ap"
		abort()
		return false
	return true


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
