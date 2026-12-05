extends SceneTree
## AI 决策层自测（不含端到端）。
## 运行：godot --headless --path game -s res://tests/test_ai_brain.gd
##
## 覆盖：
##   1. AiWeights 从 data/ai/weights.json 读入且字段对得上
##   2. AiTargetScorer：按期望收益排序 / 残血优先 / 超射程与无 LoS 直接不入选
##   3. TacticalPosition：一次 BFS 出候选落点，闭合门按可通行参与规划
##   4. AiBrain 优先级：能打就打 -> 空弹匣换弹 -> 移动 -> 监视 -> 结束回合
##   5. AiDecision 的标签与类型名（战报可读性）
##
## 注意：本套件**不验证战斗公式**（那是 test_combat_formulas / test_attack_resolver 的事）。
## AI 的期望值来自 AttackResolver.preview_volley()，与真正开火共用同一条链路。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== Genshin_Chess AI 决策自测 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())

	_test_weights()
	_test_target_scorer()
	_test_target_rejections()
	_test_position_gather()
	_test_reposition()
	_test_brain_priority()
	_test_decision_labels()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_hp: int = 90, p_speed: int = 5) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {
			"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": p_speed,
		},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _weapon(p_id: String) -> WeaponState:
	return _registry.create_state(p_id)


func _grid(size: Vector2i = Vector2i(12, 8)) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	return grid


## 单位先落格，再建寻路器（寻路器在 setup 时一次性读完占用）
func _pathfinder(grid: GridState) -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	return finder


func _kind_of(grid: GridState) -> Callable:
	return Callable(grid, "cell_kind_at")


# ---------------------------------------------------------------- 1. 权重

func _test_weights() -> void:
	_weights = AiWeights.load_from()
	_check("权重从配置读入（hp_damage=1.0）", is_equal_approx(_weights.hp_damage, 1.0))
	_check("权重从配置读入（cover_scale=12.0）", is_equal_approx(_weights.cover_scale, 12.0))
	_check("权重从配置读入（approach_scale=0.3）", is_equal_approx(_weights.approach_scale, 0.3))
	_check("权重从配置读入（fire_bonus=25）", is_equal_approx(_weights.fire_bonus, 25.0))
	var roundtrip: AiWeights = AiWeights.from_dict(_weights.to_dict())
	_check("权重可往返序列化", is_equal_approx(roundtrip.lethal, _weights.lethal))
	# 缺字段时用默认值，不会崩
	var partial: AiWeights = AiWeights.from_dict({"hp_damage": 2.5})
	_check("缺字段回落到默认值", is_equal_approx(partial.hp_damage, 2.5) and is_equal_approx(partial.lethal, 30.0))


# ---------------------------------------------------------------- 2. 目标打分

func _test_target_scorer() -> void:
	var grid: GridState = _grid()
	var actor: UnitState = _unit(1, UnitState.Side.PLAYER)
	var healthy: UnitState = _unit(11, UnitState.Side.ENEMY, 90)
	var wounded: UnitState = _unit(12, UnitState.Side.ENEMY, 90)
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(11, Vector2i(4, 1))
	grid.place_unit(12, Vector2i(4, 3))
	var finder: BattlePathfinder = _pathfinder(grid)
	_check("寻路器就绪", finder.is_ready())

	# 打掉 70 HP，把 u12 打成残血（20/90）
	wounded.apply_damage(70.0)
	_check("u12 已经残血", wounded.get_hp() == 20)

	var weapon: WeaponState = _weapon("bow_01")
	var ranked: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), weapon,
		[healthy, wounded], grid, _kind_of(grid), _balance, _weights)
	_check("两个目标都可打 -> 两个候选", ranked.size() == 2)
	_check("候选取残血目标（残血偏好）", ranked.size() == 2 and (ranked[0] as AiTargetScorer.Candidate).target.unit_id == 12)
	_check("候选分数从高到低排序",
		ranked.size() == 2 and (ranked[0] as AiTargetScorer.Candidate).score >= (ranked[1] as AiTargetScorer.Candidate).score)

	var best: AiTargetScorer.Candidate = AiTargetScorer.best(actor, Vector2i(1, 1), weapon,
		[healthy, wounded], grid, _kind_of(grid), _balance, _weights)
	_check("best() 返回第一名", best != null and best.target.unit_id == 12)
	_check("预判给了合法的命中率", best != null and best.preview.hit_chance > 0.0 and best.preview.damage_per_hit > 0.0)
	_check("预判没有真的扣血（只读）", wounded.get_hp() == 20 and healthy.get_hp() == 90)

	# 同分时确定性：HP 相同则按 unit_id 升序（禁止随机平局）
	var twin_a: UnitState = _unit(21, UnitState.Side.ENEMY, 90)
	var twin_b: UnitState = _unit(20, UnitState.Side.ENEMY, 90)
	grid.place_unit(21, Vector2i(4, 5))
	grid.place_unit(20, Vector2i(4, 6))
	var twins: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), weapon,
		[twin_a, twin_b], grid, _kind_of(grid), _balance, _weights)
	_check("同分时按 unit_id 升序（确定性）",
		twins.size() == 2 and (twins[0] as AiTargetScorer.Candidate).target.unit_id == 20)


