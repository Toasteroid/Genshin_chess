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
var ai: AiDriver = null
## 每个事件播放后停多久（秒），纯粹是观感
var step_delay: float = 0.05


func setup(
	p_session: BattleSession,
	p_scenario: BattleScenario,
	p_pathfinder: BattlePathfinder,
	p_ai: AiDriver
) -> void:
	session = p_session
	scenario = p_scenario
	pathfinder = p_pathfinder
	ai = p_ai


## 一路推到战斗结束（AI 对 AI）。玩家接管时，把 submit 换成等输入即可。
func run() -> void:
	if session == null or ai == null:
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

		var decision: AiDecision = ai.submit_one(session, scenario, pathfinder)
		if decision.kind == AiDecision.Kind.END_TURN or not ai.last_submitted:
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
