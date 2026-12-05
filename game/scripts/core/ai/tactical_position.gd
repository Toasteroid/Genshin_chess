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
	var guard: float = 0.0
	var total: float = 0.0
	## 廉价启发式分（只用于挑 finalist）
	var rank: float = 0.0


static func role_of(weapon: WeaponState) -> int:
	if weapon != null and weapon.definition != null and weapon.definition.is_melee():
		return Role.MELEE
	return Role.RANGED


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


## 远程射程带价值：站在 [lo, max_range] 的外沿最高。
static func band_value(cell: Vector2i, targets: Array, grid: GridState, weapon: WeaponState,
		role: int, weights: AiWeights) -> float:
	var nearest: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null:
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		var d: int = BoardMetrics.chebyshev(cell, target_cell)
		nearest = mini(nearest, d)
	if nearest >= (1 << 30):
		return 0.0
	var reach: int = 1
	if weapon != null and weapon.definition != null:
		reach = maxi(1, weapon.definition.max_range)
	if role == Role.MELEE:
		if nearest <= reach:
			return weights.melee_reach_bonus
		return -weights.charge_pull * float(nearest - reach)
	# 远程：射程按欧氏格数（与 AttackResolver 的射程/命中衰减同一口径）
	var euclid: int = nearest
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null:
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		euclid = mini(euclid, BoardMetrics.euclidean_tiles(cell, target_cell))
	var lo: int = maxi(1, int(round(float(reach) * weights.band_low_ratio)))
	if euclid > reach:
		return -weights.too_far_penalty * float(euclid - reach)
	if euclid < lo:
		return -weights.too_close_penalty * float(lo - euclid)
	return weights.band_bonus * float(euclid - lo) / float(maxi(1, reach - lo))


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
static func evaluate(slots: Array, actor: UnitState, actor_cell: Vector2i, weapon: WeaponState,
		targets: Array, grid: GridState, cell_kind_of: Callable,
		balance: CombatBalance, weights: AiWeights) -> Array:
	var role: int = role_of(weapon)
	for raw: Variant in slots:
		var slot: Slot = raw as Slot
		slot.band = band_value(slot.cell, targets, grid, weapon, role, weights)
		slot.rank = slot.band - weights.travel_penalty * float(slot.steps)
	# 确定性排序：rank 降序 → y → x（禁止随机平局，AGENTS §3.4）
	slots.sort_custom(func(a: Slot, b: Slot) -> bool:
		if not is_equal_approx(a.rank, b.rank):
			return a.rank > b.rank
		if a.cell.y != b.cell.y:
			return a.cell.y < b.cell.y
		return a.cell.x < b.cell.x)
	# 原地必须**永远**参与评估：它是「不走」的基准，漏掉它会被误判成「没有更好位置」
	# （踩过：rank 排序后原地被 MAX_EVAL 截断，AI 直接交出 OVERWATCH/END_TURN）。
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
		slot.guard = guard_value(slot.cell, targets, grid, cell_kind_of, weights)
		slot.dpr = 0.0
		slot.target_id = -1
		if weapon != null:
			var best: float = 0.0
			for raw_target: Variant in targets:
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
				var score: float = AiTargetScorer.score_of(preview, target, weights)
				# 同分确定性：unit_id 小者优先
				if score > best or (is_equal_approx(score, best) and slot.target_id >= 0 \
						and target.unit_id < slot.target_id):
					best = score
					slot.target_id = target.unit_id
			slot.dpr = best
		var fire: float = weights.fire_bonus if slot.dpr > 0.0 else 0.0
		# 「靠近敌人」只在**这一格根本打不到人**时才算：否则会破坏射程带的「卡边缘」。
		var approach: float = 0.0
		if slot.dpr <= 0.0:
			var nearest: int = _nearest_distance(slot.cell, targets, grid)
			if nearest < (1 << 30):
				approach = -weights.approach_scale * float(nearest)
		slot.total = slot.dpr + slot.band + slot.guard + fire + approach \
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
	return out
