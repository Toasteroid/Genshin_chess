class_name AiMovePlanner
extends RefCounted
## 逻辑层：给「移动到哪里」打分。
##
## 输入都是只读状态（GridState / UnitState / BattlePathfinder / CombatTargeting），
## 输出一个落点方案，不修改任何东西。
##
## 落点分数由三部分组成：
##   + 从那里能不能开火（move_fire_bonus）        —— 决定 AI 是否愿意为了射击而移动
##   + 掩体与「打不到我」的保护                   —— 用 CombatTargeting 的既有口径算，不另写一套
##   − 与最近敌人的距离（approach_scale）         —— 保证 AI 会主动压上，战斗不会僵持
##   − 路过的格数（travel_penalty）               —— 省 AP


class Option extends RefCounted:
	var dest: Vector2i = Vector2i(-1, -1)
	var path: Array[Vector2i] = []
	var score: float = 0.0
	var can_fire: bool = false


## 在 max_steps（切比雪夫）以内找最优落点。
## 返回值一定优于「原地不动」；没有更好的选择时返回 null（AI 就不该走动）。
##
## `ap` 用来过滤「付不起」的落点 —— 必须按**实际路径步数**算代价，不能用切比雪夫距离：
## 绕墙时真实步数会大于切比雪夫半径，代价可能落进「冲刺档」，而冲刺要求满 AP（R-44）。
## 传 <= 0 表示不过滤（保持既有调用方行为）。
static func best_option(
	actor: UnitState,
	actor_cell: Vector2i,
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights,
	max_steps: int,
	ap: int = -1
) -> Option:
	if max_steps <= 0 or pathfinder == null or not pathfinder.is_ready():
		return null

	var stay: Option = score_cell(actor, actor_cell, [], pathfinder, weapon, targets,
		grid, cell_kind_of, balance, weights)

	var best: Option = null
	for dy: int in range(-max_steps, max_steps + 1):
		for dx: int in range(-max_steps, max_steps + 1):
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = actor_cell + Vector2i(dx, dy)
			if pathfinder.is_cell_solid(cell):
				continue
			var path: Array[Vector2i] = pathfinder.find_path(actor_cell, cell)
			if path.is_empty():
				continue
			# 按真实步数判断付不付得起（冲刺要求满 AP，R-44）；
			# 否则 AI 会反复规划一个必被拒绝的落点，实测会死循环。
			if ap > 0:
				var patrol_speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
				if not ApEconomy.can_purchase(ap, ApEconomy.move_cost(path.size(), patrol_speed)):
					continue
			var option: Option = score_cell(actor, cell, path, pathfinder, weapon, targets,
				grid, cell_kind_of, balance, weights)
			if best == null or option.score > best.score:
				best = option

	if best == null or best.score <= stay.score + 0.0001:
		return null
	return best


## T-111：一个「先移动、再从那里开火」的组合方案。
## 与 `Option` 的区别：`Option.score` 是**位置分**（能不能打 + 掩体 + 距离 + 路程），
## 而本类的 `score` 是**从该格开火的实际期望分**（与 `AiTargetScorer` 同一条结算链，
## 已经扣掉路程成本），所以可以直接和「原地开火」的分数比大小。
class FiringSpot extends RefCounted:
	var dest: Vector2i = Vector2i(-1, -1)
	var path: Array[Vector2i] = []
	var target: UnitState = null
	var preview: AttackResolver.VolleyPreview = null
	## 扣过 travel_penalty 的净分（决策用这个）
	var score: float = 0.0
	## 未扣路程的原始期望分（调试/报告用）
	var raw_score: float = 0.0
	## 这次移动要花的 AP（用于确认「走完还打得动」）
	var ap_cost: int = 0


## T-111：在 max_steps（切比雪夫）内找「移动后开火期望最高」的落点（不含原地）。
## 找不到（没有可及落点、或所有落点都开不了火）时返回 null。
static func best_firing_spot(
	actor: UnitState,
	actor_cell: Vector2i,
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights,
	max_steps: int,
	ap: int
) -> FiringSpot:
	if max_steps <= 0 or pathfinder == null or not pathfinder.is_ready():
		return null
	if weapon == null or ap <= 0:
		return null
	var best: FiringSpot = null
	for dy: int in range(-max_steps, max_steps + 1):
		for dx: int in range(-max_steps, max_steps + 1):
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = actor_cell + Vector2i(dx, dy)
			if pathfinder.is_cell_solid(cell):
				continue
			var path: Array[Vector2i] = pathfinder.find_path(actor_cell, cell)
			if path.is_empty():
				continue
			var patrol_speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
			var cost: ApEconomy.Cost = ApEconomy.move_cost(path.size(), patrol_speed)
			if not ApEconomy.can_purchase(ap, cost):
				continue
			# 走完还得有 AP 开火（主武器开火至少要 1 AP），否则这趟白走
			if ap - cost.ap < 1:
				continue
			var candidate: AiTargetScorer.Candidate = AiTargetScorer.best(
				actor, cell, weapon, targets, grid, cell_kind_of, balance, weights)
			if candidate == null:
				continue
			var net: float = candidate.score - weights.travel_penalty * float(path.size())
			if best == null or net > best.score:
				var spot: FiringSpot = FiringSpot.new()
				spot.dest = cell
				spot.path = path
				spot.target = candidate.target
				spot.preview = candidate.preview
				spot.raw_score = candidate.score
				spot.score = net
				spot.ap_cost = cost.ap
				best = spot
	return best


## 给单个格子打分（path 为空表示「原地」）。
static func score_cell(
	actor: UnitState,
	cell: Vector2i,
	path: Array[Vector2i],
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> Option:
	var option: Option = Option.new()
	option.dest = cell
	option.path = path

	var can_fire: bool = false
	if weapon != null and pathfinder.is_reachable(cell, cell):
		can_fire = not AiTargetScorer.rank(actor, cell, weapon, targets, grid,
			cell_kind_of, balance, weights).is_empty()
	option.can_fire = can_fire
	if can_fire:
		option.score += weights.move_fire_bonus

	var nearest: int = 1 << 30
	for target: UnitState in targets:
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, target_cell))
		# 「打不到我」= 敌人从自己那格看过来无法选中我（挡视线 / 有全身掩体未探身）
		if not CombatTargeting.can_be_targeted(target_cell, cell, cell_kind_of):
			option.score += weights.safe_from_enemy
		else:
			var cover: float = CombatTargeting.cover_bonus(
				target_cell, cell, cell_kind_of, false,
				balance.cover_full, balance.cover_half
			)
			option.score += weights.cover_scale * cover

	if nearest < (1 << 30):
		option.score -= weights.approach_scale * float(nearest)
	option.score -= weights.travel_penalty * float(path.size())
	return option
