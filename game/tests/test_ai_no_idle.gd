extends SceneTree
## P2.2 守卫：统一候选 + 不空窗兜底（技能 CD/无目标/打不到时必须选有意义兜底；END_TURN 仅穷尽且带原因）。
## 运行：godot --headless --path game -s res://tests/test_ai_no_idle.gd

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const PlannerClass = preload("res://scripts/core/ai/ai_action_planner.gd")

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
	print("=== P2.2 统一候选与不空窗兜底 ===")
	_test_melee_no_target_crouch()
	_test_ranged_no_target_fallback()
	_test_ap_zero()
	_test_exhausted_end_turn_reason()
	_test_real_target_approach()
	_test_source_and_driver()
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


func _scenario(enemy_id: String, enemy_cell: Vector2i, player_id: String, player_cell: Vector2i) -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": enemy_id, "side": "ENEMY", "cell": [enemy_cell.x, enemy_cell.y]},
		{"unit_id": 10, "config": player_id, "side": "PLAYER", "cell": [player_cell.x, player_cell.y],
			"level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "no_idle_case", "grid_size": [30, 18], "seed": 5, "units": units,
	}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		push_error("场景装配失败 %s" % str(s.errors if s != null else []))
		return null
	s.make_session()
	return s


func _decide(s: BattleScenario, actor: UnitState, weapon: WeaponState, targets: Array) -> AiDecision:
	var cell: Vector2i = s.grid.get_cell_of(actor.unit_id)
	actor.set_ap(2)
	return TacticalAi.decide(actor, cell, weapon, s.make_pathfinder(), targets, s.grid,
		Callable(s.grid, "cell_kind_at"), _balance, _weights, [], [], {}, null, {}, null, s)


func _test_melee_no_target_crouch() -> void:
	var s: BattleScenario = _scenario("fatui_husky", Vector2i(5, 5), "vodyanitsa", Vector2i(24, 14))
	if s == null:
		_check("近战场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var weapon: WeaponState = s.main_weapon_of(actor.unit_id)
	var decision: AiDecision = _decide(s, actor, weapon, [])
	_check("近战无目标且 AP>0：不空过，选择蹲伏/防守兜底（实际 %s/%s）" % [AiDecision.kind_name(decision.kind), decision.reason],
		decision.kind == AiDecision.Kind.CROUCH and decision.reason == "defensive_crouch")
	_check("兜底决策带候选来源与分数（provider=%s）" % str(decision.breakdown.get("candidate_provider", "")),
		decision.breakdown.get("candidate_provider", "") == "crouch" and decision.score > 0.0)


func _test_ranged_no_target_fallback() -> void:
	var s: BattleScenario = _scenario("fatui_line_infantry", Vector2i(5, 5), "vodyanitsa", Vector2i(24, 14))
	if s == null:
		_check("远程场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var bow: WeaponState = _weapons.create_state("bow_01")
	var decision: AiDecision = _decide(s, actor, bow, [])
	_check("远程无目标且 AP>0：选择有意义兜底而非 END_TURN（实际 %s/%s）" % [AiDecision.kind_name(decision.kind), decision.reason],
		decision.kind != AiDecision.Kind.END_TURN and not decision.reason.is_empty())
	_check("远程兜底来自统一候选评分（provider=%s）" % str(decision.breakdown.get("candidate_provider", "")),
		["overwatch", "crouch", "approach"].has(str(decision.breakdown.get("candidate_provider", ""))))


func _test_ap_zero() -> void:
	var s: BattleScenario = _scenario("fatui_husky", Vector2i(5, 5), "vodyanitsa", Vector2i(24, 14))
	if s == null:
		return
	var actor: UnitState = s.unit_by_id(1)
	actor.set_ap(0)
	var decision: AiDecision = TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		s.make_pathfinder(), [], s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights, [], [], {}, null, {}, null, s)
	_check("AP=0：END_TURN 且 reason=no_ap", decision.kind == AiDecision.Kind.END_TURN and decision.reason == "no_ap")


func _test_exhausted_end_turn_reason() -> void:
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.ENEMY, {
		"level1": {"HP": 30, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.6, "STRIKE": 0.6, "SPEED": 4},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(8, 8))
	grid.place_unit(1, Vector2i(2, 2))
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var sword: WeaponState = _weapons.create_state("sword_01")
	var decision: AiDecision = TacticalAi.decide(unit, Vector2i(2, 2), sword, finder, [], grid,
		Callable(grid, "cell_kind_at"), _balance, _weights)
	_check("穷尽候选（无目标/无场景/无监视/无蹲伏）：END_TURN 且 reason 非空（%s）" % decision.reason,
		decision.kind == AiDecision.Kind.END_TURN and decision.reason == "no_candidates")


func _test_real_target_approach() -> void:
	var s: BattleScenario = _scenario("fatui_husky", Vector2i(3, 8), "vodyanitsa", Vector2i(26, 14))
	if s == null:
		return
	var actor: UnitState = s.unit_by_id(1)
	var targets: Array = []
	for u: UnitState in s.units:
		if u.side != actor.side and u.can_be_targeted():
			targets.append(u)
	var decision: AiDecision = _decide(s, actor, s.main_weapon_of(actor.unit_id), targets)
	_check("有远处真实目标：不空过且带候选来源（实际 %s/%s）" % [AiDecision.kind_name(decision.kind), decision.reason],
		decision.kind != AiDecision.Kind.END_TURN and decision.breakdown.has("candidate_provider"))


func _test_source_and_driver() -> void:
	var tactics_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/tactical_ai.gd")
	var planner_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/ai_action_planner.gd")
	var driver_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/ai_driver.gd")
	_check("TacticalAi 不再直接调用 AiSkillPicker/pick（技能只作为 planner 候选提供者）",
		not tactics_src.contains("AiSkillPicker") and tactics_src.contains("Planner.plan"))
	_check("AiActionPlanner 统一收集 skill/move/attack/overwatch/crouch 等候选", planner_src.contains("SkillPicker.pick") and planner_src.contains("_can_overwatch") and planner_src.contains("CrouchActionClass"))
	_check("AiDriver 支持提交 CROUCH 且在核心层构造 CrouchAction（不依赖 ui）",
		driver_src.contains("_submit_crouch") and driver_src.contains("CrouchAction.new") and not driver_src.contains("SkillCommit"))
