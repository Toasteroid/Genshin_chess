extends SceneTree
## P4.1 守卫：决策解释字段、中文动作与原因、评分项、环形日志（上限/确定性/非法拒绝）与真实决策元数据。
## 运行：godot --headless --path game -s res://tests/test_ai_readability.gd

const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const LogClass = preload("res://scripts/core/ai/ai_decision_log.gd")
const CoordClass = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const TrackerClass = preload("res://scripts/core/ai/ai_commitment_tracker.gd")
const EnemyIntentClass = preload("res://scripts/core/ai/enemy_intent.gd")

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
	print("=== P4.1 决策解释与日志守卫 ===")
	_test_explainer_names_and_texts()
	_test_score_items()
	_test_log_ring_and_determinism()
	_test_real_decision_metadata()
	_test_driver_log()
	_test_preview_roles_and_snapshot()
	_test_driver_preview_consistency()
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


func _test_explainer_names_and_texts() -> void:
	_check("角色中文名：artillery=炮兵", Explainer.role_display_name("artillery") == "炮兵")
	_check("角色中文名：protector=护卫", Explainer.role_display_name("protector") == "护卫")
	_check("角色中文名：fire_support=火力支援", Explainer.role_display_name("fire_support") == "火力支援")
	_check("指令中文名：HOLD=固守", Explainer.directive_display_name("HOLD") == "固守")
	_check("指令中文名：FOCUS=集火", Explainer.directive_display_name("FOCUS") == "集火")
	_check("空角色/指令返回空串", Explainer.role_display_name("") == "" and Explainer.directive_display_name("") == "")
	_check("未知角色回落 id 不崩溃", Explainer.role_display_name("unknown_role_xyz") == "unknown_role_xyz")
	var all_texts: Array[String] = []
	for kind: int in [AiDecision.Kind.END_TURN, AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO, AiDecision.Kind.MOVE, AiDecision.Kind.OVERWATCH, AiDecision.Kind.RELOAD, AiDecision.Kind.HEAL, AiDecision.Kind.OPEN_DOOR, AiDecision.Kind.CROUCH, AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE, AiDecision.Kind.SKILL_SUMMON]:
		var d: AiDecision = AiDecision.make(kind, "test_reason")
		d.dest_cell = Vector2i(4, 5)
		d.skill_label = "防御强化"
		all_texts.append(Explainer.action_text(d))
		all_texts.append(Explainer.reason_text(d))
	var attack: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	attack.reason_code = "tactical_fire"
	all_texts.append(Explainer.action_text(attack))
	all_texts.append(Explainer.reason_text(attack))
	all_texts.append(Explainer.action_text(null))
	all_texts.append(Explainer.reason_text(null))
	var clean: bool = true
	for txt: String in all_texts:
		if _has_forbidden(txt):
			clean = false
	_check("动作/原因文本非空且不含点号与竖线", clean and Explainer.action_text(attack) == "开火攻击" and Explainer.reason_text(attack).contains("开火"))
	var moved: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "tactical_move")
	moved.dest_cell = Vector2i(7, 8)
	_check("移动动作含落点 (%d,%d)" % [moved.dest_cell.x, moved.dest_cell.y], Explainer.action_text(moved).contains("(7,8)"))
	var skill: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_DEFENSE, "enemy_defense")
	skill.skill_label = "防御强化"
	_check("技能动作显示中文技能名", Explainer.action_text(skill) == "施放技能：防御强化")
	var unknown: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "weird_unknown_reason")
	_check("未知原因回落非空中文且不泄露原始码", not Explainer.reason_text(unknown).is_empty() and not Explainer.reason_text(unknown).contains("weird_unknown_reason"))