# ---------------------------------------------------------------- 3. 非法目标

func _test_target_rejections() -> void:
	# 超射程：burst_rifle 射程 10，目标在欧氏 floor 11 处
	var grid: GridState = _grid()
	var actor: UnitState = _unit(1, UnitState.Side.PLAYER)
	var far: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(11, Vector2i(11, 7))
	var ranked: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), _weapon("burst_rifle"),
		[far], grid, _kind_of(grid), _balance, _weights)
	_check("超出射程的目标不进候选", ranked.is_empty())

	# 视线被掩体挡住：R-46 之后 AI 会**自动探身**，所以这个目标仍然可打。
	# ⚠️ 2026-11-21 口径改为 supercover 后：**擦到墙角也算挡**，
	# 所以「正对单格掩体」已经绕不出去了，必须用「线真的从掩体旁通过」的局面。
	var walled: GridState = _grid()
	walled.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var blocked_target: UnitState = _unit(12, UnitState.Side.ENEMY)
	walled.place_unit(1, Vector2i(2, 2))
	walled.place_unit(12, Vector2i(5, 3))
	var peekable: Array = AiTargetScorer.rank(actor, Vector2i(2, 2), _weapon("bow_01"),
		[blocked_target], walled, _kind_of(walled), _balance, _weights)
	_check("被掩体挡住时 AI 会自动探身，目标仍进候选（R-46）", not peekable.is_empty())

	# 但**正对单格掩体**时，探身线会擦到墙角 -> 新口径下不可达（明确记录这条边界）
	var head_on: GridState = _grid()
	var head_on_target: UnitState = _unit(14, UnitState.Side.ENEMY)
	head_on.set_cell_kind(Vector2i(2, 1), CellKind.Type.IMPASSABLE_COVER)
	head_on.place_unit(1, Vector2i(1, 1))
	head_on.place_unit(14, Vector2i(3, 1))
	var head_on_ranked: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), _weapon("bow_01"),
		[head_on_target], head_on, _kind_of(head_on), _balance, _weights)
	_check("正对单格掩体时探身也绕不出去（擦角算挡）", head_on_ranked.is_empty())

	# 但**纯障碍**不是掩体，绕不过去 -> 仍然不可选中
	var obstacle_grid: GridState = _grid()
	obstacle_grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.BLOCKER)
	var behind_obstacle: UnitState = _unit(13, UnitState.Side.ENEMY)
	obstacle_grid.place_unit(1, Vector2i(1, 1))
	obstacle_grid.place_unit(13, Vector2i(3, 1))
	var blocked: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), _weapon("bow_01"),
		[behind_obstacle], obstacle_grid, _kind_of(obstacle_grid), _balance, _weights)
	_check("纯障碍挡住且未探身 -> 不可选中", blocked.is_empty())

	# 对照：同一局面下目标开监视，这一枪仍然合法（探身只改「看哪一格」，不额外开口子，也不额外封口）
	# ⚠️ 2026-11-22 修正：这里原来传的 actor_cell 是 (1,1)（上一段 obstacle 场景的坐标），
	#    在 R-52「必须正交贴着掩体」之后 (1,1) 根本够不到 (3,2) 那堵墙 —— 旧断言其实是在
	#    吃「斜角/远距离也能探身」的红利。坐标改回本段的 (2,2)。
	blocked_target.set_on_overwatch(true)
	var peeking: Array = AiTargetScorer.rank(actor, Vector2i(2, 2), _weapon("bow_01"),
		[blocked_target], walled, _kind_of(walled), _balance, _weights)
	_check("目标开监视后这一枪仍合法（对照）", peeking.size() == 1)

	# 倒地者不可选中（R-16）
	var downed: UnitState = _unit(13, UnitState.Side.PLAYER)
	downed.enter_downed(4)
	var against_downed: Array = AiTargetScorer.rank(actor, Vector2i(1, 1), _weapon("bow_01"),
		[downed], grid, _kind_of(grid), _balance, _weights)
	_check("倒地者不可作为目标", against_downed.is_empty())


