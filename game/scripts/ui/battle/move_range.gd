class_name MoveRange
extends RefCounted
## 表现层：一次移动的**可达格**与**AP 分档**（UI-04）。
##
## 算法（T-222 起，2026-11-24）：**从起点做一次 8 邻域 BFS**。
##   半径 = SPEED × 2（ApEconomy.move_cost 的冲刺上限；再远一定是 impossible），
##   每个格子只访问一次，复杂度 O(范围内格数)。
##
##   为什么改：旧实现是「遍历全图，每格问一次 steps_between」，即每格一次 A*。
##   16×10 = 160 格时 0.6ms 无所谓；150×250 = 37,500 格时实测 **977ms/次**，
##   每次选人都会冻屏一秒（BIGMAP_REPORT.md）。BFS 在同样地图上 1.36ms。
##
##   邻接规则必须与 `BattlePathfinder`（AStarGrid2D，ONLY_IF_NO_OBSTACLES）一致：
##     ① 目标格不能是 solid（地形不可走 / 被单位占着）—— 走 `pathfinder.solid()` 同一套判定；
##     ② 对角移动要求两条正交边都可走；
##     ③ 起点视为可站（单位站的那格），与 `find_path()` 临时解除起点的做法一致。
##
## AP 分档完全由 `ApEconomy.move_cost()` 决定，UI 里**不许**写死 1/2（R-27）。
##
## **颜色语义（2026-11-21 用户确认，对齐 XCOM）**：颜色回答的是「这一步会不会把我的 AP 用光」，
## 而不是「这一步会不会结束回合」——这两件事并不等价：
##   · 步数 ≤ SPEED 且 AP ≥ 2：收 1 AP、不结束回合 → 还剩 AP → **蓝**（ONE_AP）
##   · 步数 ≤ SPEED 但 AP = 1：收 1 AP、不结束回合，**但 AP 会归零** → **黄/橙**（ALL_AP）
##   · SPEED < 步数 ≤ 2×SPEED：收全部 AP 且结束回合 → **黄/橙**（ALL_AP）
## 所以 `Tier.ALL_AP` 的名字读作「把 AP 用光」，不要读成「结束回合」。
##
## 不做：不改棋盘、不移动单位、不扣 AP（扣费只能走 UnitState.spend_ap，A-17）。

enum Tier { UNREACHABLE, ONE_AP, ALL_AP }

var origin: Vector2i = Vector2i(-1, -1)
var speed: int = 0
var ap: int = 0
## 扫描了多少格（诊断用，不参与逻辑）
var scanned_cells: int = 0

var _steps: Dictionary = {}   # Vector2i -> int
var _costs: Dictionary = {}   # Vector2i -> ApEconomy.Cost
var _tiers: Dictionary = {}   # Vector2i -> Tier


## 算一次移动范围。pathfinder 未就绪时返回空范围（不抛异常）。
## `scanned_cells` 语义（T-222 起）：BFS **访问过的格数（含起点）**，只作诊断。
## pass_side >= 0：同阵营单位（友军）可穿过、不可停留（用户 2026-12-30 第 2 轮 bug 7）；
## 与 BattlePathfinder.find_path(..., pass_side) 走同一个固体公式（单一真相）。
static func compute(
	pathfinder: BattlePathfinder,
	from_cell: Vector2i,
	p_speed: int,
	p_ap: int,
	ignore_units: bool = false,
	grid: GridState = null,
	pass_side: int = -1
) -> MoveRange:
	var out: MoveRange = MoveRange.new()
	out.origin = from_cell
	out.speed = p_speed
	out.ap = p_ap
	if pathfinder == null or not pathfinder.is_ready():
		return out
	# 先把固体刷到最新（GridState 脏格 + 占用单位状态：死亡/倒地/撤离/心控），与 A* 同一真相
	pathfinder.refresh()
	var size: Vector2i = pathfinder.grid_size()
	if from_cell.x < 0 or from_cell.y < 0 or from_cell.x >= size.x or from_cell.y >= size.y:
		return out
	# 半径封顶：超过 2×SPEED 的代价是 impossible（ApEconomy.move_cost），没必要继续扩散
	var max_steps: int = maxi(1, p_speed) * 2
	var visited: Dictionary = {from_cell: 0}
	out.scanned_cells = 1
	var frontier: Array[Vector2i] = [from_cell]
	var head: int = 0
	const DIRS: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	while head < frontier.size():
		var cell: Vector2i = frontier[head]
		head += 1
		var steps: int = int(visited[cell])
		if steps >= max_steps:
			continue
		for dir: Vector2i in DIRS:
			var next: Vector2i = cell + dir
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
				continue
			if visited.has(next):
				continue
			var blocked: bool = pathfinder.solid_for(next, pass_side, ignore_units)
			if blocked:
				continue
			if dir.x != 0 and dir.y != 0:
				# 与 AStar 的 ONLY_IF_NO_OBSTACLES 一致：两侧正交格都要能走
				var side_x: Vector2i = Vector2i(cell.x + dir.x, cell.y)
				var side_y: Vector2i = Vector2i(cell.x, cell.y + dir.y)
				if pathfinder.solid_for(side_x, pass_side, ignore_units) \
						or pathfinder.solid_for(side_y, pass_side, ignore_units):
					continue
			visited[next] = steps + 1
			out.scanned_cells += 1
			frontier.append(next)
	for cell: Vector2i in visited.keys():
		if cell == from_cell:
			continue
		var steps: int = int(visited[cell])
		if steps <= 0:
			continue
		# 着陆点必须是「没人站的格」：倒地/死亡单位不阻挡**通行**（R-16，BFS 已经过它继续走），
		# 但「点在站了单位（哪怕已死）的格上」在点击语义里永远不是移动（ClickRouter：活人=选中/瞄准，
		# 死者=CLEAR），所以可达集合不能把这种格列为落点。
		# （2026-12-31 vol5 全流程：AI 计划落到尸体格 (125,35) → 真实点击被判 CLEAR → 选中被清空 → move_range=null → 卡死）
		if grid != null and grid.get_occupant(cell) >= 0:
			continue
		var cost: ApEconomy.Cost = ApEconomy.move_cost(steps, p_speed)
		if not ApEconomy.can_purchase(p_ap, cost):
			continue
		out._steps[cell] = steps
		out._costs[cell] = cost
		var drains_all_ap: bool = cost.ends_turn or (cost.ap > 0 and cost.ap >= p_ap)
		out._tiers[cell] = Tier.ALL_AP if drains_all_ap else Tier.ONE_AP
	return out

# ---------------------------------------------------------------- 查询

func is_reachable(cell: Vector2i) -> bool:
	return _tiers.has(cell)


## 该格属于哪一档；不可达返回 Tier.UNREACHABLE。
func tier_of(cell: Vector2i) -> int:
	return _tiers.get(cell, Tier.UNREACHABLE)


## 走到该格需要几步（不可达返回 -1）。
func steps_of(cell: Vector2i) -> int:
	return _steps.get(cell, -1)


## 走到该格的 AP 代价对象（不可达返回 null）。
func cost_of(cell: Vector2i) -> ApEconomy.Cost:
	return _costs.get(cell, null)


## 全部可达格（顺序不保证，调用方需要请自己排序）。
func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _steps.keys():
		out.append(cell)
	return out


func cells_of_tier(tier: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _tiers.keys():
		if _tiers[cell] == tier:
			out.append(cell)
	return out


func count() -> int:
	return _tiers.size()