func _test_score_items() -> void:
	var d: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	d.breakdown = {
		"dpr": 11.003, "band": 2.8, "guard": -7.5, "fire": 25.0,
		"travel": 0.0, "role": "artillery", "directive": "HOLD",
		"candidate_provider": "attack", "candidate_score": 33.1, "hediff_id": "crouch_x",
		"unknown_numeric": 99.0, "target_focus": 6.0,
	}
	var items: Array[Dictionary] = Explainer.score_items(d, 6)
	_check("评分项只取已映射数值并过滤元数据/零值/未知键", items.size() == 5)
	var sorted_ok: bool = true
	for i: int in items.size():
		if i > 0 and absf(float(items[i].get("value", 0.0))) > absf(float(items[i - 1].get("value", 0.0))) + 0.0001:
			sorted_ok = false
	_check("评分项按绝对值降序", sorted_ok and str(items[0].get("label", "")) == "开火奖励")
	var labels: Array[String] = []
	for it: Dictionary in items:
		labels.append(str(it.get("label", "")))
	_check("评分项标签含中文：开火奖励/伤害期望/掩体与安全/集火目标/站位", labels.has("开火奖励") and labels.has("伤害期望") and labels.has("掩体与安全") and labels.has("集火目标") and labels.has("站位"))
	_check("带符号一位小数", Explainer.signed_text(25.0) == "+25.0" and Explainer.signed_text(-7.5) == "-7.5")
	var limited: Array[Dictionary] = Explainer.score_items(d, 2)
	_check("limit 生效且不超上限", limited.size() == 2)
	var empty_items: Array[Dictionary] = Explainer.score_items(null, 6)
	_check("空决策返回空评分项", empty_items.is_empty())


func _test_log_ring_and_determinism() -> void:
	var log: AiDecisionLog = LogClass.new(3)
	_check("容量 3 生效", log.capacity() == 3 and log.is_empty())
	var decisions: Array[AiDecision] = []
	for i: int in 5:
		var d: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "tactical_move")
		d.dest_cell = Vector2i(i, 2)
		d.score = float(i) + 1.0
		d.breakdown = {"dpr": 1.0 + float(i)}
		Explainer.enrich(d, "artillery", "HOLD")
		decisions.append(d)
		var e: Dictionary = log.append_decision(d, 1 + i / 3, 7 if i < 3 else 8, true)
		if i == 0:
			_check("append_decision 返回带 seq 条目", int(e.get("seq", 0)) == 1 and str(e.get("role_id", "")) == "artillery")
	_check("环形上限淘汰最旧（seq=3..5）", log.size() == 3 and int(log.latest().get("seq", 0)) == 5 and int(log.entries()[0].get("seq", 0)) == 3)
	_check("按单位查询", log.find_by_unit(8).size() == 2 and log.find_by_unit(7).size() == 1)
	_check("按回合查询", log.find_by_round(2).size() == 2)
	var copy: Array = log.entries()
	(copy[0] as Dictionary)["score"] = 999.0
	_check("entries 返回深拷贝", float(log.entries()[0].get("score", 0.0)) != 999.0)
	var before_size: int = log.size()
	var rejected: Dictionary = log.record({"round": 1, "unit_id": 1, "action": ""})
	var bad_dest: Dictionary = log.record({"round": 1, "unit_id": 1, "action": "MOVE", "dest_cell": "bad"})
	_check("非法条目被拒绝且缓冲不变", rejected.is_empty() and bad_dest.is_empty() and log.size() == before_size)
	# 确定性：同样的两轮序列产生完全相同的 to_dict
	var a: AiDecisionLog = LogClass.new(4)
	var b: AiDecisionLog = LogClass.new(4)
	for l: AiDecisionLog in [a, b]:
		for i: int in 3:
			var d2: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
			d2.target_unit_id = 10 + i
			d2.score = 20.0 + float(i)
			d2.breakdown = {"dpr": 5.0 + float(i), "fire": 25.0}
			Explainer.enrich(d2, "fire_support", "FOCUS")
			l.append_decision(d2, 2, 101, true)
	_check("同输入两次写入 to_dict 完全一致（确定性）", JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()))
	_check("日志条目 label 为 [AI] 结构化行且不含点号与竖线", str(a.latest().get("label", "")).begins_with("[AI] r2 u101 role=fire_support(火力支援) directive=FOCUS(集火)") and not _has_forbidden(str(a.latest().get("label", ""))))
	log.clear()
	_check("clear 重置条目与序号", log.is_empty() and log.next_seq() == 1)
	var bad_cap: AiDecisionLog = LogClass.new(0)
	_check("非法容量回落默认 64", bad_cap.capacity() == 64)


