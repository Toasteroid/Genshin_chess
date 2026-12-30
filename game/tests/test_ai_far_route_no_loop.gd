extends SceneTree
## 用户 2026-12-28 报障：愚人众线列军 / 第七近卫军队长离我方角色很远时原地折返打转。
## 根因：AiPathField 生产截断 80 步（真实地图 far 目标 >80 步）→ route_distance 丢失后退回直线距离；
##       且距离场把单位占位当障碍（施法者自己脚下 UNREACHABLE），评分出现两套相反梯度；
## 修复：生产构建不设步数上限；距离场只看地形/门（占位交给 gather/pathfinder）；盲区有场时不再退回直线。

const LEVEL: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 远处 AI 不折返（真实妖精村地图 115×90，路径 >80 步） ===")
	await _test_far_route()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _test_far_route() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var map_data: MapData = ContentRegistry.load_map_data(LEVEL)
	var grid: GridState = MapLoader.load_grid(map_data)
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "far_ai_route_test", "grid_size": [115, 90], "seed": 20261228,
		"units": [
			{"unit_id": 1, "side": "PLAYER", "config": "vodyanitsa", "cell": [110, 85], "main_weapon": "burst_rifle", "level1_override": {"MOTIVE": 200}},
			{"unit_id": 11, "side": "ENEMY", "config": "fatui_line_infantry", "cell": [6, 5], "main_weapon": "fatui_rifle", "level1_override": {"MOTIVE": 80}},
			{"unit_id": 12, "side": "ENEMY", "config": "fatui_7thguard_captain", "cell": [12, 8], "main_weapon": "fatui_rifle", "level1_override": {"MOTIVE": 85}},
		],
	}, balance, registry)
	scenario.hediff_lookup = Callable(hediffs, "get_definition")
	_check("真实地图 + 场景装配无错（%s）" % str(scenario.errors),
		scenario.adopt_grid(grid) and scenario.errors.is_empty())
	var player: UnitState = scenario.unit_by_id(1)
	player.set_scripted_idle(true)
	var finder: BattlePathfinder = scenario.make_pathfinder()

	# ① 字段语义：显式 80 步会截断掉远处敌人起点（旧 bug 前提）；0 = 全图，起点必须可达且距离 >80
	var field_80: AiPathField = AiPathField.build(grid, finder, [player], 80, false)
	var field_full: AiPathField = AiPathField.build(grid, finder, [player], 0, false)
	var far_start: int = field_full.value_at(Vector2i(6, 5))
	_check("远目标前提：80 步场里 (6,5) 不可达（%d），全图场里可达且路线 %d > 80" % [
		field_80.value_at(Vector2i(6, 5)), far_start],
		field_80.value_at(Vector2i(6, 5)) >= AiPathField.UNREACHABLE
		and far_start < AiPathField.UNREACHABLE and far_start > 80)
	_check("距离场不把单位占位当障碍：敌人自己脚下格 (6,5)/(12,8) 都有路线值（%d / %d）" % [
		field_full.value_at(Vector2i(6, 5)), field_full.value_at(Vector2i(12, 8))],
		field_full.value_at(Vector2i(6, 5)) < AiPathField.UNREACHABLE
		and field_full.value_at(Vector2i(12, 8)) < AiPathField.UNREACHABLE)

	# ② 真 AI 回合模拟：12 个大回合内位置不回到旧格（旧代码 R6 起在同一两格间折返）
	var session: BattleSession = scenario.make_session()
	var driver: AiDriver = AiDriver.new(balance, AiWeights.load_from())
	session.set_victory_enabled(false)
	var line_history: Array[Vector2i] = []
	var cap_history: Array[Vector2i] = []
	var steps: int = 0
	var last_round: int = -1
	while steps < 160 and session.round_number() <= 12:
		steps += 1
		var st: int = session.advance()
		session.drain_events()
		if st != BattleSession.State.WAITING_INPUT:
			break
		var cur: UnitState = session.current_unit()
		if cur == null:
			break
		if session.round_number() != last_round:
			last_round = session.round_number()
			if last_round >= 1:
				line_history.append(scenario.grid.get_cell_of(11))
				cap_history.append(scenario.grid.get_cell_of(12))
				if last_round >= 12:
					break
		if cur.side == UnitState.Side.ENEMY:
			var dec: AiDecision = driver.submit_one(session, scenario, finder)
			if dec.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
				session.end_turn()
		else:
			session.end_turn()
	var line_revisit: int = _first_revisit(line_history)
	var cap_revisit: int = _first_revisit(cap_history)
	var line_ok: bool = line_history.size() >= 8 and line_revisit < 0
	var cap_ok: bool = cap_history.size() >= 8 and cap_revisit < 0
	_check("线列军 8+ 回合持续接近、不折返（首步 %s → 末步 %s，历史 %d 回合，首次回访=%d）" % [
		str(line_history[0]) if line_history.size() > 0 else "?",
		str(line_history[line_history.size() - 1]) if line_history.size() > 0 else "?",
		line_history.size(), line_revisit], line_ok)
	_check("队长 8+ 回合持续接近、不折返（首步 %s → 末步 %s，历史 %d 回合，首次回访=%d）" % [
		str(cap_history[0]) if cap_history.size() > 0 else "?",
		str(cap_history[cap_history.size() - 1]) if cap_history.size() > 0 else "?",
		cap_history.size(), cap_revisit], cap_ok)
	var line_start: int = field_full.value_at(line_history[0]) if line_history.size() > 0 else -1
	var line_end: int = field_full.value_at(line_history[line_history.size() - 1]) if line_history.size() > 0 else -1
	var cap_start: int = field_full.value_at(cap_history[0]) if cap_history.size() > 0 else -1
	var cap_end: int = field_full.value_at(cap_history[cap_history.size() - 1]) if cap_history.size() > 0 else -1
	_check("12 回合内两者距玩家路线明显缩短（线列军 %d→%d，队长 %d→%d）" % [line_start, line_end, cap_start, cap_end],
		line_start < AiPathField.UNREACHABLE and line_end < line_start - 20
		and cap_start < AiPathField.UNREACHABLE and cap_end < cap_start - 20)


## 返回首次「回到非连续旧格」的索引（-1 = 没有折返/回环；原地不动不算折返）。
func _first_revisit(history: Array[Vector2i]) -> int:
	for i: int in range(2, history.size()):
		if history[i] == history[i - 1]:
			continue
		for j: int in range(0, i - 1):
			if history[i] == history[j]:
				return i
	return -1
