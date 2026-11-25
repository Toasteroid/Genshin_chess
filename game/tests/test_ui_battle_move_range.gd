extends SceneTree
## UI-04 验收：移动范围分档（MoveRange）+ 移动提交（MoveCommit）。
##
## 覆盖：
##   1. 可达集合里的每一格：步数 == 切比雪夫距离（8 连通最优步数恒等于它）
##   2. 分档：步数 ≤ SPEED → ONE_AP；SPEED < 步数 ≤ 2×SPEED → ALL_AP；超过 2×SPEED 不在集合里
##   3. AP 不足时高级档位整档消失（ap=0 → 空范围）
##   4. 起点不在范围里；cells() 数量 == 两档之和
##   5. MoveCommit：空路径 → null；超距 → null；正常路径 → MoveAction，代价与 ApEconomy 一致
##   6. 端到端：提交移动后单位真的到了目标格、AP 按档位扣减（先验后扣）

const SCENARIO_PATH: String = "res://data/battles/skirmish_3v3.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 移动范围 / 移动提交（UI-04）===")
	var scenario: BattleScenario = _make_scenario()
	if scenario == null or scenario.has_errors():
		print("  [FAIL] 场景装配失败: %s" % str(scenario.errors if scenario != null else "null"))
		quit(1)
		return
	var session: BattleSession = scenario.make_session()
	var pathfinder: BattlePathfinder = scenario.make_pathfinder()
	var unit: UnitState = scenario.units_of_side(UnitState.Side.PLAYER)[0]
	var origin: Vector2i = scenario.grid.get_cell_of(unit.unit_id)
	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED)

	_test_range_shape(pathfinder, origin, speed)
	_test_range_steps_match_chebyshev(pathfinder, origin, speed)
	_test_tiers(pathfinder, origin, speed)
	_test_ap_gate(pathfinder, origin, speed)
	_test_commit_build(scenario, unit)
	_test_commit_end_to_end(scenario, session, pathfinder, unit)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 用例

func _test_range_shape(pathfinder: BattlePathfinder, origin: Vector2i, speed: int) -> void:
	var r: MoveRange = MoveRange.compute(pathfinder, origin, speed, 2)
	_check("范围非空", r.count() > 0)
	_check("起点不在范围内", not r.is_reachable(origin))
	# T-222 起 scanned_cells = BFS 访问过的格数（含起点），不再是「全图格数-1」：
	# 新实现只扩散到 2×SPEED 半径，绝不扫全图（150×250 上是 419 vs 37,499）。
	var total_cells: int = pathfinder.grid_size().x * pathfinder.grid_size().y
	_check("扫描格数 <= 全图格数（%d <= %d）" % [r.scanned_cells, total_cells], r.scanned_cells <= total_cells)
	_check("扫描格数 >= 可达格数（%d >= %d）" % [r.scanned_cells, r.count()], r.scanned_cells >= r.count())
	_check("扫描格数远小于全图（BFS 半径封顶）", r.scanned_cells < total_cells)
	_check("cells() 数量 == 两档之和",
		r.cells().size() == r.cells_of_tier(MoveRange.Tier.ONE_AP).size() + r.cells_of_tier(MoveRange.Tier.ALL_AP).size())
	_check("pathfinder 为空时返回空范围", MoveRange.compute(null, origin, speed, 2).count() == 0)


## 注意：切比雪夫距离是**下界**，不是等值。
## 无障碍的开阔地上 8 连通最优步数恰好等于切比雪夫；**有墙/掩体时寻路要绕行**，
## 实际步数会大于它（而 AP 是按实际步数计的，R-27）。
func _test_range_steps_match_chebyshev(pathfinder: BattlePathfinder, origin: Vector2i, speed: int) -> void:
	var r: MoveRange = MoveRange.compute(pathfinder, origin, speed, 2)
	var below: int = 0
	var exact: int = 0
	for cell: Vector2i in r.cells():
		var steps: int = r.steps_of(cell)
		var cheb: int = BoardMetrics.chebyshev(origin, cell)
		if steps < cheb:
			below += 1
		if steps == cheb:
			exact += 1
	_check("每一格步数 >= 切比雪夫距离（%d 格）" % r.count(), below == 0)
	_check("开阔处步数与切比雪夫相等（%d 格）" % exact, exact > 0)


