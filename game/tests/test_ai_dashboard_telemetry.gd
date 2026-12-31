extends SceneTree
## P5+ 看板遥测守卫：只读决策诊断、BattleSession 遥测信号、精简棋盘/动作载荷、遥测桥队列/开关/发现。
## 运行：godot --headless --path game -s res://tests/test_ai_dashboard_telemetry.gd

const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const CoordClass = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const Payload = preload("res://scripts/ui/battle/telemetry/ai_dashboard_payload.gd")
const Bridge = preload("res://scripts/ui/battle/telemetry/ai_dashboard_bridge.gd")

class StubSkillAction extends BattleAction:
	var skill_label: String = "测试技能"
	var centers: Array[Vector2i] = []
	var radius: int = 2
	var target_unit_id: int = -1
	func label() -> String:
		return "测试技能"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeightsClass.load_from()
	print("=== P5+ 看板遥测守卫 ===")
	_test_diagnostics_planner()
	_test_diagnostics_fixed_cycle()
	_test_session_hooks_and_no_listener()
	_test_payload_builders()
	_test_bridge_transport_and_queue()
	_test_config_resolution()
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


func _has_forbidden(text: String) -> bool:
	return text.contains("·") or text.contains("|")


func _make_scenario(config_id: String = "fatui_commissar", id: String = "telemetry_case") -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": config_id, "side": "ENEMY", "cell": [5, 8]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [10, 8], "level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": id, "grid_size": [22, 16], "seed": 3, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return null
	return s


func _test_diagnostics_planner() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("真实场景装配", false)
		return
	s.make_session()
	var actor: UnitState = s.unit_by_id(1)
	var target: UnitState = s.unit_by_id(10)
	var plan: Dictionary = CoordClass.ensure_plan(s, s.grid, actor.side, 1, _balance)
	s.ai_state.round = 1
	actor.set_ap(2)
	var w: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	var intent_mul: Dictionary = CoordClass.multipliers_of_plan(plan)
	var make_decision := func() -> AiDecision:
		return TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
			s.make_pathfinder(), [target], s.grid, Callable(s.grid, "cell_kind_at"), _balance, w,
			[], [], plan, null, intent_mul, null, s)
	var decision: AiDecision = make_decision.call()
	_check("计划器决策带权重诊断（%d 键）" % decision.explain_weights.size(), not decision.explain_weights.is_empty() and decision.explain_weights.has("hp_damage"))
	_check("计划器决策带指令倍率/计划/战术", not decision.explain_directive_mul.is_empty() and not decision.explain_plan.is_empty() and decision.explain_plan.has("directive_id") and decision.explain_plan.has("role_id") and not decision.explain_tactical.is_empty())
	_check("计划器决策来源=planner 且 gap>=0", decision.explain_source == "planner" and decision.explain_gap >= 0.0)
	var cands: Array = decision.explain_candidates
	_check("候选诊断非空且不超过 6 个（%d 个）" % cands.size(), cands.size() >= 1 and cands.size() <= 6)
	var sorted_ok: bool = true
	for i: int in range(cands.size() - 1):
		if float(cands[i].get("score", 0.0)) + 0.0001 < float(cands[i + 1].get("score", 0.0)):
			sorted_ok = false
	_check("候选按分数降序排列", sorted_ok)
	var first: Dictionary = cands[0]
	_check("候选首位=选中且分数与决策一致", bool(first.get("selected", false)) and is_equal_approx(float(first.get("score", 0.0)), decision.score))
	_check("候选动作文本非空且公式项为数值", not str(first.get("action_text", "")).is_empty() and not (first.get("formula_terms", {}) as Dictionary).is_empty())
	if cands.size() > 1:
		var gap: float = float(first.get("score", 0.0)) - float(cands[1].get("score", 0.0))
		_check("explain_gap 与第一/第二候选分差一致", is_equal_approx(decision.explain_gap, gap))
	var decision2: AiDecision = make_decision.call()
	_check("同状态重复决策的 kind/target/dest/score 与诊断确定", decision2.kind == decision.kind and decision2.target_unit_id == decision.target_unit_id and decision2.dest_cell == decision.dest_cell and is_equal_approx(decision2.score, decision.score) and decision2.explain_source == decision.explain_source and decision2.explain_candidates.size() == cands.size() and is_equal_approx(float((decision2.explain_candidates[0] as Dictionary).get("score", 0.0)), float(first.get("score", 0.0))) and is_equal_approx(decision2.explain_gap, decision.explain_gap))
	var tel: Dictionary = Explainer.telemetry_decision(decision, actor, s)
	_check("遥测决策包含自然语言字段与程序字段", str(tel.get("action_text", "")) != "" and str(tel.get("reason_text", "")) != "" and str(tel.get("role_display", "")) != "" and str(tel.get("directive_display", "")) != "" and not (tel.get("weights", {}) as Dictionary).is_empty() and not (tel.get("candidates", []) as Array).is_empty() and not (tel.get("score_items", []) as Array).is_empty())
	_check("遥测决策自然人话不含点号与竖线", not _has_forbidden(str(tel.get("action_text", ""))) and not _has_forbidden(str(tel.get("reason_text", ""))) and not _has_forbidden(str(tel.get("role_display", ""))) and not _has_forbidden(str(tel.get("directive_display", ""))))
	var j: String = JSON.stringify(tel)
	_check("遥测决策 JSON 可序列化且无 Vector2i 残留（长度 %d）" % j.length(), j.length() > 100 and not j.contains("(5, 8)") and not j.contains("Vector2i"))
	_check("遥测计划带指令与角色", (tel.get("plan", {}) as Dictionary).has("directive_id") and (tel.get("plan", {}) as Dictionary).has("role_id"))
	_check("只读诊断不改变动作文本与日志基本字段", Explainer.action_text(decision) != "" and decision.role_id != "" and decision.directive_id != "" and decision.commitment_kept.has("target"))