func _make_scenario() -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": "fatui_commissar", "side": "ENEMY", "cell": [5, 8]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [10, 8], "level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": "readability_case", "grid_size": [22, 16], "seed": 3, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return null
	s.make_session()
	return s


func _test_real_decision_metadata() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("真实场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var target: UnitState = s.unit_by_id(10)
	var plan: Dictionary = CoordClass.ensure_plan(s, s.grid, actor.side, 1, _balance)
	s.ai_state.round = 1
	var params: Dictionary = TrackerClass.params_from_weights(_weights)
	params["target_commit_bonus"] = 20.0
	TrackerClass.record_target(s.ai_state, actor.unit_id, target.unit_id, 1.0, 1, [target.unit_id], params)
	var w: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w.target_commit_bonus = 20.0
	actor.set_ap(2)
	var decision: AiDecision = TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		s.make_pathfinder(), [target], s.grid, Callable(s.grid, "cell_kind_at"), _balance, w,
		[], [], plan, null, CoordClass.multipliers_of_plan(plan), null, s)
	_check("真实决策带角色与指令（%s/%s）" % [decision.role_id, decision.directive_id], not decision.role_id.is_empty() and not decision.directive_id.is_empty())
	_check("真实决策中文角色名非空", not Explainer.role_display_name(decision.role_id).is_empty())
	_check("真实决策带 reason_code 与中文原因", not decision.reason_code.is_empty() and not Explainer.reason_text(decision).is_empty())
	_check("真实攻击决策带评分项与非空 breakdown（%d 项）" % decision.score_breakdown.size(), not decision.score_breakdown.is_empty() and decision.score_breakdown.size() <= 6)
	var items_clean: bool = true
	for it: Dictionary in decision.score_breakdown:
		if _has_forbidden(str(it.get("label", ""))) or _has_forbidden(str(it.get("value_text", ""))):
			items_clean = false
	_check("评分项文本不含点号与竖线", items_clean)
	_check("真实攻击决策保持目标承诺（commitment_kept.target=%s）" % str(decision.commitment_kept.get("target", false)), bool(decision.commitment_kept.get("target", false)))
	_check("场景默认持有 AiDecisionLog 实例", s.ai_decision_log != null and s.ai_decision_log.is_empty())


func _test_driver_log() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		return
	var session: BattleSession = s.make_session()
	var actor: UnitState = s.unit_by_id(1)
	var d: AiDecision = AiDecision.make(AiDecision.Kind.OVERWATCH, "hold_position")
	d.score = 8.0
	d.breakdown = {"overwatch_candidate_bonus": 8.0, "overwatch_covered": 1.2, "candidate_score": 8.0}
	Explainer.enrich(d, "artillery", "HOLD")
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	driver._log_ai_decision(session, s, actor, d)
	_check("AiDriver 写入场景决策日志（1 条）", s.ai_decision_log.size() == 1)
	var e: Dictionary = s.ai_decision_log.latest()
	_check("日志条目包含回合/单位/角色/指令/动作/评分", int(e.get("round", -1)) == session.round_number() and int(e.get("unit_id", -1)) == 1 and str(e.get("role_id", "")) == "artillery" and str(e.get("action", "")) == "OVERWATCH" and is_equal_approx(float(e.get("score", 0.0)), 8.0))
	_check("日志条目评分项含监视相关中文标签", (e.get("score_items", []) as Array).size() >= 1 and str(((e.get("score_items", []) as Array)[0] as Dictionary).get("label", "")) != "")
	_check("日志条目 label 为 [AI] 且不含点号与竖线", str(e.get("label", "")).begins_with("[AI]") and not _has_forbidden(str(e.get("label", ""))))


