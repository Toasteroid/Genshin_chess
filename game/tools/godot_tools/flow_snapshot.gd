extends SceneTree
## 10 局 3v3 战斗流程对拍工具（重构/搬迁前后的行为等价性）。
## 用法：
##   godot --headless --path game -s res://tools/flow_snapshot.gd -- save   res://tests/fixtures/battle_flow_10.json
##   godot --headless --path game -s res://tools/flow_snapshot.gd -- compare res://tests/fixtures/battle_flow_10.json
## 每次 run 记录：每步事件序列 + AI 决策序列 + 终态 + SHA256 流程摘要。
const LevelClearRuleClass = preload("res://scripts/shared/level_clear_rule.gd")
const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3.json"
const BASE_SEED: int = 20261126
const GAMES: int = 10
const MAX_STEPS: int = 4000

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "compare"
	var path: String = args[1] if args.size() > 1 else "res://tests/fixtures/battle_flow_10.json"
	var current: Dictionary = _record_all()
	if mode == "save":
		var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
		file.store_string(JSON.stringify(current))
		file.close()
		print("基线已保存：%s（%d 局）" % [path, GAMES])
	elif mode == "compare":
		_compare(current, path)
	else:
		_fail("未知模式：" + mode)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _record_all() -> Dictionary:
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENARIO_PATH))
	var games: Array = []
	for index: int in GAMES:
		var data: Dictionary = base.duplicate(true)
		var seed_value: int = BASE_SEED + index * 97
		data["seed"] = seed_value
		games.append(_record_one(data, seed_value))
	return {"scenario": SCENARIO_PATH, "games": games}


func _record_one(data: Dictionary, seed_value: int) -> Dictionary:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict(data, balance, registry)
	_check("seed %d 装配无错" % seed_value, not scenario.has_errors())
	var session: BattleSession = scenario.make_session()
	# 结束条件与游戏同源：关卡 JSON 的 clear 段 → LevelClearRule（2026-12-13 收进 shared 后本工具漏接线，
	# 导致胜利局被当成 stalemate，对拍基线与真实规则脱节）。gate=story_start 的无剧本关 = 一开始就判。
	var clear_rule = LevelClearRuleClass.from_level(data)
	_check("seed %d clear 段有效" % seed_value, clear_rule.is_valid())
	if session != null and clear_rule.is_valid():
		session.set_clear(clear_rule)
		session.set_victory_enabled(clear_rule.opens_at_story_start())
	var finder: BattlePathfinder = scenario.make_pathfinder()
	var driver: AiDriver = AiDriver.new(balance, AiWeights.load_from())
	var flow: Array[String] = []
	var decisions: Array[String] = []
	var steps: int = 0
	var attacks: Dictionary = {0: 0, 1: 0}
	while not session.is_over() and steps < MAX_STEPS:
		steps += 1
		var state: int = session.advance()
		_drain(session, flow)
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			_check("seed %d 推进未卡死（step %d）" % [seed_value, steps], false)
			break
		var actor: UnitState = session.current_unit()
		var decision: AiDecision = driver.submit_one(session, scenario, finder)
		decisions.append("%d:%s" % [actor.unit_id if actor != null else -1, AiDecision.kind_name(decision.kind)])
		if decision.kind == AiDecision.Kind.ATTACK and actor != null:
			attacks[actor.side] = int(attacks[actor.side]) + 1
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_drain(session, flow)
	_check("seed %d 战斗结束（%d 步）" % [seed_value, steps], session.is_over() and steps < MAX_STEPS)
	_check("seed %d 双方都开过火" % seed_value, int(attacks[0]) > 0 and int(attacks[1]) > 0)
	var final: Array[String] = []
	for unit: UnitState in scenario.units:
		final.append("%d:%d:%d:%d:%d:%s" % [unit.unit_id, unit.side, unit.get_hp(), unit.get_ap(),
			unit.get_max_hp(), str(scenario.grid.get_cell_of(unit.unit_id))])
	var payload: String = "\n".join(flow)
	return {
		"seed": seed_value,
		"steps": steps,
		"rounds": session.round_number(),
		"result": session.over_text() if session.is_over() else "未结束",
		"events": flow,
		"decisions": decisions,
		"final": final,
		"sha256": _sha256(payload),
	}


func _drain(session: BattleSession, flow: Array[String]) -> void:
	for event: BattleEvent in session.drain_events():
		flow.append("%d:%s:%d:%d:%.4f:%s" % [event.kind, BattleEvent.kind_name(event.kind),
			event.unit_id, event.other_id, event.amount, event.text])


func _sha256(text: String) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(text.to_utf8_buffer())
	return context.finish().hex_encode()


func _compare(current: Dictionary, path: String) -> void:
	if not FileAccess.file_exists(path):
		_fail("基线不存在：%s（先跑 save）" % path)
		return
	var baseline: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (baseline is Dictionary):
		_fail("基线不是 JSON 对象")
		return
	var old_games: Array = baseline.get("games", [])
	var new_games: Array = current.get("games", [])
	_check("局数一致（%d / %d）" % [old_games.size(), new_games.size()], old_games.size() == new_games.size())
	for index: int in mini(old_games.size(), new_games.size()):
		var old_game: Dictionary = old_games[index]
		var new_game: Dictionary = new_games[index]
		var seed_value: int = int(new_game.get("seed", -1))
		_check("seed %d 流程摘要一致" % seed_value, str(old_game.get("sha256")) == str(new_game.get("sha256")))
		_check("seed %d 终态一致" % seed_value, JSON.stringify(old_game.get("final")) == JSON.stringify(new_game.get("final")))
		_check("seed %d 决策序列一致" % seed_value, JSON.stringify(old_game.get("decisions")) == JSON.stringify(new_game.get("decisions")))
		if str(old_game.get("sha256")) != str(new_game.get("sha256")):
			_report_diff(old_game, new_game)


func _report_diff(old_game: Dictionary, new_game: Dictionary) -> void:
	var old_events: Array = old_game.get("events", [])
	var new_events: Array = new_game.get("events", [])
	for index: int in mini(old_events.size(), new_events.size()):
		if str(old_events[index]) != str(new_events[index]):
			print("  首个差异 #%d：\n    旧 %s\n    新 %s" % [index, str(old_events[index]), str(new_events[index])])
			return
	print("  事件数不同：旧 %d / 新 %d" % [old_events.size(), new_events.size()])


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _fail(message: String) -> void:
	_failures += 1
	print("  FAIL " + message)