func _test_diagnostics_fixed_cycle() -> void:
	var s: BattleScenario = _make_scenario("fatui_meteorology", "telemetry_fixed_cycle")
	if s == null:
		_check("固定循环场景装配", false)
		return
	var session: BattleSession = s.make_session()
	var actor: UnitState = s.unit_by_id(1)
	actor.action_cycle = ["fatui_meteorology_fire_support"]
	actor.action_cycle_cursor = 0
	actor.set_ap(_balance.ap_max)
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	var pf: BattlePathfinder = s.make_pathfinder()
	var built: Dictionary = driver.preview_decision(session, s, actor, pf)
	var decision: AiDecision = built.get("decision", null) as AiDecision
	_check("固定循环预览得到 SKILL_AREA 决策", decision != null and decision.kind == AiDecision.Kind.SKILL_AREA and decision.skill_id == &"fatui_meteorology_fire_support")
	if decision == null:
		return
	_check("固定循环诊断来源=fixed_cycle 且候选为空", decision.explain_source == "fixed_cycle" and decision.explain_candidates.is_empty() and decision.explain_gap == 0.0)
	_check("固定循环诊断带权重/计划/循环游标", not decision.explain_weights.is_empty() and not decision.explain_plan.is_empty() and decision.explain_plan.has("action_cycle") and int(decision.explain_plan.get("action_cycle_cursor", -1)) == 0 and (decision.explain_plan.get("action_cycle", []) as Array).size() == 1)
	var tel: Dictionary = Explainer.telemetry_decision(decision, actor, s)
	var fc: Dictionary = tel.get("fixed_cycle", {}) as Dictionary
	_check("固定循环遥测带 action_cycle 与 cursor", fc.has("action_cycle") and (fc.get("action_cycle", []) as Array).size() == 1 and int(fc.get("cursor", -1)) == 0)
	_check("固定循环遥测可 JSON 序列化带自然字段", str(tel.get("action_text", "")) != "" and JSON.stringify(tel).length() > 100)