func _test_preview_roles_and_snapshot() -> void:
	var actor_a: UnitState = UnitState.new()
	actor_a.setup(3, UnitState.Side.ENEMY, {"level1": {"HP": 30, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.6, "STRIKE": 0.6, "SPEED": 4}, "level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0}})
	var d: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "tactical_fire")
	d.target_unit_id = 10
	d.score = 44.0
	d.breakdown = {"dpr": 12.0, "fire": 25.0, "target_focus": 6.0}
	Explainer.enrich(d, "artillery", "HOLD")
	var plan: Dictionary = {"roles": {3: "artillery", 4: "protector", 5: "anchor"}, "directive": "HOLD", "protect_target_ids": [3], "focus_target_id": 10}
	var snap: Dictionary = EnemyIntentClass.preview_of_decision(d, actor_a, plan, null)
	_check("炮兵被护卫短标签：炮兵 被护卫", str(snap.get("short_label", "")) == "炮兵 被护卫" and bool(snap.get("is_protected_hvt", false)))
	_check("快照角色/指令中文名与协同标记", str(snap.get("role_display", "")) == "炮兵" and str(snap.get("directive_display", "")) == "固守" and bool(snap.get("is_focus_target", false)) and int(snap.get("focus_target_id", -1)) == 10)
	_check("快照动作/原因/评分项/图标", str(snap.get("action_name", "")) == "ATTACK" and snap.get("icon", &"") == &"shoot" and str(snap.get("action_text", "")) == "开火攻击" and not str(snap.get("reason_text", "")).is_empty() and not (snap.get("score_items", []) as Array).is_empty())
	_check("快照不含点号与竖线", not _has_forbidden(JSON.stringify(snap)))
	var actor_p: UnitState = UnitState.new()
	actor_p.setup(4, UnitState.Side.ENEMY, {"level1": {"HP": 30, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.6, "STRIKE": 0.6, "SPEED": 4}, "level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0}})
	var d2: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "tactical_move")
	d2.dest_cell = Vector2i(4, 5)
	d2.path = [Vector2i(4, 4), Vector2i(4, 5)] as Array[Vector2i]
	Explainer.enrich(d2, "protector", "HOLD")
	var snap2: Dictionary = EnemyIntentClass.preview_of_decision(d2, actor_p, plan, null)
	_check("护卫短标签为 护卫 且 is_protector=true", str(snap2.get("short_label", "")) == "护卫" and bool(snap2.get("is_protector", false)) and not bool(snap2.get("is_protected_hvt", false)))
	_check("移动快照带落点与路径长度", snap2.get("dest_cell", Vector2i(-1, -1)) == Vector2i(4, 5) and (snap2.get("path", []) as Array).size() == 2)
	_check("空决策返回空快照不崩溃", EnemyIntentClass.preview_of_decision(null, actor_a, plan, null).is_empty())


func _test_driver_preview_consistency() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("预览一致性场景装配", false)
		return
	# 使用更远距离确保政委按 melee_bias 选近战副武器 longsword（主武器 heavysmg 不在射程内）
	var units: Array = [
		{"unit_id": 1, "config": "fatui_commissar", "side": "ENEMY", "cell": [3, 8]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [28, 8], "level1_override": {"HP": 999}},
	]
	var far: BattleScenario = BattleScenario.from_dict({"id": "preview_far", "grid_size": [32, 18], "seed": 7, "units": units}, _balance, _weapons)
	if far == null or far.has_errors():
		_check("预览远距离场景装配", false)
		return
	far.hediff_lookup = Callable(_hediffs, "get_definition")
	var session: BattleSession = far.make_session()
	var actor: UnitState = far.unit_by_id(1)
	actor.set_ap(2)
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	var pathfinder: BattlePathfinder = far.make_pathfinder()
	var commit_before: Dictionary = far.ai_state.commitment_of(actor.unit_id)
	var log_before: int = far.ai_decision_log.size()
	var target_cell_before: Vector2i = far.grid.get_cell_of(actor.unit_id)
	var built: Dictionary = driver.preview_decision(session, far, actor, pathfinder)
	_check("preview_decision 成功并选择数据化副武器 longsword（实际 %s）" % str((built.get("weapon", null) as WeaponState).definition.id if built.get("weapon", null) != null else "null"),
		bool(built.get("ok", false)) and built.get("weapon", null) is WeaponState and (built.get("weapon", null) as WeaponState).definition.id == &"longsword")
	var decision: AiDecision = built.get("decision", null) as AiDecision
	_check("预览决策带角色/指令/评分项", decision != null and not decision.role_id.is_empty() and not decision.directive_id.is_empty() and not decision.score_breakdown.is_empty())
	_check("预览不写日志、不写承诺、不改 AP 与位置", far.ai_decision_log.size() == log_before and far.ai_state.commitment_of(actor.unit_id) == commit_before and actor.get_ap() == 2 and far.grid.get_cell_of(actor.unit_id) == target_cell_before)
	var snap: Dictionary = EnemyIntentClass.preview_of_decision(decision, actor, built.get("plan", {}) as Dictionary, far)
	_check("预览快照与决策同源（icon=%s, action=%s）" % [str(snap.get("icon", "")), str(snap.get("action_name", ""))], not snap.is_empty() and str(snap.get("short_label", "")) != "" and str(snap.get("action_text", "")) == Explainer.action_text(decision))
	var built2: Dictionary = driver.preview_decision(session, far, actor, pathfinder)
	var d2: AiDecision = built2.get("decision", null) as AiDecision
	_check("同一状态两次预览决策一致（确定性）", decision != null and d2 != null and decision.kind == d2.kind and decision.target_unit_id == d2.target_unit_id and decision.dest_cell == d2.dest_cell and decision.role_id == d2.role_id and decision.directive_id == d2.directive_id and is_equal_approx(decision.score, d2.score))
	# 固定循环预览：走 action_cycle 的面积技能（支持 area_strike 的单位），不回落自由 AI
	var boss_units: Array = [
		{"unit_id": 1, "config": "fatui_meteorology", "side": "ENEMY", "cell": [3, 8]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [8, 8], "level1_override": {"HP": 999}},
	]
	var boss_scenario: BattleScenario = BattleScenario.from_dict({"id": "preview_boss_cycle", "grid_size": [16, 14], "seed": 5, "units": boss_units}, _balance, _weapons)
	var boss_dec: AiDecision = null
	var legacy_decision: AiDecision = null
	if boss_scenario != null and not boss_scenario.has_errors():
		boss_scenario.hediff_lookup = Callable(_hediffs, "get_definition")
		var boss_session: BattleSession = boss_scenario.make_session()
		var boss_actor: UnitState = boss_scenario.unit_by_id(1)
		boss_actor.action_cycle = ["fatui_meteorology_fire_support"]
		boss_actor.action_cycle_cursor = 0
		boss_actor.set_ap(_balance.ap_max)
		var boss_driver: AiDriver = AiDriver.new(_balance, _weights)
		var boss_pathfinder: BattlePathfinder = boss_scenario.make_pathfinder()
		var boss_built: Dictionary = boss_driver.preview_decision(boss_session, boss_scenario, boss_actor, boss_pathfinder)
		boss_dec = boss_built.get("decision", null) as AiDecision
		_check("固定循环预览命中 action_cycle 技能（实际 %s/%s）" % [AiDecision.kind_name(boss_dec.kind) if boss_dec != null else "null", str(boss_dec.skill_id) if boss_dec != null else ""],
			bool(boss_built.get("ok", false)) and boss_dec != null and boss_dec.kind == AiDecision.Kind.SKILL_AREA and boss_dec.skill_id == &"fatui_meteorology_fire_support")
		# 预览输入与执行输入同源：preview_inputs 提供 weapon 与 fixed_cycle_decision
		var boss_inputs: Dictionary = boss_driver.preview_inputs(boss_session, boss_scenario, boss_actor, boss_pathfinder)
		_check("preview_inputs 带武器选择与固定循环决策", boss_inputs.has("weapon") and boss_inputs.get("weapon", null) is WeaponState and boss_inputs.get("fixed_cycle_decision", null) is AiDecision)
		legacy_decision = EnemyIntentClass.decide_next(boss_actor, boss_scenario, boss_session, boss_pathfinder, _balance, boss_inputs)
		_check("EnemyIntent.decide_next 使用同一武器与固定循环决策", legacy_decision != null and boss_dec != null and legacy_decision.kind == boss_dec.kind and legacy_decision.skill_id == boss_dec.skill_id)
	else:
		_check("固定循环预览场景装配", false)
	# core 不反向依赖 ui
	var src_ok: bool = true
	for path: String in ["res://scripts/core/ai/enemy_intent.gd", "res://scripts/core/ai/ai_decision_explainer.gd", "res://scripts/core/ai/ai_decision_log.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		if src.contains("scripts/ui") or src.contains("battle_hud"):
			src_ok = false
	_check("core/ai 解释/日志/意图源码不引用 ui", src_ok)
