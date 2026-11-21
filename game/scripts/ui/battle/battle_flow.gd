class_name BattleFlow
extends Node
## 表现层：战斗推进循环（B 方案）。
##
## 逻辑层（BattleSession / AiDriver）完全同步、不含 await；
## **await 只出现在这一层**（A-05）。每次 advance() 之间都是天然存档点。
##
## 本类不画任何东西：它只把逻辑层产生的事件转成信号，让场景去播表现。

signal event_played(event: BattleEvent)
signal finished(result_text: String)
signal failed(reason: String)

const MAX_STEPS: int = 6000

var session: BattleSession = null
var scenario: BattleScenario = null
var pathfinder: BattlePathfinder = null
## 行动来源插口（UI-01）：AI 与玩家都是它的实现，循环本身不再认识 AiDriver。
var source: BattleActionSource = null
## 每个事件播放后停多久（秒），纯粹是观感
var step_delay: float = 0.05


func setup(
	p_session: BattleSession,
	p_scenario: BattleScenario,
	p_pathfinder: BattlePathfinder,
	p_source: BattleActionSource
) -> void:
	session = p_session
	scenario = p_scenario
	pathfinder = p_pathfinder
	source = p_source


## 一路推到战斗结束。驱动来源由 setup() 注入 —— 换 AI/玩家不改这里（UI-01）。
func run() -> void:
	if session == null or source == null:
		failed.emit("BattleFlow 未正确初始化")
		return

	var steps: int = 0
	while not session.is_over():
		steps += 1
		if steps > MAX_STEPS:
			failed.emit("推进步数超限（%d），疑似死循环" % MAX_STEPS)
			return

		var state: int = session.advance()
		for event: BattleEvent in session.drain_events():
			event_played.emit(event)
			await _wait()

		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			failed.emit("推进停在 IDLE（step %d）" % steps)
			return

		# 来源没提交行动（AI 决定结束回合 / 玩家还没下指令）→ 结束当前单位回合
		if not source.submit_next(session, scenario, pathfinder):
			session.end_turn()
		await get_tree().process_frame

	for event: BattleEvent in session.drain_events():
		event_played.emit(event)
	finished.emit(session.over_text())


func _wait() -> void:
	if step_delay <= 0.0:
		await get_tree().process_frame
		return
	await get_tree().create_timer(step_delay).timeout
