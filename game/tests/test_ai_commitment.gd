extends SceneTree
## P2.3 守卫：承诺状态持久化、目标/站位/计划承诺滞后、释放/TTL/剪枝、确定性，以及承诺对真实 AI 决策的影响。
## 运行：godot --headless --path game -s res://tests/test_ai_commitment.gd

const StateClass = preload("res://scripts/core/ai/ai_tactical_state.gd")
const TrackerClass = preload("res://scripts/core/ai/ai_commitment_tracker.gd")
const CoordClass = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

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
	print("=== P2.3 承诺状态、滞后与读档/剪枝守卫 ===")
	_test_state_roundtrip_and_compat()
	_test_target_commitment()
	_test_position_commitment()
	_test_plan_commitment()
	_test_prune_and_determinism()
	_test_decision_uses_target_commitment()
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


func _params() -> Dictionary:
	return {"target_commit_bonus": 4.0, "target_switch_threshold": 4.0,
		"position_commit_bonus": 3.0, "position_switch_threshold": 2.0,
		"plan_commit_bonus": 3.0, "commitment_ttl_rounds": 3}


func _test_state_roundtrip_and_compat() -> void:
	var state: AiTacticalState = StateClass.new()
	var p: Dictionary = _params()
	_check("记录目标承诺", TrackerClass.record_target(state, 1, 11, 12.5, 2, [11, 12], p))
	_check("记录站位承诺", TrackerClass.record_position(state, 1, Vector2i(4, 5), 9.0, 2, p))
	_check("记录计划承诺", TrackerClass.set_plan(state, 1, {"kind": AiDecision.Kind.ATTACK, "provider": "attack", "target_unit_id": 11, "dest_cell": Vector2i(4, 5), "skill_id": "", "skill_target_ids": [], "direction": Vector2i.ZERO, "score": 9.0}, 2, p))
	var d: Dictionary = state.to_dict()
	_check("to_dict 包含 commitments", d.has("commitments") and str(d["commitments"].get("1", {})).length() > 0)
	var loaded: AiTacticalState = StateClass.new()
	_check("带承诺状态往返 load_from_dict 成功", loaded.load_from_dict(d) and loaded.commitment_of(1) == state.commitment_of(1))
	_check("承诺往返后 get_plan 一致", TrackerClass.get_plan(loaded, 1, 3) == TrackerClass.get_plan(state, 1, 3))
	# 旧格式兼容：缺 commitments 字段
	var old: Dictionary = d.duplicate(true)
	old.erase("commitments")
	var old_state: AiTacticalState = StateClass.new()
	old_state.set_commitment(2, {"target": {"target_id": 5, "score": 1.0, "round": 1, "expires_round": 2}})
	_check("旧快照缺 commitments 字段按空承诺加载（原状态被替换清空）", old_state.load_from_dict(old) and old_state.commitment_of(2).is_empty())
	# 非法承诺拒绝且不破坏原状态
	var bad: Dictionary = d.duplicate(true)
	bad["commitments"]["1"]["target"] = {"target_id": "bad"}
	var before: Dictionary = state.to_dict()
	var ok_bad: bool = state.load_from_dict(bad)
	_check("非法承诺结构被拒绝且原状态保持不变", not ok_bad and state.to_dict() == before)