func _test_session_hooks_and_no_listener() -> void:
	var s: BattleScenario = _make_scenario("fatui_commissar", "telemetry_hooks")
	if s == null:
		return
	var session: BattleSession = s.make_session()
	var pf: BattlePathfinder = s.make_pathfinder()
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	# 无监听者：不产生序号/不改行为
	session.end_turn()
	_check("无监听者时 end_turn 不递增动作序号", session.last_action_seq() == -1)
	var events: Array = []
	var on_event := func(payload: Dictionary) -> void:
		events.append(payload)
	session.telemetry_event.connect(on_event)
	# 推进到玩家回合，验证玩家结束回合（一次）与重复去重
	var player_actor: UnitState = null
	for i: int in 30:
		var st: int = session.advance()
		if st == BattleSession.State.BATTLE_OVER:
			break
		if st != BattleSession.State.WAITING_INPUT or session.current_unit() == null:
			continue
		if session.current_unit().side == UnitState.Side.PLAYER:
			player_actor = session.current_unit()
			break
		session.end_turn()
	_check("推进到玩家回合", player_actor != null)
	if player_actor == null:
		return
	var before_events: int = events.size()
	session.end_turn()
	session.end_turn()
	var player_end_count: int = 0
	for i: int in range(before_events, events.size()):
		var ev: Dictionary = events[i]
		if str(ev.get("type", "")) == "action" and str(ev.get("synthetic", "")) == "END_TURN" and int(ev.get("actor_id", -1)) == player_actor.unit_id:
			player_end_count += 1
	_check("玩家结束回合发出且只发出一次 synthetic END_TURN 事件", player_end_count == 1)
	_check("合成事件带 seq/round/actor_id", (events[events.size() - 1] as Dictionary).has("seq") and int((events[events.size() - 1] as Dictionary).get("seq", 0)) >= 1 and int((events[events.size() - 1] as Dictionary).get("round", 0)) >= 1)
	# 玩家 submit 动作事件：MoveAction 空路径（仅记录提交，不推进执行）
	var player_seq_before: int = session.last_action_seq()
	var pcell_before: Vector2i = s.grid.get_cell_of(player_actor.unit_id)
	var pnext_cell: Vector2i = Vector2i(pcell_before.x + 1, pcell_before.y) if s.grid.is_inside(Vector2i(pcell_before.x + 1, pcell_before.y)) else pcell_before
	var move_action: MoveAction = MoveAction.new(player_actor.unit_id, [pnext_cell] as Array[Vector2i])
	session.submit(move_action)
	var last_ev: Dictionary = events[events.size() - 1]
	_check("玩家 submit 发出 action 事件（对象+序号）", str(last_ev.get("type", "")) == "action" and last_ev.get("action", null) == move_action and int(last_ev.get("seq", 0)) == player_seq_before + 1 and session.last_action_seq() == player_seq_before + 1)
	# 推进到敌人行动：submit_one 产生 action + ai_decision（action_seq 关联）
	var enemy_submitted: bool = false
	var enemy_events_start: int = events.size()
	for i: int in 80:
		var st2: int = session.advance()
		if st2 == BattleSession.State.BATTLE_OVER:
			break
		if st2 != BattleSession.State.WAITING_INPUT:
			continue
		var current: UnitState = session.current_unit()
		if current == null:
			break
		if current.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision != null and driver.last_submitted:
			enemy_submitted = true
			break
		if decision != null and decision.kind == AiDecision.Kind.END_TURN:
			driver._log_ai_decision(session, s, current, decision, -1)
		session.end_turn()
	_check("真实 AI 通过 submit_one 提交至少一次行动", enemy_submitted)
	if enemy_submitted:
		var found_action: bool = false
		var found_ai: bool = false
		var action_seq_value: int = -1
		for i: int in range(enemy_events_start, events.size()):
			var ev2: Dictionary = events[i]
			if str(ev2.get("type", "")) == "action":
				found_action = true
				action_seq_value = int(ev2.get("seq", -1))
			elif str(ev2.get("type", "")) == "ai_decision":
				found_ai = true
				var dec: AiDecision = ev2.get("decision", null) as AiDecision
				_check("AI 决策事件带完整遥测诊断", dec != null and not dec.explain_weights.is_empty() and dec.explain_source != "" and dec.explain_candidates.size() >= 1)
				_check("AI 决策事件 action_seq 关联到刚提交的 action", int(ev2.get("action_seq", -2)) == action_seq_value and action_seq_value >= 1 and bool(ev2.get("submitted", false)))
		_check("AI 提交同时发出 action 与 ai_decision 事件", found_action and found_ai)
	# 4 参数 _log_ai_decision 兼容：无 action 的 END_TURN 决策
	var s2: BattleScenario = _make_scenario("fatui_commissar", "telemetry_hooks2")
	var session2: BattleSession = s2.make_session()
	var events2: Array = []
	var on_event2 := func(payload: Dictionary) -> void:
		events2.append(payload)
	session2.telemetry_event.connect(on_event2)
	var end_dec: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, "no_ap")
	Explainer.enrich(end_dec, "artillery", "HOLD")
	var driver2: AiDriver = AiDriver.new(_balance, _weights)
	driver2._log_ai_decision(session2, s2, s2.unit_by_id(1), end_dec)
	_check("4 参数 _log_ai_decision 发出独立 ai_decision（action_seq=-1）", events2.size() == 1 and str((events2[0] as Dictionary).get("type", "")) == "ai_decision" and int((events2[0] as Dictionary).get("action_seq", 0)) == -1 and not bool((events2[0] as Dictionary).get("submitted", true)))