# ---------------------------------------------------------------- 4. 落点评分

## v2：候选落点由 TacticalPosition.gather（一次 BFS）产出，路径由父指针还原。
func _test_position_gather() -> void:
	var grid: GridState = _grid()
	var actor: UnitState = _unit(1, UnitState.Side.PLAYER, 90, 5)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(11, Vector2i(6, 1))
	var finder: BattlePathfinder = _pathfinder(grid)
	var slots: Array = TacticalPosition.gather(actor, Vector2i(1, 1), finder, grid, 5)
	_check("BFS 产出可达格（>0）", slots.size() > 0)
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(slots, Vector2i(1, 1))
	_check("原地一定在候选里（含起点）", stay != null and stay.steps == 0)
	var too_far: bool = false
	var path_ok: bool = true
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot.steps > 5:
			too_far = true
		if slot.steps > 0 and slot.path[slot.path.size() - 1] != slot.cell:
			path_ok = false
	_check("所有候选都在 SPEED 步内（≤5）", not too_far)
	_check("路径终点与落点一致", path_ok)

	# 闭合门按「可通行」参与规划（门是 0 AP 的通道），但门格不是固体
	var door_grid: GridState = _grid()
	door_grid.set_door(Vector2i(4, 1), CellKind.Type.IMPASSABLE_COVER)
	door_grid.place_unit(1, Vector2i(1, 1))
	var door_finder: BattlePathfinder = _pathfinder(door_grid)
	var through: Array = TacticalPosition.gather(actor, Vector2i(1, 1), door_finder, door_grid, 5)
	var reached: bool = false
	for raw: Variant in through:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot.cell.x > 4:
			reached = true
	_check("闭合门不阻断规划（能规划到门后）", reached)


# ---------------------------------------------------------------- 4.5 走位换射击位（T-111）