func _test_target_commitment() -> void:
	var state: AiTacticalState = StateClass.new()
	var p: Dictionary = _params()
	TrackerClass.record_target(state, 1, 11, 10.0, 1, [11, 12], p)
	_check("目标承诺加分：同目标且有效 +4.0", is_equal_approx(TrackerClass.target_bonus(state, 1, 11, 2, [11, 12], p), 4.0))
	_check("目标承诺不加给不同目标", is_equal_approx(TrackerClass.target_bonus(state, 1, 12, 2, [11, 12], p), 0.0))
	_check("目标不在有效列表（死亡/不可选中）不加分", is_equal_approx(TrackerClass.target_bonus(state, 1, 11, 2, [12], p), 0.0))
	_check("TTL 过期后不加分（round 5 > expires 4）", is_equal_approx(TrackerClass.target_bonus(state, 1, 11, 5, [11, 12], p), 0.0))
	_check("阈值边界：未超过阈值不切换", not TrackerClass.should_switch_target(10.0, 13.9, p))
	_check("阈值边界：超过阈值才切换", TrackerClass.should_switch_target(10.0, 14.1, p))
	_check("同目标刷新 TTL（round 3 记录后有效到 6）", TrackerClass.record_target(state, 1, 11, 11.0, 3, [11, 12], p) and is_equal_approx(TrackerClass.target_bonus(state, 1, 11, 6, [11, 12], p), 4.0))
	_check("无效目标释放旧承诺", TrackerClass.release_invalid_target(state, 1, 4, [12]) and TrackerClass.target_bonus(state, 1, 11, 4, [11, 12], p) == 0.0)
	# 近等分：有承诺时保持旧目标；明显更好（>阈值+加分）才切换
	var state2: AiTacticalState = StateClass.new()
	TrackerClass.record_target(state2, 1, 11, 10.0, 1, [11, 12], p)
	var score_11: float = 10.0 + TrackerClass.target_bonus(state2, 1, 11, 2, [11, 12], p)
	var alt_near: float = 13.0
	_check("近似等分目标：承诺目标仍更高（%.1f vs %.1f）" % [score_11, alt_near], score_11 > alt_near and not TrackerClass.should_switch_target(10.0, alt_near, p))
	var alt_better: float = 15.0
	_check("明显更好的新目标（原始分 15 > 10+4）允许切换且超过承诺总分", alt_better > 10.0 + float(p["target_switch_threshold"]) and alt_better > score_11)


func _test_position_commitment() -> void:
	var state: AiTacticalState = StateClass.new()
	var p: Dictionary = _params()
	_check("记录站位 (4,5)", TrackerClass.record_position(state, 1, Vector2i(4, 5), 8.0, 1, p))
	_check("站位承诺加分：同格 +3.0", is_equal_approx(TrackerClass.position_bonus(state, 1, Vector2i(4, 5), 2, p), 3.0))
	_check("站位承诺不加给其它格", is_equal_approx(TrackerClass.position_bonus(state, 1, Vector2i(5, 5), 2, p), 0.0))
	_check("站位承诺 TTL 过期（round 5）", is_equal_approx(TrackerClass.position_bonus(state, 1, Vector2i(4, 5), 5, p), 0.0))
	_check("站位阈值边界", not TrackerClass.should_switch_position(8.0, 9.9, p) and TrackerClass.should_switch_position(8.0, 10.1, p))
	_check("站位刷新/换点（同格保持）", TrackerClass.record_position(state, 1, Vector2i(4, 5), 9.0, 3, p) and is_equal_approx(TrackerClass.position_bonus(state, 1, Vector2i(4, 5), 3, p), 3.0))


func _test_plan_commitment() -> void:
	var state: AiTacticalState = StateClass.new()
	var p: Dictionary = _params()
	var plan: Dictionary = {"kind": AiDecision.Kind.ATTACK, "provider": "attack", "target_unit_id": 11, "dest_cell": Vector2i(4, 5), "skill_id": "", "skill_target_ids": [], "direction": Vector2i.ZERO, "score": 12.0}
	_check("写入计划承诺", TrackerClass.set_plan(state, 1, plan, 1, p))
	var got: Dictionary = TrackerClass.get_plan(state, 1, 2)
	_check("计划承诺在 TTL 内可读且字段保留", not got.is_empty() and int(got.get("kind", -1)) == AiDecision.Kind.ATTACK and int(got.get("target_unit_id", -1)) == 11 and int(got.get("expires_round", -1)) == 4)
	_check("计划承诺过期后返回空（round 5）", TrackerClass.get_plan(state, 1, 5).is_empty())
	var rec_ok: bool = TrackerClass.record_target(state, 1, 11, 5.0, 2, [11], p)
	TrackerClass.clear_plan(state, 1)
	_check("清理计划承诺不影响其它槽", rec_ok and TrackerClass.get_plan(state, 1, 2).is_empty() and not state.commitment_of(1).has("plan"))
	_check("目标槽仍在", state.commitment_of(1).has("target"))