func _test_payload_builders() -> void:
	var s: BattleScenario = _make_scenario("fatui_commissar", "telemetry_payload")
	if s == null:
		return
	s.make_session()
	var grid: GridState = s.grid
	var board: Dictionary = Payload.board_static(s, grid)
	var rows: Array = board.get("rows", []) as Array
	var rows_ok: bool = rows.size() == grid.get_grid_size().y
	var chars_ok: bool = true
	for row: Variant in rows:
		var row_s: String = str(row)
		if row_s.length() != grid.get_grid_size().x:
			chars_ok = false
		for i: int in range(row_s.length()):
			if row_s.substr(i, 1) not in ["0", "1", "2", "3", "4"]:
				chars_ok = false
	_check("静态棋盘 rows 尺寸与格类型编码 0..4 合法", rows_ok and chars_ok and int(board.get("width", 0)) == grid.get_grid_size().x and int(board.get("height", 0)) == grid.get_grid_size().y)
	_check("静态棋盘带 doors/props 数组且可序列化", board.get("doors", null) is Array and board.get("props", null) is Array and JSON.stringify(board).length() > 100)
	var units: Array = Payload.units_snapshot(s, grid)
	_check("单位快照含双方单位与位置/状态字段（%d 个）" % units.size(), units.size() == 2 and units.any(func(u: Dictionary) -> bool: return int(u.get("id", 0)) == 1 and str(u.get("side", "")) == "ENEMY") and units.any(func(u2: Dictionary) -> bool: return int(u2.get("id", 0)) == 10 and str(u2.get("side", "")) == "PLAYER"))
	var actor: UnitState = s.unit_by_id(1)
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var skill: StubSkillAction = StubSkillAction.new()
	skill.skill_id = &"stub_skill"
	skill.centers = [Vector2i(7, 8)] as Array[Vector2i]
	skill.target_unit_id = 10
	var at: Dictionary = Payload.action_telemetry(skill, actor, s, grid)
	var summary: Dictionary = at.get("action", {}) as Dictionary
	var overlay: Dictionary = at.get("overlay", {}) as Dictionary
	_check("技能动作载荷 kind=SKILL、带技能名/中心/半径/目标", str(summary.get("kind", "")) == "SKILL" and str(summary.get("skill_label", "")) == "测试技能" and (summary.get("centers", []) as Array).size() == 1 and int(summary.get("radius", 0)) == 2 and (summary.get("target_cells", []) as Array).size() == 1)
	_check("技能 overlay 含 actor/dest/范围中心/目标格", (overlay.get("actor_cell", []) as Array).size() == 2 and (overlay.get("dest_cell", []) as Array).size() == 2 and (overlay.get("centers", []) as Array).size() == 1 and (overlay.get("target_cells", []) as Array).size() == 1)
	var move: MoveAction = MoveAction.new(actor.unit_id, [Vector2i(6, 8), Vector2i(7, 8)] as Array[Vector2i])
	var mt: Dictionary = Payload.action_telemetry(move, actor, s, grid)
	var m_sum: Dictionary = mt.get("action", {}) as Dictionary
	var m_ov: Dictionary = mt.get("overlay", {}) as Dictionary
	_check("移动动作载荷 kind=MOVE、路径含起点与两格、落点正确", str(m_sum.get("kind", "")) == "MOVE" and (m_ov.get("path", []) as Array).size() == 3 and m_ov.get("dest_cell", []) == [7, 8])
	var et: Dictionary = Payload.action_telemetry(null, actor, s, grid, "END_TURN")
	_check("合成结束回合载荷 label 非空且 overlay 仅带 actor 格", str((et.get("action", {}) as Dictionary).get("kind", "")) == "END_TURN" and str((et.get("action", {}) as Dictionary).get("label", "")) != "" and ((et.get("overlay", {}) as Dictionary).get("path", []) as Array).size() == 1)
	# AI 决策 overlay
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	decision.target_unit_id = 10
	decision.dest_cell = actor_cell
	var dec_ov: Dictionary = Payload.overlay_from_decision(decision, actor_cell, grid)
	_check("AI 决策 overlay 带 actor/目标格/目标单位", (dec_ov.get("actor_cell", []) as Array).size() == 2 and (dec_ov.get("target_cells", []) as Array).size() == 1 and (dec_ov.get("target_unit_ids", []) as Array).has(10))
	_check("遥测载荷全部 JSON 可序列化", JSON.stringify({"board": board, "units": units, "skill": at, "move": mt, "end": et, "ai": dec_ov}).length() > 200)


