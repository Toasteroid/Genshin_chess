extends SceneTree
## UI-01 验收：BattleFlow 的行动来源插口（BattleActionSource）。
##
## 覆盖：
##   1. 三个实现互不相同，Ai/Player 都继承 BattleActionSource
##   2. PlayerActionSource：没有意图时不推进（返回 false，让 BattleFlow 结束回合）
##   3. PlayerActionSource：push_action 之后只消费一次
##   4. PlayerActionSource：request_end_turn 返回 false 并清标志
##   5. AiActionSource：END_TURN 映射成 false；否则返回 driver.last_submitted
##   6. AiActionSource：没有 driver 时不炸、返回 false
##   7. BattleFlow.setup 接受插口（不再有 ai 字段）
##
## 本套件**不调用** flow.run()（那是表现层循环，需要节点树与帧），
## 端到端回归由唯一的战斗场景（battle_scene_innertest.tscn）+ AI 3v3 套件覆盖。

const SCENARIO_PATH: String = "res://data/battles/skirmish_3v3.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== BattleFlow 行动来源插口（UI-01）===")
	_test_source_types()
	# 每个用例用**独立**的场景/会话：前一个用例提交的行动不会影响后一个（各自独立的 UnitState）
	var ai_scenario: BattleScenario = _make_scenario()
	if _require_scenario(ai_scenario):
		_test_ai_source(ai_scenario, ai_scenario.make_session(), ai_scenario.make_pathfinder())
	var player_scenario: BattleScenario = _make_scenario()
	if _require_scenario(player_scenario):
		_test_player_source(player_scenario, player_scenario.make_session(), player_scenario.make_pathfinder())
		_test_flow_wiring(player_scenario, player_scenario.make_session(), player_scenario.make_pathfinder())
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 用例

func _test_source_types() -> void:
	var player: PlayerActionSource = PlayerActionSource.new()
	var ai: AiActionSource = AiActionSource.new()
	_check("PlayerActionSource 继承 BattleActionSource", player is BattleActionSource)
	_check("AiActionSource 继承 BattleActionSource", ai is BattleActionSource)
	_check("player label", player.label() == "player")
	_check("ai label", ai.label() == "ai")


func _test_player_source(scenario: BattleScenario, session: BattleSession, pathfinder: BattlePathfinder) -> void:
	_advance_to_input(session)
	var src: PlayerActionSource = PlayerActionSource.new()

	_check("没有意图时 has_pending_action 为 false", not src.has_pending_action())
	_check("没有意图时 submit_next 返回 false（让出回合，不会卡死）",
		src.submit_next(session, scenario, pathfinder) == false)

	var actor: UnitState = session.current_unit()
	_check("当前有可操作单位", actor != null)
	if actor == null:
		return
	# 只是验证「排队 → 消费一次」，不关心 session 是否接受；
	# 这个会话在本用例结束后即丢弃，**不再推进**（避免把无效行动交给导演器）。
	var empty_path: Array[Vector2i] = []
	var action: BattleAction = MoveAction.new(actor.unit_id, empty_path, Callable(), Callable(), 0.0, null, Callable())
	src.push_action(action)
	_check("push_action 后可观察到待提交", src.has_pending_action())
	src.submit_next(session, scenario, pathfinder)
	_check("submit_next 一次只消费一个意图", not src.has_pending_action())

	src.request_end_turn()
	_check("request_end_turn 后标志为真", src.is_end_requested())
	_check("结束回合请求映射成 false", src.submit_next(session, scenario, pathfinder) == false)
	_check("结束回合标志被清掉（不影响下一回合）", not src.is_end_requested())


func _test_ai_source(scenario: BattleScenario, session: BattleSession, pathfinder: BattlePathfinder) -> void:
	_advance_to_input(session)
	var driver: AiDriver = AiDriver.new(CombatBalance.load_from())
	var src: AiActionSource = AiActionSource.new(driver)
	var submitted: bool = src.submit_next(session, scenario, pathfinder)
	_check("AiActionSource 记录了决策", src.last_decision != null)
	if src.last_decision != null:
		var ended: bool = src.last_decision.kind == AiDecision.Kind.END_TURN
		if ended:
			_check("END_TURN 映射为 false", submitted == false)
		else:
			_check("非 END_TURN 时返回 driver.last_submitted", submitted == driver.last_submitted)
	else:
		_check("AiActionSource 记录了决策", false)

	var empty: AiActionSource = AiActionSource.new(null)
	_check("没有 driver 时返回 false 且不崩", empty.submit_next(session, scenario, pathfinder) == false)


func _test_flow_wiring(scenario: BattleScenario, session: BattleSession, pathfinder: BattlePathfinder) -> void:
	var src: PlayerActionSource = PlayerActionSource.new()
	var flow: BattleFlow = BattleFlow.new()
	flow.setup(session, scenario, pathfinder, src)
	_check("BattleFlow 收到插口", flow.source == src)
	_check("BattleFlow 收到 session", flow.session == session)
	flow.free()


# ---------------------------------------------------------------- 工具

func _require_scenario(scenario: BattleScenario) -> bool:
	if scenario == null or scenario.has_errors():
		_check("场景装配成功（%s）" % str(scenario.errors if scenario != null else "null"), false)
		return false
	return true


func _make_scenario() -> BattleScenario:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return BattleScenario.from_json(SCENARIO_PATH, balance, registry)


## 推进到「等外部输入」，过程中丢弃事件（本任务不验证事件流）。
func _advance_to_input(session: BattleSession) -> bool:
	for _i: int in 400:
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.WAITING_INPUT:
			return true
		if state == BattleSession.State.BATTLE_OVER:
			return false
	return false


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
