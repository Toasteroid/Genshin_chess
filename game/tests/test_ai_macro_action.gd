extends SceneTree
## P2.2 守卫：统一候选排序与两 AP 宏动作保持（先移动再按计划攻击同一目标）。
## 运行：godot --headless --path game -s res://tests/test_ai_macro_action.gd

const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const PlannerClass = preload("res://scripts/core/ai/ai_action_planner.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weights: AiWeights


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weights = AiWeightsClass.load_from()
	print("=== P2.2 统一动作候选与两 AP 宏动作 ===")
	_test_move_then_attack_plan()
	_test_candidate_ordering_and_determinism()
	_test_old_priority_chain_replaced()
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


func _build_fixture() -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(14, 9))
	grid.set_cell_kind(Vector2i(8, 4), CellKind.Type.PASSABLE_COVER)
	var actor: UnitState = UnitState.new()
	actor.setup(1, UnitState.Side.ENEMY, ConfigLoader.read_json("res://data/units/layla.json"))
	var enemy: UnitState = UnitState.new()
	enemy.setup(11, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/layla.json"))
	grid.place_unit(1, Vector2i(3, 4))
	grid.place_unit(11, Vector2i(9, 4))
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var sniper: WeaponState = WeaponState.new(WeaponDefinition.from_dict({
		"id": "test_reposition_rifle", "kind": "ranged", "attack": 10,
		"def_pen": 0.05, "armor_pierce_rate": 0.0, "armor_pierce_sum": 0,
		"max_range": 12, "ammo_cap": 6, "burst": 1, "accuracy_profile": [], "effects": [],
	}))
	actor.set_ap(2)
	return {"grid": grid, "actor": actor, "enemy": enemy, "finder": finder, "weapon": sniper}


func _ctx(fx: Dictionary, actor_cell: Vector2i, planned_hint: Dictionary = {}) -> Dictionary:
	return {
		"actor": fx.actor, "actor_cell": actor_cell, "weapon": fx.weapon, "pathfinder": fx.finder,
		"targets": [fx.enemy], "allies": [], "grid": fx.grid,
		"cell_kind_of": Callable(fx.grid, "cell_kind_at"), "balance": _balance, "weights": _weights,
		"skills": [], "squad_plan": {}, "danger": null, "intent_mult": {}, "field": null,
		"scenario": null, "tactical": {}, "role_id": "", "directive": "", "primitives": {},
		"planned_hint": planned_hint,
	}


func _test_move_then_attack_plan() -> void:
	var fx: Dictionary = _build_fixture()
	var first: Dictionary = PlannerClass.plan(_ctx(fx, Vector2i(3, 4)))
	_check("第一次规划 ok 且有候选", bool(first.get("ok", false)) and not (first.get("candidates", []) as Array).is_empty())
	var chosen = first.get("chosen", null)
	_check("先选移动候选（provider=%s, kind=%s）" % [str(chosen.provider if chosen != null else "null"), AiDecision.kind_name(int(chosen.kind if chosen != null else -1))],
		chosen != null and chosen.provider == "move" and chosen.kind == AiDecision.Kind.MOVE)
	var decision: AiDecision = first.get("decision", null) as AiDecision
	_check("移动决策带路径/落点/候选分解", decision != null and decision.kind == AiDecision.Kind.MOVE and not decision.path.is_empty() and decision.dest_cell.x >= 0 and decision.breakdown.has("candidate_provider"))
	var plan: Dictionary = first.get("planned_action", {}) as Dictionary
	_check("移动候选产出跨 AP 计划：目标 = 敌人 u11", not plan.is_empty() and int(plan.get("kind", -1)) == AiDecision.Kind.ATTACK and int(plan.get("target_unit_id", -1)) == 11)
	if decision == null or plan.is_empty():
		return
	# 模拟执行第一 AP 的移动，第二 AP 按计划继续
	var path: Array[Vector2i] = decision.path
	fx.grid.place_unit(fx.actor.unit_id, decision.dest_cell)
	fx.finder.sync_cells(path)
	fx.actor.set_ap(1)
	var second: Dictionary = PlannerClass.plan(_ctx(fx, decision.dest_cell, plan))
	var choose2 = second.get("chosen", null)
	var decision2: AiDecision = second.get("decision", null) as AiDecision
	_check("第二 AP 继续同一计划：ATTACK 同一目标 u11（实际 %s -> u%d）" % [AiDecision.kind_name(decision2.kind if decision2 != null else -1), decision2.target_unit_id if decision2 != null else -1],
		decision2 != null and decision2.kind == AiDecision.Kind.ATTACK and decision2.target_unit_id == int(plan.get("target_unit_id", -1)))
	_check("第二 AP 决策来自统一评分（provider=attack, score=%.2f）" % float(choose2.score if choose2 != null else -1.0),
		choose2 != null and choose2.provider == "attack" and decision2.breakdown.get("candidate_provider", "") == "attack")


func _test_candidate_ordering_and_determinism() -> void:
	var fx: Dictionary = _build_fixture()
	var a: Dictionary = PlannerClass.plan(_ctx(fx, Vector2i(3, 4)))
	var b: Dictionary = PlannerClass.plan(_ctx(fx, Vector2i(3, 4)))
	var cands: Array = a.get("candidates", []) as Array
	var sorted_ok: bool = true
	var providers: Dictionary = {}
	for i: int in cands.size():
		var c = cands[i]
		providers[str(c.provider)] = true
		if i > 0 and float(c.score) > float((cands[i - 1]).score) + 0.000001:
			sorted_ok = false
	_check("候选按 score 从高到低排序（共 %d 个候选，providers=%s）" % [cands.size(), str(providers.keys())],
		sorted_ok and cands.size() >= 2)
	_check("候选池包含多类来源（攻击+移动+监视等统一比较）",
		providers.has("attack") and providers.has("move") and providers.has("overwatch"))
	var same: bool = cands.size() == (b.get("candidates", []) as Array).size()
	if same:
		for i: int in cands.size():
			var ca = cands[i]
			var cb: Variant = (b.get("candidates", []) as Array)[i]
			if ca.provider != cb.provider or not is_equal_approx(float(ca.score), float(cb.score)) or ca.target_unit_id != cb.target_unit_id or ca.dest_cell != cb.dest_cell:
				same = false
				break
	_check("同一输入两次规划候选顺序与分数完全一致（确定性）", same)


func _test_old_priority_chain_replaced() -> void:
	var tactics_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/tactical_ai.gd")
	var planner_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/ai_action_planner.gd")
	_check("TacticalAi 已移除「技能先返回就结束」的前置链（委托 AiActionPlanner）",
		not tactics_src.contains("AiSkillPicker") and tactics_src.contains("Planner.plan(ctx)"))
	_check("AiActionPlanner 对所有候选统一排序（含确定性并列裁决与 END_TURN 穷尽 reason）",
		planner_src.contains("sort_custom") and planner_src.contains("no_candidates") and planner_src.contains("candidate_provider"))
	# 对照：旧实现里技能先于攻击/移动直接 return；新规划器候选池同时含 skill 入口与 attack/move/overwatch/crouch/reload
	_check("规划器候选提供者齐全（skill/attack/move/reload/overwatch/approach/flee/crouch）",
		planner_src.contains("SkillPicker.pick") and planner_src.contains("_reload_decision") and planner_src.contains("_can_overwatch") and planner_src.contains("_door_aware_route") and planner_src.contains("_flee_decision") and planner_src.contains("CrouchActionClass"))
