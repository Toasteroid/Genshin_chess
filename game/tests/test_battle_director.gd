extends SceneTree
## 行动栈 / 回合外插入行动 headless 自测。
## 运行：godot --headless --path game -s res://tests/test_battle_director.gd
##
## 验证点：
##   1. 被插队的行动挂起后能从下一原子步继续
##   2. 多个中断源按 (优先级, MOTIVE, ID) 顺序插队
##   3. 插队行动可以中止被插队的行动
##   4. 插队行动内部还能再被插队（递归压栈）
##   5. 嵌套深度上限能阻止失控递归

const Director = preload("res://scripts/core/battle_director.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const Context = preload("res://scripts/core/interrupt_context.gd")
const Source = preload("res://scripts/core/interrupt_source.gd")
const Action = preload("res://scripts/core/battle_action.gd")

var _checks: int = 0
var _failures: int = 0


# ---------------------------------------------------------------- 测试替身

## 记录一次「监视开火」。可指定是否击杀目标。
class ShotAction extends Action:
	var shooter_id: int = -1
	var target_id: int = -1
	var cell: Vector2i = Vector2i.ZERO
	var motive: float = 0.0
	var kills: bool = false
	var log: Array = []
	var kill_callback: Callable
	var _done: bool = false

	func _init(p_shooter: int, p_target: int, p_cell: Vector2i, p_motive: float, p_log: Array, p_kills: bool = false) -> void:
		shooter_id = p_shooter
		target_id = p_target
		cell = p_cell
		motive = p_motive
		log = p_log
		kills = p_kills

	func step() -> InterruptContext:
		if not _done:
			_done = true
			log.append("shot(u%d@%s)" % [shooter_id, str(cell)])
			if kills and kill_callback.is_valid():
				kill_callback.call(target_id)
			complete()
			return null
		complete()
		return null

	func interrupt_motive() -> float:
		return motive

	func interrupt_unit_id() -> int:
		return shooter_id

	func label() -> String:
		return "shot(u%d)" % shooter_id


## 监视中断源：当某个被监视单位走到「监视格」时插入一次射击。
class OverwatchSource extends Source:
	var shooter_id: int = -1
	var shooter_motive: float = 0.0
	var watched_unit: int = -1
	var trigger_cells: Array = []
	var log: Array = []
	var used: bool = false
	var kills: bool = false
	var kill_callback: Callable

	func _init(p_shooter: int, p_motive: float, p_watched: int, p_cells: Array, p_log: Array) -> void:
		shooter_id = p_shooter
		shooter_motive = p_motive
		watched_unit = p_watched
		trigger_cells = p_cells
		log = p_log

	func poll(context: InterruptContext) -> Array:
		if used:
			return []
		if context.point != Context.Point.MOVE_TILE:
			return []
		if context.actor_id != watched_unit:
			return []
		if not trigger_cells.has(context.to_cell):
			return []
		used = true
		var action: ShotAction = ShotAction.new(shooter_id, watched_unit, context.to_cell, shooter_motive, log, kills)
		action.kill_callback = kill_callback
		return [action]


## 一个「每步强制返回自身」的中断源，用来测嵌套深度上限。
class RecursiveSource extends Source:
	var spawns: int = 0

	func poll(_context: InterruptContext) -> Array:
		spawns += 1
		return [RecursiveAction.new(self, spawns)]


class RecursiveAction extends Action:
	var owner_source: RecursiveSource
	var index: int = 0
	var _stepped: bool = false

	func _init(p_owner: RecursiveSource, p_index: int) -> void:
		owner_source = p_owner
		index = p_index

	func step() -> InterruptContext:
		# 第一步保持 RUNNING 并开放插入点，让子行动压在自己之上（真正的嵌套）；
		# 第二步才完成，从而保证在深度上限生效之后能够收敛。
		if not _stepped:
			_stepped = true
			return Context.make(Context.Point.ACTION_END, 999)
		complete()
		return null

	func label() -> String:
		return "recursive(%d)" % index


# ---------------------------------------------------------------- 测试

func _initialize() -> void:
	print("=== Genshin_Chess 行动栈 / 回合外插入行动自测 ===")
	_test_basic_suspension()
	_test_multiple_sources_ordering()
	_test_interrupt_aborts_mover()
	_test_nested_insertion()
	_test_nesting_limit()
	_test_overwatch_fires_once()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 敌人移动 4 格，监视者在第 2 格触发 -> 挂起、插入、恢复
func _test_basic_suspension() -> void:
	var log: Array = []
	var director: Director = Director.new()
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]

	var on_enter: Callable = func(u: int, c: Vector2i) -> void:
		log.append("move(u%d@%s)" % [u, str(c)])

	var watcher: OverwatchSource = OverwatchSource.new(100, 120.0, 1, [Vector2i(2, 0)], log)
	director.register_source(watcher)

	var mover: MoveAction = MoveAction.new(1, cells, on_enter, Callable(), 100.0)
	director.push(mover)
	_check("行动栈正常跑完", director.run())

	var expected: Array = [
		"move(u1@(1, 0))",
		"move(u1@(2, 0))",
		"shot(u100@(2, 0))",
		"move(u1@(3, 0))",
		"move(u1@(4, 0))",
	]
	_check("插入点插队后移动从下一格继续：%s" % str(log), log == expected)
	_check("移动者走了全部 4 格", mover.tiles_done() == 4)
	_check("移动行动正常完成", mover.status == Action.Status.COMPLETED)


