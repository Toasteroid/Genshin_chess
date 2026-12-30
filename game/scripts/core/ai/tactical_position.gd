class_name TacticalPosition
extends RefCounted
## 逻辑层：v2 战术站位评估器（只读，不建 Action、不改状态）。
##
## 目标函数（用户 2026-12-05 口径）：
##   总分 = 期望收益(DPR，与真正开火共用 AttackResolver.preview_volley)
##        + 站位价值（近战→贴到武器射程内；远程→把敌人卡在自己射程边缘）
##        + 防护价值（敌人打不到我 / 半掩体）
##        - 路程成本
##
## 性能纪律（对齐 MoveRange 的教训）：**一次 BFS** 出「≤SPEED 步可达格 + 路径」，
## 路径由父指针还原，不对每个格子跑 A*；再用廉价启发式取前 MAX_EVAL 个做完整预判。
##
## 门的口径：闭合门是「开一下就能过」的 0 AP 通道，规划期按可通行处理；
## 真正开门由 TacticalAi/执行层在相邻时先做（见 AiDecision.Kind.OPEN_DOOR）。

## 完整预判的候选上限。BFS 半径 = SPEED，正常单位 (SPEED 5–6) 只有 80–170 格，
## 全量预判约 3–6ms；只有 SPEED 异常大时才靠 rank 裁剪——**裁剪会漏掉侧翼射击位**，
## 所以宁可不裁（T-111 的「绕侧翼命中 92%」就是被 MAX_EVAL=40 剪掉过一次）。
const MAX_EVAL: int = 320

enum Role { MELEE, RANGED }

const _DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


## 一个候选落点。path 不含起点，正好是 MoveAction 的形态。
class Slot extends RefCounted:
	var cell: Vector2i = Vector2i(-1, -1)
	var path: Array[Vector2i] = []
	var steps: int = 0
	## 从这里能打到的最优目标（-1 = 打不到）
	var target_id: int = -1
	## AiTargetScorer 口径的期望收益分
	var dpr: float = 0.0
	var band: float = 0.0
	## 从这格能用主武器覆盖（视线+射程）的敌人数量 —— 监视价值
	var covered: int = 0
	## 到最近敌人的路线距离（0 = 没有距离场/算不到）
	var route_steps: int = 0
	var guard: float = 0.0
	var total: float = 0.0
	## 廉价启发式分（只用于挑 finalist）
	var rank: float = 0.0


## 武器对应的风格角色（兼容入口；真实站位逻辑在各 AI 风格模块里）。
static func role_of(weapon: WeaponState) -> int:
	return Role.MELEE if AiStyleRegistry.style_id_of(&"", null, weapon) == &"melee" else Role.RANGED


## 该格的站位价值：交给 AI 风格模块（远程=射程带，近战=冲脸距离，特殊单位=自己的模块）。
static func band_value(cell: Vector2i, targets: Array, grid: GridState, weapon: WeaponState,
		weights: AiWeights, style: GDScript = null) -> float:
	var module: GDScript = style
	if module == null:
		module = AiStyleRegistry.resolve(weights.style if weights != null else &"", null, weapon)
	if module == null:
		return 0.0
	return module.band_value(cell, targets, grid, weapon, weights)


## ≤max_steps 步内可达的格子（含起点，起点 steps=0、path 为空）。
static func gather(actor: UnitState, actor_cell: Vector2i, pathfinder: BattlePathfinder,
		grid: GridState, max_steps: int) -> Array:
	var out: Array = []
	if grid == null or pathfinder == null or not pathfinder.is_ready():
		return out
	if max_steps < 0 or actor_cell.x < 0 or not grid.is_inside(actor_cell):
		return out
	var flying: bool = actor != null and actor.is_flying()
	var start: Slot = Slot.new()
	start.cell = actor_cell
	start.steps = 0
	out.append(start)
	var visited: Dictionary = {actor_cell: start}
	var frontier: Array[Vector2i] = [actor_cell]
	var head: int = 0
	while head < frontier.size():
		var cell: Vector2i = frontier[head]
		head += 1
		var steps: int = (visited[cell] as Slot).steps
		if steps >= max_steps:
			continue
		for dir: Vector2i in _DIRS:
			var next: Vector2i = cell + dir
			if visited.has(next) or not grid.is_inside(next):
				continue
			if not _walkable(next, grid, pathfinder, flying):
				continue
			if dir.x != 0 and dir.y != 0:
				# 与 AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES 一致：两条正交边也要能走
				if not _walkable(Vector2i(cell.x + dir.x, cell.y), grid, pathfinder, flying) \
						or not _walkable(Vector2i(cell.x, cell.y + dir.y), grid, pathfinder, flying):
					continue
			var parent: Slot = visited[cell]
			var slot: Slot = Slot.new()
			slot.cell = next
			slot.steps = steps + 1
			slot.path = parent.path.duplicate()
			slot.path.append(next)
			visited[next] = slot
			# 飞行单位「穿人不穿墙」：可以穿过被占格继续扩散，但不能落在被占格上。
			# MoveRange 对飞行单位只忽略地形、仍排除任何占用格（ignore_units 分支的
			# get_occupant(cell) >= 0 → continue）—— 这里若把被占格也当落点，AI 会选中它，
			# 点击时 MoveRange.is_reachable 为假 → 决策翻译失败（vol5 全流程 round 36 的真实阻塞）。
			var dest_blocked: bool = flying and next != actor_cell and grid.get_occupant(next) >= 0
			if not dest_blocked:
				out.append(slot)
			frontier.append(next)
	return out


