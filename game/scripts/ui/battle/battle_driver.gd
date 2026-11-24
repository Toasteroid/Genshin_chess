class_name BattleDriver
extends RefCounted
## 表现层：**唯一的推进者**（A-43）。
##
## 谁想推进（玩家点格子 / 点技能 / 结束回合 / 场景进场 / AI 行动）都只调用 `kick()`，
## 绝不自己 `await` 推进。于是「两个推进循环并行抢 session.advance()」这种状态**在结构上不可能出现**，
## 也不再需要在场景上挂一个手写 latch（那个 latch 一旦中途抛错就会永久卡死，是 2026-11-24 两次卡死的根源）。
##
## 语义：
##   · `kick()` 时如果已经在跑 -> 只登记 `_again`（本轮跑完后自动再跑一轮），立即返回；
##   · 跑的过程中意图已经写进状态（PlayerActionSource / AI），所以「再跑一轮」是安全的；
##   · `is_running()` 是对外只读的真值（场景把它镜像成 `advance_busy` 供 UI/测试读取）。

var _step: Callable = Callable()
## 等一帧（由场景注入：`func(): await get_tree().process_frame`）；kick_and_wait 需要它
var _wait_frame: Callable = Callable()
var _running: bool = false
var _again: bool = false
## 测试专用：模拟「正处在过渡中」（不真的跑循环）。禁止生产代码使用。
var _forced_busy: bool = false
## 统计跑了几轮（测试断言「没有并行/没有空转」用）
var steps_run: int = 0


## `step` 必须是「推进到等输入为止」的异步函数（BattlePresenter.advance_once）。
func setup(step: Callable, wait_frame: Callable = Callable()) -> void:
	_step = step
	_wait_frame = wait_frame


func is_running() -> bool:
	return _running or _forced_busy


## 请求推进。已在跑就只登记「再跑一轮」；调用方可以 await，也可以 fire-and-forget。
func kick() -> void:
	# `_forced_busy` 也算「正在跑」：测试用它模拟过渡中（此时不该真的跑一轮）
	if _running or _forced_busy:
		_again = true
		return
	await _run()


## 请求推进并**等它稳定**（测试/需要「跑完再断言」的调用方用）。
## 如果进来时已经在跑，就等那一轮（连同它的补跑）结束再返回。
func kick_and_wait() -> void:
	if _running or _forced_busy:
		kick()
		while is_running() and _wait_frame.is_valid():
			await _wait_frame.call()
		return
	await _run()


func _run() -> void:
	_running = true
	while true:
		_again = false
		steps_run += 1
		if _step.is_valid():
			await _step.call()
		if not _again:
			break
	_running = false


func force_busy_for_test(value: bool) -> void:
	_forced_busy = value