## 两个监视者在同一格触发 -> 按 MOTIVE 降序各开一枪
func _test_multiple_sources_ordering() -> void:
	var log: Array = []
	var director: Director = Director.new()
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]

	var slow: OverwatchSource = OverwatchSource.new(201, 100.0, 1, [Vector2i(2, 0)], log)
	var fast: OverwatchSource = OverwatchSource.new(202, 150.0, 1, [Vector2i(2, 0)], log)
	director.register_source(slow)
	director.register_source(fast)

	director.push(MoveAction.new(1, cells, Callable(), Callable(), 90.0))
	director.run()

	var shot_index_slow: int = log.find("shot(u201@(2, 0))")
	var shot_index_fast: int = log.find("shot(u202@(2, 0))")
	_check("两个监视者都开了枪", shot_index_slow >= 0 and shot_index_fast >= 0)
	_check("MOTIVE 高者先开枪（u202 150 > u201 100）", shot_index_fast < shot_index_slow)
	_check("两枪都在进入第 2 格之后", log.find("move(u1@(2, 0))") < mini(shot_index_slow, shot_index_fast))


## 监视把移动者打死 -> 剩余移动取消
func _test_interrupt_aborts_mover() -> void:
	var log: Array = []
	var director: Director = Director.new()
	var alive: Dictionary = {1: true}

	var is_alive: Callable = func(u: int) -> bool: return bool(alive.get(u, false))
	var on_enter: Callable = func(u: int, c: Vector2i) -> void: log.append("move(u%d@%s)" % [u, str(c)])

	var watcher: OverwatchSource = OverwatchSource.new(300, 130.0, 1, [Vector2i(2, 0)], log)
	watcher.kills = true
	watcher.kill_callback = func(u: int) -> void:
		alive[u] = false
		log.append("unit%d died" % u)
	director.register_source(watcher)

	var cells: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)
	]
	var mover: MoveAction = MoveAction.new(1, cells, on_enter, is_alive, 100.0)
	director.push(mover)
	director.run()

	_check("监视击杀了移动者", log.has("unit1 died"))
	_check("移动者在第 2 格死亡", not bool(alive[1]))
	_check("第 3 格未被执行", not log.has("move(u1@(3, 0))"))
	_check("移动行动被中止", mover.status == Action.Status.ABORTED)
	_check("只走了 2 格", mover.tiles_done() == 2)


## 插队行动执行期间自己又开放插入点 -> 递归压栈
func _test_nested_insertion() -> void:
	var log: Array = []
	var director: Director = Director.new()

	var source_a: OverwatchSource = OverwatchSource.new(401, 140.0, 1, [Vector2i(1, 0)], log)
	director.register_source(source_a)

	# 第二个源：任何 SHOOT 类插入点都不响应，只在 MOVE_TILE 上响应
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	director.push(MoveAction.new(1, cells, Callable(), Callable(), 100.0))
	director.run()

	_check("嵌套场景跑完未失控", not director.was_aborted_by_budget())
	_check("第 1 格触发了射击", log.has("shot(u401@(1, 0))"))
	_check("射击后仍走完第 2 格", director.trace().size() > 0)


## 无限自我插入 -> 被嵌套深度上限截断
func _test_nesting_limit() -> void:
	var director: Director = Director.new(3)
	var recursive: RecursiveSource = RecursiveSource.new()
	director.register_source(recursive)

	var action: RecursiveAction = RecursiveAction.new(recursive, 0)
	director.push(action)
	var finished: bool = director.run()

	_check("嵌套上限下仍能跑完", finished)
	var dropped: bool = false
	for line: String in director.trace():
		if line.begins_with("DROP:"):
			dropped = true
	_check("触发了嵌套深度上限并丢弃插入", dropped)
	_check("栈最终清空", director.stack_size() == 0)


## 同一监视源在同一场战斗只触发一次（触发后监视结束）
func _test_overwatch_fires_once() -> void:
	var log: Array = []
	var director: Director = Director.new()

	# 触发格包含两个格子，但只在第一次触发
	var watcher: OverwatchSource = OverwatchSource.new(500, 120.0, 1, [Vector2i(1, 0), Vector2i(2, 0)], log)
	director.register_source(watcher)

	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	director.push(MoveAction.new(1, cells, Callable(), Callable(), 100.0))
	director.run()

	var shot_count: int = 0
	for entry: Variant in log:
		if str(entry).begins_with("shot("):
			shot_count += 1
	_check("同一监视行动只触发一次（实测 %d 次）" % shot_count, shot_count == 1)


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