## 该格能不能踩（门按可通行算）。
static func _walkable(cell: Vector2i, grid: GridState, pathfinder: BattlePathfinder,
		flying: bool) -> bool:
	if not grid.is_inside(cell):
		return false
	if grid.is_door(cell):
		# 闭合门=可开=可过；门格上有单位时照样挡住（除非飞行）
		return flying or grid.get_occupant(cell) < 0
	if pathfinder.is_terrain_solid(cell):
		return false
	if flying:
		return true
	return grid.get_occupant(cell) < 0


## 防护价值：每个能打到我的敌人扣暴露分；半掩体补回；挡视线的敌人给奖励。
static func guard_value(cell: Vector2i, enemies: Array, grid: GridState,
		cell_kind_of: Callable, weights: AiWeights) -> float:
	var total: float = 0.0
	for raw: Variant in enemies:
		var enemy: UnitState = raw as UnitState
		if enemy == null:
			continue
		var enemy_cell: Vector2i = grid.get_cell_of(enemy.unit_id)
		if enemy_cell.x < 0:
			continue
		# 只把威胁半径内的敌人算作「会打到我」：否则 AI 会对着远处敌人过度躲藏（变消极）
		if BoardMetrics.chebyshev(cell, enemy_cell) > weights.threat_radius:
			continue
		if not CombatTargeting.can_be_targeted(enemy_cell, cell, cell_kind_of):
			total += weights.unseen_bonus
			continue
		total -= weights.exposure_penalty
		var kind: int = CombatTargeting.best_cover_kind(enemy_cell, cell, cell_kind_of)
		if kind == CellKind.Type.PASSABLE_COVER:
			total += weights.cover_scale * 0.5
		elif kind == CellKind.Type.IMPASSABLE_COVER:
			total += weights.cover_scale
	return total


