class_name AiBrain
extends RefCounted
## 逻辑层：AI 的行为优先级（v1 简单规则版，用户已确认「先跑起来，后面再递进」）。
##
## 决策顺序（先简单后复杂，任何一条命中就返回）：
##   1. 能开火          -> 打期望收益最高的目标（AiTargetScorer）
##   2. 弹匣打空        -> 换弹（1 AP，不结束回合）
##   3. 打不到          -> 移动到评分更高的落点（AiMovePlanner；不如原地就不动）
##   4. 无事可做        -> 有弹药就开监视，否则结束回合
##
## 本类不修改任何状态、不创建 BattleAction：它只产出 AiDecision（纯值对象）。
## 把决策变成行动、把行动交给 session.submit() 是 AiDriver 的事。

const MIN_AP_TO_ACT: int = 1


static func decide(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	pathfinder: BattlePathfinder,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> AiDecision:
	if actor == null or not actor.is_active() or actor_cell.x < 0:
		return AiDecision.make(AiDecision.Kind.END_TURN, "inactive")
	if actor.get_ap() < MIN_AP_TO_ACT:
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_ap")

	var decision: AiDecision = _decide_attack(actor, actor_cell, weapon, targets, grid,
		cell_kind_of, balance, weights)
	if decision != null:
		return decision

	decision = _decide_reload(actor, weapon)
	if decision != null:
		return decision

	decision = _decide_move(actor, actor_cell, pathfinder, weapon, targets, grid,
		cell_kind_of, balance, weights)
	if decision != null:
		return decision

	decision = _decide_overwatch(actor, weapon)
	if decision != null:
		return decision

	return AiDecision.make(AiDecision.Kind.END_TURN, "nothing_to_do")


# ---------------------------------------------------------------- 1. 开火

static func _decide_attack(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> AiDecision:
	if weapon == null:
		return null
	var candidate: AiTargetScorer.Candidate = AiTargetScorer.best(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights
	)
	if candidate == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "best_target")
	decision.target_unit_id = candidate.target.unit_id
	decision.score = candidate.score
	return decision


# ---------------------------------------------------------------- 2. 换弹

static func _decide_reload(actor: UnitState, weapon: WeaponState) -> AiDecision:
	if weapon == null or weapon.definition == null:
		return null
	if not weapon.needs_reload() or weapon.has_infinite_ammo():
		return null
	if weapon.available_shots() > 0:
		# 还有子弹就先打，不急着换弹
		return null
	if actor.get_ap() < ApEconomy.reload_cost().ap:
		return null
	return AiDecision.make(AiDecision.Kind.RELOAD, "empty_magazine")


# ---------------------------------------------------------------- 3. 移动

static func _decide_move(
	actor: UnitState,
	actor_cell: Vector2i,
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> AiDecision:
	# v1 只做「1 AP 以内」的移动：<= SPEED 格，收 1 AP 且不结束回合，
	# 这样走完还能在同一回合开火。/ 超过 SPEED 要收全部 AP 并结束回合，留给后续版本。
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	# 最后那个 actor.get_ap() 很关键：planner 按**真实路径步数**过滤付不起的落点（R-44）。
	# 绕墙时真实步数可能大于切比雪夫半径 -> 代价落进冲刺档 -> AP<2 时会被 MoveAction 拒绝，
	# 而 AI 每轮又重规划同一个落点 —— 不传 AP 就会打成死循环（第 1 回合 4000 步不结束）。
	var option: AiMovePlanner.Option = AiMovePlanner.best_option(
		actor, actor_cell, pathfinder, weapon, targets, grid,
		cell_kind_of, balance, weights, speed, actor.get_ap()
	)
	if option == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "better_position")
	decision.dest_cell = option.dest
	decision.path = option.path
	decision.score = option.score
	return decision


# ---------------------------------------------------------------- 4. 监视

static func _decide_overwatch(actor: UnitState, weapon: WeaponState) -> AiDecision:
	if weapon == null or weapon.definition == null:
		return null
	if weapon.definition.is_melee():
		return null
	if not weapon.can_fire():
		return null
	if not ApEconomy.can_purchase(actor.get_ap(), ApEconomy.all_remaining()):
		return null
	return AiDecision.make(AiDecision.Kind.OVERWATCH, "hold_position")