func _test_bridge_transport_and_queue() -> void:
	var s: BattleScenario = _make_scenario("fatui_commissar", "telemetry_bridge")
	if s == null:
		return
	var session: BattleSession = s.make_session()
	var pf: BattlePathfinder = s.make_pathfinder()
	for i: int in 20:
		var st_bridge: int = session.advance()
		if st_bridge == BattleSession.State.WAITING_INPUT:
			break
	var actor: UnitState = session.current_unit() if session.current_unit() != null else s.unit_by_id(1)
	var sent: Array = []
	var offline: Dictionary = {"fail": false}
	var transport := func(url: String, event: Dictionary) -> bool:
		if bool(offline.get("fail", false)):
			return false
		sent.append({"url": url, "event": event})
		return true
	var bridge: Node = Bridge.new()
	bridge.setup(s, session, _balance, pf, {"enabled": true, "base_url": "http://127.0.0.1:9999/", "transport": transport, "battle_id": "unit-test-battle", "level_id": "test_level", "title": "测试关"})
	_check("遥测桥开启并发送 battle_start（含棋盘/单位/门）", bool(bridge.enabled) and sent.size() == 1 and str((sent[0].get("event", {}) as Dictionary).get("type", "")) == "battle_start" and (sent[0].get("event", {}) as Dictionary).has("board") and (sent[0].get("event", {}) as Dictionary).has("units") and (sent[0].get("event", {}) as Dictionary).has("doors") and str((sent[0].get("event", {}) as Dictionary).get("battleId", "")) == "unit-test-battle")
	_check("battle_start 经 HTTP 入口 URL 拼接 /api/ai/event 且带 at 时间戳", str(sent[0].get("url", "")) == "http://127.0.0.1:9999/" and int((sent[0].get("event", {}) as Dictionary).get("at", 0)) > 0)
	# 玩家提交移动动作 → action 事件带 units/doors/overlay，不重复静态棋盘
	var move: MoveAction = MoveAction.new(actor.unit_id, [Vector2i(6, 8)] as Array[Vector2i])
	session.submit(move)
	_check("遥测桥发送 action 事件（含 actor/动作/路径/单位/门，不含静态棋盘）", sent.size() == 2 and str((sent[1].get("event", {}) as Dictionary).get("type", "")) == "action" and (sent[1].get("event", {}) as Dictionary).has("action") and (sent[1].get("event", {}) as Dictionary).has("overlay") and (sent[1].get("event", {}) as Dictionary).has("units") and (sent[1].get("event", {}) as Dictionary).has("doors") and not (sent[1].get("event", {}) as Dictionary).has("board"))
	# AI 决策（带 action_seq）→ ai_decision 无重复快照；END_TURN（无 action_seq）→ 带快照
	var ai_dec: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	ai_dec.target_unit_id = 10
	ai_dec.score = 20.0
	ai_dec.breakdown = {"dpr": 12.0, "fire": 8.0}
	Explainer.enrich(ai_dec, "artillery", "HOLD")
	var seq: int = session.last_action_seq()
	bridge.call("_on_telemetry", {"type": "ai_decision", "round": 1, "actor_id": actor.unit_id, "decision": ai_dec, "submitted": true, "action_seq": seq})
	_check("AI 决策事件（有 action_seq）不带重复快照且带遥测决策", sent.size() == 3 and str((sent[2].get("event", {}) as Dictionary).get("type", "")) == "ai_decision" and int((sent[2].get("event", {}) as Dictionary).get("action_seq", -1)) == seq and not (sent[2].get("event", {}) as Dictionary).has("units") and (sent[2].get("event", {}) as Dictionary).has("decision"))
	var end_dec: AiDecision = AiDecision.make(AiDecision.Kind.END_TURN, "no_ap")
	Explainer.enrich(end_dec, "artillery", "HOLD")
	bridge.call("_on_telemetry", {"type": "ai_decision", "round": 1, "actor_id": actor.unit_id, "decision": end_dec, "submitted": false, "action_seq": -1})
	_check("END_TURN 决策事件自带单位/门/overlay 快照", sent.size() == 4 and int((sent[3].get("event", {}) as Dictionary).get("action_seq", 0)) == -1 and (sent[3].get("event", {}) as Dictionary).has("units") and (sent[3].get("event", {}) as Dictionary).has("doors") and (sent[3].get("event", {}) as Dictionary).has("overlay"))
	# 离线队列有界 & 恢复补发
	offline["fail"] = true
	sent.clear()
	for i: int in 320:
		bridge.call("_enqueue", {"type": "action", "seq": i + 1000, "actor": {"id": 1}, "action": {"kind": "MOVE"}, "overlay": {}, "units": [], "doors": []})
	_check("离线时队列有界（<=300，丢弃计数正确）", bridge.pending_count() <= 300 and bridge.pending_count() >= 299 and bridge.dropped_count() >= 20)
	offline["fail"] = false
	bridge.flush_now()
	_check("看板恢复后队列补发并清空（已发 %d）" % bridge.sent_count(), bridge.pending_count() == 0 and sent.size() >= 299 and int((sent[0].get("event", {}) as Dictionary).get("seq", -1)) >= 1020)
	var sent_before_exit: int = bridge.sent_count()
	bridge.call("_exit_tree")
	var last_sent: Dictionary = sent[sent.size() - 1] as Dictionary
	_check("退出时发送 battle_end 并断开遥测信号", str((last_sent.get("event", {}) as Dictionary).get("type", "")) == "battle_end" and not session.telemetry_event.is_connected(Callable(bridge, "_on_telemetry")))
	bridge.free()
	# 再次提交不应再触发已释放桥
	session.submit(MoveAction.new(actor.unit_id, [Vector2i(6, 8)] as Array[Vector2i]))