## 评估：先廉价排序取 finalist，再对 finalist 做完整预判。
## 返回按 total 降序的候选（起点若入选，会带 path=[]）。
## targets 同时当作「威肋源」：AI 的敌我划分由调用方决定（AiDriver 传的 targets 就是全部敌人）。
static func evaluate(slots: Array, ctx: AiEvalContext) -> Array:
	if ctx == null or ctx.weights == null:
		return []
	var actor: UnitState = ctx.actor
	var actor_cell: Vector2i = ctx.actor_cell
	var weapon: WeaponState = ctx.weapon
	var targets: Array = ctx.targets
	var grid: GridState = ctx.grid
	var cell_kind_of: Callable = ctx.cell_kind_of
	var balance: CombatBalance = ctx.balance
	var weights: AiWeights = ctx.weights
	var danger: AiDangerMap = ctx.danger
	var intent_mult: Dictionary = ctx.intent_mult
	var m_band: float = float(intent_mult.get("band", 1.0))
	var m_guard: float = float(intent_mult.get("guard", 1.0))
	var m_approach: float = float(intent_mult.get("approach", 1.0))
	var m_overwatch: float = float(intent_mult.get("overwatch", 1.0))
	var m_fire: float = float(intent_mult.get("fire", 1.0))
	var module: GDScript = ctx.resolved_style()
	# 「盲区」判定：这一回合**任何可达格都打不到人**（典型：被关在屋子里）。
	# 只有在这种局面下才把距离换成路线距离 —— 有视线时射程带/站位口径保持原样，
	# 不会因为「绕墙更远」把正常交火节奏改慢。
	var blind: bool = false
	for raw: Variant in slots:
		var probe: Slot = raw as Slot
		if not engaging_targets(probe.cell, targets, weapon, grid, cell_kind_of).is_empty():
			blind = false
			break
		blind = true
	for raw: Variant in slots:
		var slot: Slot = raw as Slot
		slot.route_steps = ctx.route_distance(slot.cell)
		# 射程带只在「这一格真的打得到」时才有意义：隔着墙算出来的带值会把 AI
		# 骗到离敌人最近的墙角去（用户 2026-12-05 报的「先在屋里绕一圈」）。
		# 常规局面（有视线）：**完全按原来的口径**算 band，一秒都不改交火节奏。
		# 盲区（整个回合谁都打不到）：远程的射程带没有意义 -> 0，交给 approach 的路线距离；
		# 近战仍然要冲，只是改用路线距离（隔着墙也要朝门走）。
		if blind and module.band_uses_los():
			slot.band = 0.0
		elif blind:
			# 有路线场但不可达(-1)不得退回直线距离（否则朝墙角冲）；无场时才允许样式内兜底。
			slot.band = 0.0 if ctx.field != null and slot.route_steps < 0 else module.band_value(
				slot.cell, targets, grid, weapon, weights, maxi(slot.route_steps, 0))
		else:
			slot.band = module.band_value(slot.cell, targets, grid, weapon, weights)
		slot.rank = slot.band - weights.travel_penalty * float(slot.steps)
	# 确定性排序：rank 降序 → y → x（禁止随机平局，AGENTS §3.4）
	slots.sort_custom(func(a: Slot, b: Slot) -> bool:
		if not is_equal_approx(a.rank, b.rank):
			return a.rank > b.rank
		if a.cell.y != b.cell.y:
			return a.cell.y < b.cell.y
		return a.cell.x < b.cell.x)
	# 原地必须**永远**参与评估：它是「不走」的基准，漏掉它会被误判成「没有更好位置」
	# 编队集火：全队共用一个「本回合打谁」的目标（确定性纯函数）
	var focus: AiSquadPlanner.Assignment = AiSquadPlanner.focus_target(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance)
	var finalists: Array = []
	var stay: Slot = null
	for raw: Variant in slots:
		var slot: Slot = raw as Slot
		if slot.steps == 0:
			stay = slot
			break
	if stay != null:
		finalists.append(stay)
	for raw: Variant in slots:
		var slot: Slot = raw as Slot
		if slot.steps == 0:
			continue
		if finalists.size() > MAX_EVAL:
			break
		finalists.append(slot)
	for raw: Variant in finalists:
		var slot: Slot = raw as Slot
		# 有威胁图就查表（带上敌人射程，且一次算好）；没有就退回逐格判定（老行为，测试用）
		slot.guard = (danger.value_at(slot.cell) if danger != null
			else guard_value(slot.cell, targets, grid, cell_kind_of, weights)) * m_guard
		slot.dpr = 0.0
		slot.target_id = -1
		if weapon != null:
			var best: float = 0.0
			var covered_count: int = 0
			# 先按射程粗筛：preview_volley 是完整弹道链（视线/掩体/命中，单次约 2ms），
			# 而「格子×目标」里绝大多数根本不在射程内。真机实测 213 次预判 0 次在射程内，
			# 全在白白计算 —— 这就是「敌人一行动就卡一下」的主因。
			for raw_target: Variant in _cheap_reachable_targets(slot.cell, targets, weapon, grid):
				var target: UnitState = raw_target as UnitState
				if target == null or not target.can_be_targeted():
					continue
				var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
				if target_cell.x < 0:
					continue
				var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
					actor, target, weapon, slot.cell, target_cell,
					target.is_on_overwatch(), cell_kind_of, balance)
				if not preview.legal:
					continue
				covered_count += 1
				var score: float = AiTargetScorer.score_of(preview, target, weights)
				# 集火目标加分 + 风格模块的目标偏好（特殊单位可以从这里改目标观）
				score += AiSquadPlanner.target_bonus(target.unit_id, focus, weights)
				if module != null:
					score += module.target_bonus(preview, target, weights)
				# 同分确定性：unit_id 小者优先
				if score > best or (is_equal_approx(score, best) and slot.target_id >= 0
						and target.unit_id < slot.target_id):
					best = score
					slot.target_id = target.unit_id
			slot.dpr = best
			slot.covered = covered_count
		var fire: float = (weights.fire_bonus if slot.dpr > 0.0 else 0.0) * m_fire
		# 监视价值：这一格能盯住的敌人越多，落地监视越划算（反应射击也进站位分）
		var overwatch: float = weights.overwatch_cover_bonus * float(slot.covered) * m_overwatch
		# 「靠近敌人」只在**这一格根本打不到人**时才算：否则会破坏射程带的「卡边缘」。
		# 距离用路线距离（屋里的梯度指向门，而不是指向最近的墙）。
		var approach: float = 0.0
		if slot.dpr <= 0.0:
			# 盲区有场时只信路线距离（不可达 -1 当 0，不退回直线）；无场/非盲区沿用直线口径。
			var nearest: int = maxi(slot.route_steps, 0) if (blind and ctx.field != null) \
				else _nearest_distance(slot.cell, targets, grid)
			if nearest > 0 and nearest < (1 << 30):
				approach = -weights.approach_scale * float(nearest) * m_approach
		var spacing: float = spacing_value(slot.cell, ctx.allies, actor, grid, weights)
		slot.total = slot.dpr + slot.band * m_band + slot.guard + fire + overwatch + approach + spacing \
			- weights.travel_penalty * float(slot.steps)
	finalists.sort_custom(func(a: Slot, b: Slot) -> bool:
		if not is_equal_approx(a.total, b.total):
			return a.total > b.total
		if a.steps != b.steps:
			return a.steps < b.steps
		if a.cell.y != b.cell.y:
			return a.cell.y < b.cell.y
		return a.cell.x < b.cell.x)
	return finalists