func _test_tiers(pathfinder: BattlePathfinder, origin: Vector2i, speed: int) -> void:
	var r: MoveRange = MoveRange.compute(pathfinder, origin, speed, 2)
	var bad_tier: int = 0
	var bad_cap: int = 0
	for cell: Vector2i in r.cells():
		var steps: int = r.steps_of(cell)
		var tier: int = r.tier_of(cell)
		if steps > speed * 2:
			bad_cap += 1
		var expect: int = MoveRange.Tier.ONE_AP if steps <= speed else MoveRange.Tier.ALL_AP
		if tier != expect:
			bad_tier += 1
	_check("没有超过 2×SPEED 的格", bad_cap == 0)
	_check("分档与 SPEED 阈值一致", bad_tier == 0)
	_check("ONE_AP 档的代价是 1 AP 且不结束回合", _tier_cost_ok(r, MoveRange.Tier.ONE_AP))
	_check("ALL_AP 档的代价是「耗尽并结束回合」", _tier_cost_ok(r, MoveRange.Tier.ALL_AP))


func _test_ap_gate(pathfinder: BattlePathfinder, origin: Vector2i, speed: int) -> void:
	var no_ap: MoveRange = MoveRange.compute(pathfinder, origin, speed, 0)
	_check("AP=0 时没有可达格", no_ap.count() == 0)
	var one_ap: MoveRange = MoveRange.compute(pathfinder, origin, speed, 1)
	_check("AP=1 时仍可移动", one_ap.count() > 0)

	# 用户 2026-11-21 确认的颜色语义（对齐 XCOM）：AP=1 时任何移动都会把 AP 用光，
	# 所以**全部格子都该是 ALL_AP（黄）**，一个蓝色都不该有。
	_check("AP=1 时没有蓝色格（全部会用光 AP）",
		one_ap.cells_of_tier(MoveRange.Tier.ONE_AP).size() == 0)
	_check("AP=1 时可达格全部是黄色",
		one_ap.cells_of_tier(MoveRange.Tier.ALL_AP).size() == one_ap.count())
	# 但「用光 AP」不等于「结束回合」：1 AP 的短移动仍不结束回合
	var any_cell: Vector2i = one_ap.cells_of_tier(MoveRange.Tier.ALL_AP)[0]
	var cost: ApEconomy.Cost = one_ap.cost_of(any_cell)
	_check("AP=1 的短移动：颜色是黄但代价仍是 1 AP 且不结束回合",
		cost.ap == 1 and not cost.ends_turn and cost.consumes_all == false)

	# R-44（用户 2026-11-21 确认）：冲刺（SPEED < d ≤ 2×SPEED）要求满 AP。
	# 所以 AP=1 时**不能**再选冲刺格 —— 这是修掉「走一步之后范围反而变大」的关键。
	var over_speed: int = 0
	for cell: Vector2i in one_ap.cells():
		if one_ap.steps_of(cell) > speed:
			over_speed += 1
	_check("AP=1 时没有超过 SPEED 的可达格（冲刺需满 AP，R-44）", over_speed == 0)

	# AP=2 时短移动仍是蓝色（不会用光），且冲刺格存在
	var two_ap: MoveRange = MoveRange.compute(pathfinder, origin, speed, 2)
	_check("AP=2 时短移动是蓝色", two_ap.cells_of_tier(MoveRange.Tier.ONE_AP).size() > 0)
	var long_moves: int = 0
	for cell: Vector2i in two_ap.cells():
		if two_ap.steps_of(cell) > speed:
			long_moves += 1
	_check("AP=2 时存在冲刺格（%d 格）" % long_moves, long_moves > 0)
	_check("AP=2 的可达格数 > AP=1 的可达格数（满 AP 才能冲）",
		two_ap.count() > one_ap.count())


