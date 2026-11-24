extends SceneTree
## S1 护栏：**唯一推进者**（BattleDriver）的结构不变量。
##
## 钉「结构上不可能并行推进」：重入 kick 只登记补跑；is_running 是唯一真值；force_busy 只改状态。
## 注意：GDScript 的 lambda **按值捕获局部变量**，所以计数器用数组（按引用）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== BattleDriver（唯一推进者）===")
	await _test_basic()
	await _test_reentrant()
	_test_force_busy()
	_test_empty_step()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_basic() -> void:
	var driver: BattleDriver = BattleDriver.new()
	var calls: Array = [0]
	driver.setup(func() -> void: calls[0] += 1)
	_check("初始不在跑", not driver.is_running())
	await driver.kick_and_wait()
	_check("kick 跑了一轮（实际 %d）" % calls[0], calls[0] == 1)
	_check("跑完落到 idle", not driver.is_running())


func _test_reentrant() -> void:
	var driver: BattleDriver = BattleDriver.new()
	var calls: Array = [0]
	# 异步 step：真实地制造「正在跑」的窗口，模拟过渡动画
	driver.setup(func() -> void:
		calls[0] += 1
		for i: int in 3:
			await process_frame)
	driver.kick()
	await process_frame
	_check("第一轮进行中时 is_running 为真", driver.is_running())
	driver.kick()   # 重入：只能登记补跑
	var guard: int = 0
	while driver.is_running() and guard < 60:
		await process_frame
		guard += 1
	_check("重入 kick 只补跑一轮（实际 %d 步，期望 2）" % calls[0], calls[0] == 2)
	_check("重入后仍然是 idle", not driver.is_running())


func _test_force_busy() -> void:
	var driver: BattleDriver = BattleDriver.new()
	var calls: Array = [0]
	driver.setup(func() -> void: calls[0] += 1)
	driver.force_busy_for_test(true)
	_check("force_busy 时对外表现为「在跑」", driver.is_running())
	driver.kick()
	_check("force_busy 期间 kick 不会真的跑一轮（实际 %d）" % calls[0], calls[0] == 0)
	driver.force_busy_for_test(false)
	_check("解除 force_busy 后恢复 idle", not driver.is_running())


func _test_empty_step() -> void:
	var driver: BattleDriver = BattleDriver.new()
	driver.kick()
	_check("没有注入 step 时 kick 也不崩", not driver.is_running())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
