class_name BattleDirector
extends RefCounted
## 逻辑层：战斗行动栈（回合外插入行动的唯一调度者）。
##
## 为什么不是「回合状态机」：
##   本作有大量自身回合之外的行动，且可以发生在任何时刻。若用「我方阶段 / 敌方阶段」
##   的状态机，每个新反应技能都要在状态机里加分支。改用行动栈后：
##     主动行动（移动 / 开火 / 换弹 / 蹲伏 / 监视）只是栈上的普通行动；
##     回合外行动（监视开火、借机攻击……）由 InterruptSource 在插入点插入栈顶；
##     被插队的行动挂起，插队行动结束后自动从下一个原子步继续。
##
## 栈的形状（一次「敌人移动时被监视射击」）：
##     [0] MoveAction(敌人, 3->4->5->6)      ← 在 4 之后挂起
##     [1] OverwatchShotAction(我 A)          ← 正在执行
##   A 结束后弹栈，敌人继续 5、6；若 5 又触发别的监视者，再压栈。
##
## 约束：
##   1. 每个插入点内，同一触发源只应返回一次行动（由来源自身维护）。
##   2. 最大嵌套深度默认 8，超过则丢弃剩余插入并记录到 trace，防止死循环。
##   3. 步数预算默认 100000，超过则判定为失控并中止。


const DEFAULT_MAX_NESTING: int = 8
const DEFAULT_MAX_STEPS: int = 100000

## run_until_blocked() 的返回状态
enum RunState {
	IDLE,            ## 栈空，等编排层压下一个动作
	WAITING_INPUT,   ## 有动作在等外部输入（玩家 / AI）
	RUNNING,         ## 单次调用内没跑完也没阻塞（理论上不该出现，只可能是撞到步数上限）
}


var _stack: Array[BattleAction] = []
var _sources: Array[InterruptSource] = []
var _trace: Array[String] = []
var _max_nesting: int = DEFAULT_MAX_NESTING
var _step_budget: int = DEFAULT_MAX_STEPS
var _aborted_by_budget: bool = false


func _init(p_max_nesting: int = DEFAULT_MAX_NESTING) -> void:
	_max_nesting = maxi(1, p_max_nesting)


# ---------------------------------------------------------------- 配置

func register_source(source: InterruptSource) -> void:
	if source != null:
		_sources.append(source)


func unregister_source(source: InterruptSource) -> void:
	_sources.erase(source)


func clear_sources() -> void:
	_sources.clear()


func set_step_budget(budget: int) -> void:
	_step_budget = maxi(1, budget)


# ---------------------------------------------------------------- 栈

func push(action: BattleAction) -> void:
	if action != null:
		_stack.append(action)


func stack_size() -> int:
	return _stack.size()


func depth() -> int:
	return _stack.size()


func current_action() -> BattleAction:
	if _stack.is_empty():
		return null
	return _stack.back()


func trace() -> Array[String]:
	return _trace


func clear_trace() -> void:
	_trace.clear()


func was_aborted_by_budget() -> bool:
	return _aborted_by_budget


# ---------------------------------------------------------------- 主循环

## 一直跑到行动栈清空。返回 true 表示正常结束，false 表示被预算中止。
func run() -> bool:
	var steps: int = 0
	while not _stack.is_empty():
		steps += 1
		if steps > _step_budget:
			_aborted_by_budget = true
			_trace.append("ABORT: 超出步数预算 %d" % _step_budget)
			return false
		step_once()
	return true


## 推进到「栈空」或「有动作在等外部输入」为止。
## B 方案：表现层调用本方法 -> 播动画 -> 再调用本方法，逻辑层从不自己 await。
func run_until_blocked() -> int:
	var steps: int = 0
	while not _stack.is_empty():
		if _has_blocking_action():
			return RunState.WAITING_INPUT
		steps += 1
		if steps > _step_budget:
			_aborted_by_budget = true
			_trace.append("ABORT: run_until_blocked 超出步数预算 %d" % _step_budget)
			return RunState.RUNNING
		step_once()
	return RunState.IDLE


## 栈顶是否在等外部输入。
## 只看栈顶：阻塞的是「目前唯一能推进的那一个」，
## 下层即使阻塞（例如 UnitTurnAction 在等玩家），压上来的行动仍然应该先跑。
func _has_blocking_action() -> bool:
	if _stack.is_empty():
		return false
	var top: BattleAction = _stack.back()
	return not top.is_finished() and top.needs_external_input()


func has_blocking_action() -> bool:
	return _has_blocking_action()


func is_idle() -> bool:
	return _stack.is_empty()


## 执行一个原子步（供测试与逐帧驱动使用）。返回是否还有剩余行动。
func step_once() -> bool:
	if _stack.is_empty():
		return false

	var current: BattleAction = _stack.back()
	if current.is_finished():
		_stack.pop_back()
		return true

	var context: InterruptContext = current.step()

	# 必须先开放插入点、再弹栈：否则「已完成行动 -> 插入新行动」会变成 1:1 替换，
	# 嵌套深度永远不增长，深度上限形同虚设。
	if context != null:
		_open_insertion_point(context)

	if current.is_finished():
		_trace.append("%s -> %s" % [current.label(), _status_name(current.status)])
		# 插入的行动可能已经压在 current 之上，因此按身份移除而不是弹栈顶。
		var index: int = _stack.find(current)
		if index >= 0:
			_stack.remove_at(index)
	else:
		_trace.append("%s" % current.label())

	return not _stack.is_empty()


## 让所有中断源响应一个插入点，把要插队的行动压栈。
func _open_insertion_point(context: InterruptContext) -> void:
	var candidates: Array[BattleAction] = []
	for source: InterruptSource in _sources:
		for action: BattleAction in (source.poll(context) as Array):
			if action != null:
				candidates.append(action)

	if candidates.is_empty():
		return

	candidates.sort_custom(_compare_actions)

	# 按排序结果的「反序」压栈，使 candidates[0] 成为栈顶、最先执行。
	for index: int in range(candidates.size() - 1, -1, -1):
		var action: BattleAction = candidates[index]
		if _stack.size() >= _max_nesting:
			_trace.append("DROP: 嵌套深度达到上限 %d，丢弃 %s" % [_max_nesting, action.label()])
			continue
		_stack.push_back(action)
		_trace.append("INSERT %s @ %s" % [action.label(), context.point_name(context.point)])


static func _compare_actions(a: BattleAction, b: BattleAction) -> bool:
	var priority_a: int = a.interrupt_priority()
	var priority_b: int = b.interrupt_priority()
	if priority_a != priority_b:
		return priority_a > priority_b

	var motive_a: float = a.interrupt_motive()
	var motive_b: float = b.interrupt_motive()
	if motive_a > motive_b:
		return true
	if motive_a < motive_b:
		return false

	return a.interrupt_unit_id() < b.interrupt_unit_id()


static func _status_name(status: int) -> String:
	match status:
		BattleAction.Status.COMPLETED:
			return "COMPLETED"
		BattleAction.Status.ABORTED:
			return "ABORTED"
		_:
			return "RUNNING"
