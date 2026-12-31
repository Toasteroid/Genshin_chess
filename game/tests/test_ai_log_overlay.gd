extends SceneTree
## 2026-12-31：Vesna's Operation Room 日志数据契约守卫（真实规划候选 → 日志 → 全屏面板可读字段）。
## 覆盖：真实 TacticalAi 产出 explain_candidates 经 AiDriver 写入 AiDecisionLog 时保留候选/路径/行动前格；
## 旧写入方缺省字段兼容；不新增第二份日志状态。

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights
var _session: BattleSession = null


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeights.load_from()
	print("=== AI 日志全屏数据契约（真实候选落盘） ===")
	_test_real_planner_decision_log()
	_test_legacy_record_compat()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _make_scenario() -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 6]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [13, 6], "level1_override": {"HP": 999}},
		{"unit_id": 11, "config": "vodyanitsa", "side": "PLAYER", "cell": [13, 8], "level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": "ai_log_case", "grid_size": [20, 14], "seed": 4, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return null
	_session = s.make_session()
	return s


func _test_real_planner_decision_log() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("日志场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	s.unit_by_id(10).set_ap(0)
	s.unit_by_id(11).set_ap(0)
	actor.set_ap(2)
	var origin: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var targets: Array = [s.unit_by_id(10), s.unit_by_id(11)]
	var pf: BattlePathfinder = s.make_pathfinder()
	var plan: Dictionary = AiSquadCoordinator.ensure_plan(s, s.grid, actor.side, 1, _balance)
	var dec: AiDecision = TacticalAi.decide(actor, origin, s.main_weapon_of(actor.unit_id), pf, targets,
		s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights, [], [], plan, null,
		AiSquadCoordinator.multipliers_of_plan(plan), null, s)
	_check("真实规划器决策有候选（%d 个，kind=%s）" % [dec.explain_candidates.size(), AiDecision.kind_name(dec.kind)],
		dec != null and dec.explain_candidates.size() >= 1)
	_check("候选含 provider/score/action_text/score_items（首个=%s）" % str(dec.explain_candidates[0].get("provider", "")),
		not dec.explain_candidates.is_empty() and str((dec.explain_candidates[0] as Dictionary).get("provider", "")) != "" and bool((dec.explain_candidates[0] as Dictionary).get("selected", false)) and ((dec.explain_candidates[0] as Dictionary).get("score_items", []) as Array).size() >= 1)
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	driver._log_ai_decision(_session, s, actor, dec, 7, origin)
	var entries: Array = s.ai_decision_log.entries()
	_check("AiDriver 日志入口写入 1 条（seq=1）", entries.size() == 1 and int(entries[0].get("seq", 0)) == 1)
	if entries.is_empty():
		return
	var e: Dictionary = entries[0] as Dictionary
	_check("日志条目保留行动前格 actor_cell=%s（实际 %s）" % [str(origin), str(e.get("actor_cell", null))], e.get("actor_cell", null) == origin)
	_check("日志条目保留候选列表（%d 个）与路径" % (e.get("candidates", []) as Array).size(),
		(e.get("candidates", []) as Array).size() == dec.explain_candidates.size() and e.get("path", null) is Array)
	_check("日志候选包含多个选项时全屏面板可展示（面板候选数=%d）" % (e.get("candidates", []) as Array).size(), (e.get("candidates", []) as Array).size() >= 1)
	_check("日志条目仍保留旧字段（action/score/score_items/commitment_kept）",
		str(e.get("action", "")) == AiDecision.kind_name(dec.kind) and absf(float(e.get("score", -1.0)) - dec.score) < 0.0001 and e.has("score_items") and e.has("commitment_kept"))
	# 深拷贝隔离
	var cands: Array = e.get("candidates", []) as Array
	if not cands.is_empty():
		(cands[0] as Dictionary)["score"] = 9999.0
		_check("entries 返回深拷贝（修改返回值不影响日志内部）", absf(float((s.ai_decision_log.entries()[0].get("candidates", []) as Array)[0].get("score", 0.0)) - 9999.0) > 0.001)


func _test_legacy_record_compat() -> void:
	var log: AiDecisionLog = AiDecisionLog.new(4)
	var e: Dictionary = log.record({"round": 1, "unit_id": 2, "action": "MOVE", "dest_cell": Vector2i(3, 4), "score": 5.0})
	_check("旧写入方（无 actor_cell/path/candidates）仍可记录", not e.is_empty() and log.size() == 1)
	_check("旧条目缺省新字段为空值（actor_cell=-1 / path=[] / candidates=[]）",
		e.get("actor_cell", Vector2i(0, 0)) == Vector2i(-1, -1) and (e.get("path", [null]) as Array).is_empty() and (e.get("candidates", [null]) as Array).is_empty())
	var bad: Dictionary = log.record({"round": 1, "unit_id": 2, "action": "MOVE", "dest_cell": Vector2i(3, 4), "score": 5.0, "candidates": "bad"})
	_check("candidates 非数组显式拒绝且不写入", bad.is_empty() and log.size() == 1)
	# 同输入确定性
	var a: AiDecisionLog = AiDecisionLog.new(4)
	var b: AiDecisionLog = AiDecisionLog.new(4)
	for l: AiDecisionLog in [a, b]:
		l.record({"round": 1, "unit_id": 2, "action": "MOVE", "dest_cell": Vector2i(3, 4), "score": 5.0, "actor_cell": Vector2i(1, 1), "path": [Vector2i(2, 2)], "candidates": [{"provider": "move", "score": 5.0}]})
	_check("扩展字段同输入两次序列化一致", JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()))