func _test_commit_build(scenario: BattleScenario, unit: UnitState) -> void:
	var empty_path: Array[Vector2i] = []
	_check("空路径 -> null", MoveCommit.build(unit, empty_path, scenario.grid, null) == null)

	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED)
	var too_far: Array[Vector2i] = []
	for i: int in speed * 2 + 1:
		too_far.append(Vector2i(0, 0))
	_check("超过 2×SPEED -> null", MoveCommit.build(unit, too_far, scenario.grid, null) == null)

	var ok_path: Array[Vector2i] = [scenario.grid.get_cell_of(unit.unit_id)]
	var action: MoveAction = MoveCommit.build(unit, ok_path, scenario.grid, null)
	_check("合法路径 -> MoveAction", action != null)
	if action != null:
		var expect: ApEconomy.Cost = ApEconomy.move_cost(1, speed)
		_check("代价来自 ApEconomy（1 步 = 1 AP，不结束回合）",
			action.ap_cost != null and action.ap_cost.ap == expect.ap and action.ap_cost.ends_turn == expect.ends_turn)


func _test_commit_end_to_end(scenario: BattleScenario, session: BattleSession, pathfinder: BattlePathfinder, unit: UnitState) -> void:
	_advance_to_input(session)
	var actor: UnitState = session.current_unit()
	_check("推进到了某个单位的回合", actor != null)
	if actor == null:
		return
	var actor_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id)
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	var ap_before: int = actor.get_ap()


	# 找一个「1 AP 档」的目标格：代价确定、不会因为耗尽 AP 中断
	var r: MoveRange = MoveRange.compute(pathfinder, actor_cell, speed, ap_before)
	var target: Vector2i = Vector2i(-1, -1)
	for cell: Vector2i in r.cells_of_tier(MoveRange.Tier.ONE_AP):
		target = cell
		break
	_check("场上存在 1 AP 可达格", target != Vector2i(-1, -1))
	if target == Vector2i(-1, -1):
		return

	var path: Array[Vector2i] = pathfinder.find_path(actor_cell, target)
	_check("能找到通往目标格的路径", path.size() > 0)
	if path.is_empty():
		return
	var action: MoveAction = MoveCommit.build(actor, path, scenario.grid, pathfinder)
	_check("构造出移动行动", action != null)
	if action == null:
		return
	_check("提交被接受", session.submit(action))

	# 逐格推进直到单位落到目标格（移动是逐格原子步）
	for _i: int in 400:
		var state: int = session.advance()
		session.drain_events()
		if scenario.grid.get_cell_of(actor.unit_id) == target:
			break
		if state == BattleSession.State.BATTLE_OVER:
			break
	_check("单位真的走到了目标格", scenario.grid.get_cell_of(actor.unit_id) == target)
	_check("AP 按 1 AP 档扣减（%d -> %d）" % [ap_before, actor.get_ap()],
		actor.get_ap() == ApEconomy.ap_after(ap_before, ApEconomy.move_cost(path.size(), speed)))


# ---------------------------------------------------------------- 工具

func _tier_cost_ok(r: MoveRange, tier: int) -> bool:
	for cell: Vector2i in r.cells_of_tier(tier):
		var cost: ApEconomy.Cost = r.cost_of(cell)
		if cost == null:
			return false
		if tier == MoveRange.Tier.ONE_AP and (cost.consumes_all or cost.ap != 1):
			return false
		if tier == MoveRange.Tier.ALL_AP and (not cost.consumes_all or not cost.ends_turn):
			return false
	return true


func _make_scenario() -> BattleScenario:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return BattleScenario.from_json(SCENARIO_PATH, balance, registry)


func _advance_to_input(session: BattleSession) -> bool:
	for _i: int in 400:
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.WAITING_INPUT:
			return true
		if state == BattleSession.State.BATTLE_OVER:
			return false
	return false


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
