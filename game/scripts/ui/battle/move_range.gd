class_name MoveRange
extends RefCounted
## 表现层：一次移动的**可达格**与**AP 分档**（UI-04）。
##
## 算法（刻意不新增 core API）：
##   遍历棋盘每一格，问 `BattlePathfinder.steps_between(origin, cell)`：
##     -1（不可达）/ 0（自己）→ 跳过
##     步数 > 2×SPEED        → 跳过（ApEconomy.move_cost 会返回 impossible）
##     其余                  → 记下步数与代价，再用 `ApEconomy.can_purchase(ap, cost)` 过一遍
##   16×10 = 160 格，单次 < 1ms。地图若变大再做「一次 BFS 出全范围」，届时单列任务。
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
static func compute(
	pathfinder: BattlePathfinder,
	from_cell: Vector2i,
	p_speed: int,
	p_ap: int
) -> MoveRange:
	var out: MoveRange = MoveRange.new()
	out.origin = from_cell
	out.speed = p_speed
	out.ap = p_ap
	if pathfinder == null or not pathfinder.is_ready():
		return out
	var size: Vector2i = pathfinder.grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			if cell == from_cell:
				continue
			out.scanned_cells += 1
			var steps: int = pathfinder.steps_between(from_cell, cell)
			if steps <= 0:
				continue
			var cost: ApEconomy.Cost = ApEconomy.move_cost(steps, p_speed)
			if not ApEconomy.can_purchase(p_ap, cost):
				continue
			out._steps[cell] = steps
			out._costs[cell] = cost
			# 用光 AP 的两种情形：动作本身就消耗全部（ends_turn），或者 AP 只够付这一笔。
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