## T-111 的核心命题保留，但实现换成 v2 的目标函数：
## **「能打」不等于「现在打最划算」** —— 侧翼射击位的期望收益要盖过路程成本。
## 夹具：狙击枪 + 目标身边有半身掩体（+20% 闪避），原地命中约 48%、绕到侧翼约 92%。
func _test_reposition() -> void:
	var grid: GridState = _grid(Vector2i(14, 9))
	grid.set_cell_kind(Vector2i(8, 4), CellKind.Type.PASSABLE_COVER)
	# 用配置里的真实单位（与探针一致），否则 SHOOT/DEF 不同会让数值对不上
	var actor: UnitState = UnitState.new()
	actor.setup(1, UnitState.Side.ENEMY, ConfigLoader.read_json("res://data/units/layla.json"))
	var enemy: UnitState = UnitState.new()
	enemy.setup(11, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/layla.json"))
	grid.place_unit(1, Vector2i(3, 4))
	grid.place_unit(11, Vector2i(9, 4))
	var finder: BattlePathfinder = _pathfinder(grid)
	var sniper: WeaponState = WeaponState.new(WeaponDefinition.from_dict({
		"id": "test_reposition_rifle", "kind": "ranged", "attack": 10,
		"def_pen": 0.05, "armor_pierce_rate": 0.0, "armor_pierce_sum": 0,
		"max_range": 12, "ammo_cap": 6, "burst": 1, "accuracy_profile": [], "effects": [],
	}))
	var targets: Array = [enemy]
	var kind_of: Callable = _kind_of(grid)

	# ---- 前提：原地确实打得着
	var now: AiTargetScorer.Candidate = AiTargetScorer.best(
		actor, Vector2i(3, 4), sniper, targets, grid, kind_of, _balance, _weights)
	_check("前提：原地就能开火（否则用例无效）", now != null)
	actor.set_ap(2)
	var slots: Array = TacticalPosition.gather(actor, Vector2i(3, 4), finder, grid, 5)
	var evaluated: Array = TacticalPosition.evaluate(slots, AiEvalContext.make(actor, Vector2i(3, 4), sniper, targets, grid, kind_of, _balance, _weights))
	var stay: TacticalPosition.Slot = TacticalPosition.stay_slot(evaluated, Vector2i(3, 4))
	var best: TacticalPosition.Slot = evaluated[0] as TacticalPosition.Slot
	_check("存在明显更好的站位（%s -> %s）" % [
		("-" if stay == null else str(stay.cell)), str(best.cell)], best.cell != Vector2i(3, 4))

	# ---- ① 决策必须是「先走位」，并且带路径与落点
	var decision: AiDecision = AiBrain.decide(
		actor, Vector2i(3, 4), sniper, finder, targets, grid, kind_of, _balance, _weights)
	_check("决策 = MOVE（先走位再打）", decision.kind == AiDecision.Kind.MOVE)
	_check("决策原因标明是走位（%s）" % decision.reason,
		decision.reason == "kite" or decision.reason == "charge")
	_check("带上了路径与落点", not decision.path.is_empty() and decision.dest_cell.x >= 0)

	# ---- ② 只剩 1 AP：可以只走位（下回合再打），但绝不许规划付不起的路
	actor.set_ap(1)
	var low_ap: AiDecision = AiBrain.decide(
		actor, Vector2i(3, 4), sniper, finder, targets, grid, kind_of, _balance, _weights)
	_check("只剩 1 AP 时也绝不交付付不起的移动",
		low_ap.kind != AiDecision.Kind.MOVE \
		or ApEconomy.can_purchase(1, ApEconomy.move_cost(low_ap.path.size(), 5)))

	# ---- ③ 反例：门槛调到极高 -> 也不走位（走位由门槛控制，不是无条件）
	actor.set_ap(2)
	var greedy: AiWeights = AiWeights.load_from()
	greedy.reposition_margin = 999.0
	greedy.min_improvement = 999.0
	var gated: AiDecision = AiBrain.decide(
		actor, Vector2i(3, 4), sniper, finder, targets, grid, kind_of, _balance, greedy)
	_check("门槛极高时改回原地开火", gated.kind == AiDecision.Kind.ATTACK)

	# ---- ④ v2 口径：弓箭贴脸必须后撤，把敌人卡在射程边缘
	var open_grid: GridState = _grid()
	open_grid.place_unit(1, Vector2i(5, 4))
	open_grid.place_unit(11, Vector2i(6, 4))
	var open_finder: BattlePathfinder = _pathfinder(open_grid)
	actor.set_ap(2)
	var open_decision: AiDecision = AiBrain.decide(
		actor, Vector2i(5, 4), _weapon("bow_01"), open_finder, targets, open_grid,
		_kind_of(open_grid), _balance, _weights)
	_check("远程贴脸时后撤（v2 射程带）",
		open_decision.kind == AiDecision.Kind.MOVE \
		and BoardMetrics.chebyshev(open_decision.dest_cell, Vector2i(6, 4)) > 1)


# ---------------------------------------------------------------- 5. 优先级

func _test_brain_priority() -> void:
	# (a) 能打就打
	var grid: GridState = _grid()
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY)
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(11, Vector2i(5, 1))
	var finder: BattlePathfinder = _pathfinder(grid)
	var bow: WeaponState = _weapon("bow_01")

	var attack: AiDecision = AiBrain.decide(shooter, Vector2i(1, 1), bow, finder,
		[enemy], grid, _kind_of(grid), _balance, _weights)
	_check("能开火 -> ATTACK", attack.kind == AiDecision.Kind.ATTACK)
	_check("ATTACK 打的是那个敌人", attack.target_unit_id == 11)
	_check("ATTACK 分数为正", attack.score > 0.0)

	# (b) 弹匣打空 -> 换弹
	bow.spend(bow.definition.ammo_cap)
	_check("弹匣已空（前置条件）", bow.available_shots() == 0)
	var reload_decision: AiDecision = AiBrain.decide(shooter, Vector2i(1, 1), bow, finder,
		[enemy], grid, _kind_of(grid), _balance, _weights)
	_check("空弹匣 -> RELOAD", reload_decision.kind == AiDecision.Kind.RELOAD)

	# (c) 打不到 -> 移动（换回有弹的武器）
	var empty_grid: GridState = _grid()
	var melee_unit: UnitState = _unit(2, UnitState.Side.PLAYER)
	var far_enemy: UnitState = _unit(12, UnitState.Side.ENEMY)
	empty_grid.place_unit(2, Vector2i(1, 1))
	empty_grid.place_unit(12, Vector2i(7, 1))
	var empty_finder: BattlePathfinder = _pathfinder(empty_grid)
	var move: AiDecision = AiBrain.decide(melee_unit, Vector2i(1, 1), _weapon("sword_01"),
		empty_finder, [far_enemy], empty_grid, _kind_of(empty_grid), _balance, _weights)
	_check("打不到 -> MOVE", move.kind == AiDecision.Kind.MOVE)
	_check("MOVE 带路径与落点", not move.path.is_empty() and move.dest_cell.x >= 0)

	# (d) 没有目标 -> 远程单位开监视
	var hold_unit: UnitState = _unit(3, UnitState.Side.PLAYER)
	var hold_grid: GridState = _grid()
	hold_grid.place_unit(3, Vector2i(1, 1))
	var hold_finder: BattlePathfinder = _pathfinder(hold_grid)
	var overwatch: AiDecision = AiBrain.decide(hold_unit, Vector2i(1, 1), _weapon("bow_01"),
		hold_finder, [], hold_grid, _kind_of(hold_grid), _balance, _weights)
	_check("无目标且是远程 -> OVERWATCH", overwatch.kind == AiDecision.Kind.OVERWATCH)

	# (e) 近战无目标 -> 结束回合（近战不能开监视）
	var melee_hold: AiDecision = AiBrain.decide(hold_unit, Vector2i(1, 1), _weapon("sword_01"),
		hold_finder, [], hold_grid, _kind_of(hold_grid), _balance, _weights)
	_check("近战无目标 -> END_TURN", melee_hold.kind == AiDecision.Kind.END_TURN)

	# (f) 无法行动 / 没有 AP
	var downed_unit: UnitState = _unit(4, UnitState.Side.PLAYER)
	downed_unit.enter_downed(4)
	var inactive: AiDecision = AiBrain.decide(downed_unit, Vector2i(1, 1), _weapon("bow_01"),
		hold_finder, [], hold_grid, _kind_of(hold_grid), _balance, _weights)
	_check("倒地单位 -> END_TURN", inactive.kind == AiDecision.Kind.END_TURN and inactive.reason == "inactive")

	hold_unit.set_ap(0)
	var broke: AiDecision = AiBrain.decide(hold_unit, Vector2i(1, 1), _weapon("bow_01"),
		hold_finder, [], hold_grid, _kind_of(hold_grid), _balance, _weights)
	_check("没有 AP -> END_TURN", broke.kind == AiDecision.Kind.END_TURN and broke.reason == "no_ap")


# ---------------------------------------------------------------- 6. 决策对象

func _test_decision_labels() -> void:
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "best_target")
	decision.target_unit_id = 7
	decision.score = 12.5
	_check("决策标签含类型与目标", decision.label().contains("ATTACK") and decision.label().contains("u7"))
	_check("类型名可读", AiDecision.kind_name(AiDecision.Kind.MOVE) == "MOVE")
	var move: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "better_position")
	move.dest_cell = Vector2i(3, 4)
	move.path = [Vector2i(2, 4), Vector2i(3, 4)]
	_check("移动决策标签含落点与步数",
		move.label().contains("(3, 4)") and move.label().contains("2 步"))


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