## 特殊风格：与最近友军的距离惩罚（ally_spacing_radius<=0 时关闭，既有 AI 配置全为 0 → 0 分）。
static func spacing_value(cell: Vector2i, allies: Array, actor: UnitState, grid: GridState,
		weights: AiWeights) -> float:
	if weights == null or weights.ally_spacing_radius <= 0 or weights.ally_spacing_penalty <= 0.0:
		return 0.0
	if allies.is_empty() or grid == null:
		return 0.0
	var nearest: int = 1 << 30
	for raw: Variant in allies:
		var ally: UnitState = raw as UnitState
		if ally == null or ally == actor or not ally.is_active():
			continue
		var ally_cell: Vector2i = grid.get_cell_of(ally.unit_id)
		if ally_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, ally_cell))
	if nearest >= (1 << 30):
		return 0.0
	if nearest <= weights.ally_spacing_radius:
		return 0.0
	return -weights.ally_spacing_penalty * float(nearest - weights.ally_spacing_radius)


## 廉价粗筛：只保留「在武器射程内」的目标（不做视线/掩体/命中）。
## 只用来避免为「射程外」的目标跑完整弹道预判；真正的合法性仍由 preview_volley 判。
static func _cheap_reachable_targets(cell: Vector2i, targets: Array, weapon: WeaponState,
		grid: GridState) -> Array:
	var out: Array = []
	if grid == null:
		return out
	var reach: int = 1 << 30
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.can_be_targeted():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		if BoardMetrics.euclidean_tiles(cell, target_cell) > reach:
			continue
		out.append(target)
	return out


## 从某格「真的打得到」的目标（视线通 + 在武器射程内）。
## 站位打分用它把「隔着墙的敌人」排除在射程带之外 —— 隔离墙后没有射程带可言。
static func engaging_targets(cell: Vector2i, targets: Array, weapon: WeaponState,
		grid: GridState, cell_kind_of: Callable) -> Array:
	var out: Array = []
	if grid == null:
		return out
	var reach: int = 1 << 30
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.can_be_targeted():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		if BoardMetrics.euclidean_tiles(cell, target_cell) > reach:
			continue
		if not CombatTargeting.can_be_targeted(target_cell, cell, cell_kind_of):
			continue
		out.append(target)
	return out


## 到最近目标（威胁源）的切比雪夫距离；没有目标返回 1<<30。
static func _nearest_distance(cell: Vector2i, targets: Array, grid: GridState) -> int:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null:
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		nearest = mini(nearest, BoardMetrics.chebyshev(cell, target_cell))
	return nearest


## 找到「原地」那个 slot（gather 的第一个）。
static func stay_slot(evaluated: Array, actor_cell: Vector2i) -> Slot:
	for raw: Variant in evaluated:
		var slot: Slot = raw as Slot
		if slot.cell == actor_cell:
			return slot
	return null


## 路径上第一扇「还没开」的门（没有返回 (-1,-1)）。
static func first_closed_door_on_path(path: Array[Vector2i], grid: GridState) -> Vector2i:
	for cell: Vector2i in path:
		if grid.is_door(cell) and not grid.is_door_open(cell):
			return cell
	return Vector2i(-1, -1)


## 把路径截到「第一扇闭合门之前」：门由执行层单独开，不能一步跨过去。
static func clip_before_closed_door(path: Array[Vector2i], grid: GridState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in path:
		if grid.is_door(cell) and not grid.is_door_open(cell):
			break
		out.append(cell)
	# 截断后的落点必须是**可落脚**的格：飞行单位的 gather 路径可以穿过被占格（穿人不穿墙），
	# 若截断点正好落在被占格上，点它会被 MoveRange 排除占用格 → 决策翻译失败（vol5 全流程 round 106）。
	# 从末尾把占用的格剪掉（不能落在别人头上）。
	while not out.is_empty() and grid.get_occupant(out[out.size() - 1]) >= 0:
		out.pop_back()
	return out