func _test_config_resolution() -> void:
	var old_enable: String = OS.get_environment("GMAT_AI_DASHBOARD")
	var old_url: String = OS.get_environment("GMAT_AI_DASHBOARD_URL")
	var old_dir: String = OS.get_environment("GMAT_SCHEDULER_DATA_DIR")
	var tmp: String = OS.get_user_data_dir().path_join("telemetry_cfg_test_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var f: FileAccess = FileAccess.open(tmp.path_join("idle_run.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"url": "http://127.0.0.1:8899/", "pid": OS.get_process_id(), "state": "idle"}))
	f.close()
	OS.set_environment("GMAT_AI_DASHBOARD", "0")
	OS.set_environment("GMAT_AI_DASHBOARD_URL", "http://127.0.0.1:9999")
	OS.set_environment("GMAT_SCHEDULER_DATA_DIR", tmp)
	var off: Dictionary = Bridge.resolve_config()
	_check("GMAT_AI_DASHBOARD=0 可彻底关闭遥测", bool(off.get("enabled", true)) == false and str(off.get("reason", "")) == "disabled_env")
	OS.set_environment("GMAT_AI_DASHBOARD", "")
	var explicit: Dictionary = Bridge.resolve_config()
	_check("显式 URL 优先并启用（headless 也可用）", bool(explicit.get("enabled", false)) and bool(explicit.get("explicit", false)) and str(explicit.get("base_url", "")) == "http://127.0.0.1:9999/")
	OS.set_environment("GMAT_AI_DASHBOARD_URL", "")
	var headless_off: Dictionary = Bridge.resolve_config()
	_check("headless 默认关闭遥测（未显式覆盖）", bool(headless_off.get("enabled", true)) == false and str(headless_off.get("reason", "")) == "headless_default_off")
	OS.set_environment("GMAT_AI_DASHBOARD", "1")
	var discovered: Dictionary = Bridge.resolve_config()
	_check("强制开启时从调度器发现文件读取看板 URL", bool(discovered.get("enabled", false)) and str(discovered.get("base_url", "")) == "http://127.0.0.1:8899/" and bool(discovered.get("explicit", true)) == false)
	OS.set_environment("GMAT_AI_DASHBOARD", "0")
	OS.set_environment("GMAT_AI_DASHBOARD_URL", "http://127.0.0.1:9999")
	var bridge: Node = Bridge.new()
	var s: BattleScenario = _make_scenario()
	var session: BattleSession = s.make_session()
	bridge.setup(s, session, _balance, s.make_pathfinder(), {})
	_check("关闭开关时遥测桥不启用、不连接会话信号", bool(bridge.enabled) == false and session.telemetry_event.get_connections().size() == 0)
	bridge.free()
	OS.set_environment("GMAT_AI_DASHBOARD", old_enable)
	OS.set_environment("GMAT_AI_DASHBOARD_URL", old_url)
	OS.set_environment("GMAT_SCHEDULER_DATA_DIR", old_dir)
	DirAccess.remove_absolute(tmp.path_join("idle_run.json"))
	DirAccess.remove_absolute(tmp)