func _test_prune_and_determinism() -> void:
	var state: AiTacticalState = StateClass.new()
	var p: Dictionary = _params()
	TrackerClass.record_target(state, 1, 11, 5.0, 1, [11], p)
	TrackerClass.record_position(state, 1, Vector2i(2, 2), 3.0, 0, p)
	TrackerClass.record_target(state, 2, 11, 5.0, 1, [11], p)
	TrackerClass.record_position(state, 2, Vector2i(3, 3), 3.0, 0, p)
	var removed: int = TrackerClass.prune(state, [1], 4)
	_check("剪枝：移除无效单位 2 的全部承诺（移除槽数=%d）" % removed, not state.commitment_of(2).has("target") and state.commitment_of(2).is_empty())
	_check("剪枝：保留有效单位但移除过期槽", state.commitment_of(1).has("target") and not state.commitment_of(1).has("position"))
	# 确定性：同一操作序列两次得到完全相同序列化
	var s1: AiTacticalState = StateClass.new()
	var s2: AiTacticalState = StateClass.new()
	for st: AiTacticalState in [s1, s2]:
		TrackerClass.record_target(st, 3, 22, 7.5, 1, [22], p)
		TrackerClass.record_position(st, 3, Vector2i(6, 7), 4.0, 1, p)
		TrackerClass.set_plan(st, 3, {"kind": AiDecision.Kind.ATTACK, "provider": "attack", "target_unit_id": 22, "dest_cell": Vector2i(6, 7), "skill_id": "", "skill_target_ids": [], "direction": Vector2i.ZERO, "score": 7.5}, 1, p)
	_check("同输入两次承诺序列化完全一致（确定性）", JSON.stringify(s1.to_dict()) == JSON.stringify(s2.to_dict()))


func _make_scenario() -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 6]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [9, 6], "level1_override": {"HP": 999}},
		{"unit_id": 11, "config": "vodyanitsa", "side": "PLAYER", "cell": [9, 8], "level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": "commit_case", "grid_size": [20, 14], "seed": 4, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return null
	s.make_session()
	return s


func _decide_attack_target(s: BattleScenario, actor: UnitState, targets: Array) -> AiDecision:
	var plan: Dictionary = CoordClass.ensure_plan(s, s.grid, actor.side, 1, _balance)
	return TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		s.make_pathfinder(), targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights,
		[], [], plan, null, CoordClass.multipliers_of_plan(plan), null, s)


func _test_decision_uses_target_commitment() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("承诺集成场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var t_a: UnitState = s.unit_by_id(10)
	var t_b: UnitState = s.unit_by_id(11)
	t_b.apply_damage(maxf(1.0, float(t_b.get_hp()) * 0.5))
	t_a.set_ap(0)
	t_b.set_ap(0)
	actor.set_ap(2)
	var targets: Array = [t_a, t_b]
	var w_no: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_no.target_commit_bonus = 0.0
	# 无承诺：残血目标 B 更优
	var base: AiDecision = TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		s.make_pathfinder(), targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, w_no,
		[], [], {}, null, {}, null, s)
	_check("无承诺时按残血偏好选择目标 B(u11)（实际 u%d）" % base.target_unit_id, base.kind == AiDecision.Kind.ATTACK and base.target_unit_id == 11)
	# 写入目标承诺 A（u10）且给足够承诺加分：应保持 A，不再被 B 的微小优势拉走
	s.ai_state.round = 1
	var params: Dictionary = TrackerClass.params_from_weights(_weights)
	params["target_commit_bonus"] = 20.0
	TrackerClass.record_target(s.ai_state, actor.unit_id, 10, 1.0, 1, [10, 11], params)
	var w_commit: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_commit.target_commit_bonus = 20.0
	var plan: Dictionary = CoordClass.ensure_plan(s, s.grid, actor.side, 1, _balance)
	var with_commit: AiDecision = TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		s.make_pathfinder(), targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, w_commit,
		[], [], plan, null, CoordClass.multipliers_of_plan(plan), null, s)
	_check("有目标承诺 A 时保持攻击 u10（实际 u%d，分数 %.2f）" % [with_commit.target_unit_id, with_commit.score],
		with_commit.kind == AiDecision.Kind.ATTACK and with_commit.target_unit_id == 10)
	_check("承诺加分体现在决策得分分解", float(with_commit.score) > float(base.score))
