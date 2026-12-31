extends SceneTree
## 看板敌人AI分页端到端验收驱动：真实 BattleScene（多编队可读性场景）走真实玩家结束回合 + AI 回合，
## 由 BattleScene 装配的 AiDashboardBridge 把行动/AI 决策/棋盘快照推给看板（GMAT_AI_DASHBOARD_URL）。
## 运行：GMAT_AI_DASHBOARD_URL=http://127.0.0.1:PORT/ godot --headless --path game -s res://tools/showcase/ai_dashboard_e2e_driver.gd

const SCENE_PATH: String = "res://scenes/tests/battle_p4_readability_ui.tscn"

var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	root.add_child(_scene)
	await _frames(10)
	if _scene.session == null or _scene.ai_dashboard_bridge == null:
		print("E2E_FAIL scene_not_ready session=", _scene.session != null, " bridge=", _scene.ai_dashboard_bridge != null)
		quit(1)
		return
	var bridge = _scene.ai_dashboard_bridge
	print("E2E_BRIDGE enabled=", bridge.enabled, " battle=", bridge.battle_id, " url=", bridge.base_url)
	if not bridge.enabled:
		print("E2E_FAIL bridge_disabled")
		quit(1)
		return
	_scene.session.set_victory_enabled(false)
	if not _scene.session.is_over():
		await _scene._advance_until_player_turn()
	await _frames(6)
	var first_unit: UnitState = _scene.session.current_unit()
	print("E2E_STAGE player_turn unit=", first_unit.unit_id if first_unit != null else -1, " side=", first_unit.side if first_unit != null else -1)
	if first_unit != null and first_unit.side == UnitState.Side.PLAYER and not _scene.session.is_over():
		_scene.session.end_turn()
		await _frames(2)
		if not _scene.session.is_over():
			await _scene._advance_until_player_turn()
	await _frames(12)
	print("E2E_QUEUE sent=", bridge.sent_count(), " pending=", bridge.pending_count(), " round=", _scene.session.round_number())
	var waited: int = 0
	while waited < 240 and (bridge.sent_count() == 0 or bridge.pending_count() > 0):
		await create_timer(0.05).timeout
		waited += 1
	print("E2E_DONE sent=", bridge.sent_count(), " pending=", bridge.pending_count(), " round=", _scene.session.round_number(), " waited_ms=", waited * 50)
	await _frames(3)
	_scene.queue_free()
	await _frames(3)
	quit(0)
