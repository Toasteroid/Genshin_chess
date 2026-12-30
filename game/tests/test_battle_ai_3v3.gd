extends SceneTree
## AI 端到端验收：headless 3v3，**双方全部由 AI 驱动**，打完并输出战报。
## 运行：godot --headless --path game -s res://tests/test_battle_ai_3v3.gd
##
## 这是 PROJECT_STATE.md 里 T-001 的验收方式：
##   「headless 跑一场 3v3，双方都由 AI 驱动，输出战报（回合、行动、伤害、事件）」
##
## 覆盖：
##   1. 场景装配 -> 会话 -> 寻路 -> AI 驱动器，端到端不崩
##   2. 战斗在有界步数内结束（不是死循环）
##   3. 双方都真的开过火（不是一边站桩）
##   4. 战斗结果与单位终态自洽（HP 不为负、AP 不越界、位置合法）
##
## 注意：本文件里的 while 循环是**表现层的位置**（B 方案，A-05）。
## 逻辑层（BattleSession / AiDriver）自身不含这个循环。

const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3.json"
const LevelClearRuleClass = preload("res://scripts/shared/level_clear_rule.gd")
const MAX_STEPS: int = 4000
const MAX_ROUNDS: int = 40

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess AI 3v3 端到端战报 ===")

	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())

	var scenario: BattleScenario = BattleScenario.from_json(SCENARIO_PATH, balance, registry)
	_check("场景装配无错：%s" % str(scenario.errors), not scenario.has_errors())
	var session: BattleSession = scenario.make_session()
	var level_json: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCENARIO_PATH))
	session.set_clear(LevelClearRuleClass.from_level(level_json as Dictionary))
	var finder: BattlePathfinder = scenario.make_pathfinder()
	var driver: AiDriver = AiDriver.new(balance, AiWeights.load_from())
	_check("会话 / 寻路 / AI 都已就绪", session != null and finder.is_ready() and driver != null)

	var log_lines: Array[String] = []
	var decisions: Dictionary = {
		AiDecision.Kind.ATTACK: 0,
		AiDecision.Kind.COMBO: 0,
		AiDecision.Kind.HEAL: 0,
		AiDecision.Kind.MOVE: 0,
		AiDecision.Kind.RELOAD: 0,
		AiDecision.Kind.OVERWATCH: 0,
		AiDecision.Kind.END_TURN: 0,
	}
	var attacks_by_side: Dictionary = {UnitState.Side.PLAYER: 0, UnitState.Side.ENEMY: 0}
	var damage_events: int = 0
	var total_hp_damage: float = 0.0
	var died: int = 0
	var downed: int = 0
	var evaded: int = 0
	var current_round: int = 0
	var steps: int = 0
	var stuck: bool = false

	while not session.is_over() and steps < MAX_STEPS:
		steps += 1
		var state: int = session.advance()
		for event: BattleEvent in session.drain_events():
			match event.kind:
				BattleEvent.Kind.ROUND_START:
					var round_now: int = int(event.amount)
					if round_now != current_round:
						current_round = round_now
						log_lines.append("—— 第 %d 大回合 ——" % round_now)
				BattleEvent.Kind.DAMAGE_DEALT:
					damage_events += 1
					total_hp_damage += event.amount
				BattleEvent.Kind.UNIT_DIED:
					died += 1
					log_lines.append("  u%d 阵亡" % event.unit_id)
				BattleEvent.Kind.UNIT_DOWNED:
					downed += 1
					log_lines.append("  u%d 倒地" % event.unit_id)
				BattleEvent.Kind.UNIT_EVACUATED:
					evaded += 1

		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			stuck = true
			log_lines.append("!! 推进停在 IDLE（step %d）" % steps)
			break

		var actor: UnitState = session.current_unit()
		var decision: AiDecision = driver.submit_one(session, scenario, finder)
		decisions[decision.kind] = int(decisions[decision.kind]) + 1
		if decision.kind == AiDecision.Kind.ATTACK and actor != null:
			attacks_by_side[actor.side] = int(attacks_by_side[actor.side]) + 1
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()

	for event: BattleEvent in session.drain_events():
		if event.kind == BattleEvent.Kind.DAMAGE_DEALT:
			damage_events += 1
			total_hp_damage += event.amount

	# ---------------------------------------------------------------- 战报
	print("")
	print("---- 战斗报告 ----")
	print("结果        : %s" % (session.over_text() if session.is_over() else "未结束"))
	print("大回合数    : %d" % session.round_number())
	print("推进步数    : %d" % steps)
	print("决策统计    : 攻击 %d / 连击 %d / 治疗 %d / 移动 %d / 换弹 %d / 监视 %d / 结束回合 %d" % [
		decisions[AiDecision.Kind.ATTACK], decisions[AiDecision.Kind.COMBO],
		decisions[AiDecision.Kind.HEAL],
		decisions[AiDecision.Kind.MOVE],
		decisions[AiDecision.Kind.RELOAD], decisions[AiDecision.Kind.OVERWATCH],
		decisions[AiDecision.Kind.END_TURN],
	])
	print("开火次数    : 我方 %d / 敌方 %d" % [
		attacks_by_side[UnitState.Side.PLAYER], attacks_by_side[UnitState.Side.ENEMY],
	])
	print("伤害事件    : %d 次，累计 HP 伤害 %.0f" % [damage_events, total_hp_damage])
	print("阵亡/倒地   : %d / %d（撤离 %d）" % [died, downed, evaded])
	print("---- 单位终态 ----")
	for unit: UnitState in scenario.units:
		var cell: Vector2i = scenario.grid.get_cell_of(unit.unit_id)
		print("  u%-2d %-6s HP %3d/%-3d AP %d WILL %3.0f @%s %s" % [
			unit.unit_id,
			("我方" if unit.side == UnitState.Side.PLAYER else "敌方"),
			unit.get_hp(), unit.get_max_hp(), unit.get_ap(), unit.get_will(),
			str(cell), _state_tag(unit),
		])
	print("---- 战斗日志（节选） ----")
	var shown: int = mini(log_lines.size(), 40)
	for index: int in shown:
		print(log_lines[index])
	if log_lines.size() > shown:
		print("  ...（另有 %d 行）" % (log_lines.size() - shown))
	print("")

	# ---------------------------------------------------------------- 断言
	_check("战斗在 %d 步内结束（未死循环）" % MAX_STEPS, session.is_over() and not stuck)
	_check("结果是我方胜或败之一：%s" % session.over_text(),
		session.over_text() == "victory" or session.over_text() == "defeat")
	_check("大回合数合理（2~%d）：%d" % [MAX_ROUNDS, session.round_number()],
		session.round_number() >= 2 and session.round_number() <= MAX_ROUNDS)
	_check("确实发生了伤害（%d 次事件）" % damage_events, damage_events > 0)
	_check("有人阵亡或倒地（%d / %d）" % [died, downed], died + downed > 0)
	_check("双方都开过火（我方 %d / 敌方 %d）" % [
			attacks_by_side[UnitState.Side.PLAYER], attacks_by_side[UnitState.Side.ENEMY]],
		int(attacks_by_side[UnitState.Side.PLAYER]) > 0 and int(attacks_by_side[UnitState.Side.ENEMY]) > 0)
	_check("AI 至少移动过一次", int(decisions[AiDecision.Kind.MOVE]) > 0)

	var ap_ok: bool = true
	var cell_ok: bool = true
	var hp_ok: bool = true
	for unit: UnitState in scenario.units:
		if unit.get_ap() < 0 or unit.get_ap() > balance.ap_max:
			ap_ok = false
		if unit.get_hp() < 0:
			hp_ok = false
		if unit.get_hp() > 0:
			var cell: Vector2i = scenario.grid.get_cell_of(unit.unit_id)
			if not scenario.grid.is_inside(cell):
				cell_ok = false
			if scenario.grid.get_occupant(cell) != unit.unit_id:
				cell_ok = false
	_check("所有单位 AP 都在 [0, %d]" % balance.ap_max, ap_ok)
	_check("所有单位 HP 不为负", hp_ok)
	_check("所有活着/倒地的单位位置与棋盘占用一致", cell_ok)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	OS.delay_msec(80)
	quit(1 if _failures > 0 else 0)


func _state_tag(unit: UnitState) -> String:
	if unit.is_dead():
		return "[阵亡]"
	if unit.is_downed():
		return "[倒地 %d]" % unit.get_downed_turns_left()
	if unit.is_retreating():
		return "[已撤离]"
	if unit.is_on_overwatch():
		return "[监视中]"
	return ""


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
