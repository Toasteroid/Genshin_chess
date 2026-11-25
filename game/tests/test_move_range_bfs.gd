extends SceneTree
## T-222 等价性守卫：`MoveRange` 的**新实现**（一次 BFS）必须与**旧实现**（每格一次 A*）
## 在可达格集合、步数、AP 分档上**逐格完全一致**。
##
## 旧实现作为「参照」写在测试里（oracle），不留在生产代码里。
## 为什么必须逐格对：玩家看到的蓝/黄格子与「能不能走」全靠它，差一格就是可见 bug。
const SEEDS: Array[int] = [1, 7, 20261122, 20261124, 99991]
const SIZES: Array[Vector2i] = [Vector2i(16, 10), Vector2i(50, 80)]
const SPEEDS: Array[int] = [3, 4, 5]
const APS: Array[int] = [0, 1, 2, 3]

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== T-222 MoveRange 等价性（新 BFS vs 旧逐格 A*）===")
	_balance = CombatBalance.load_from()
	for size: Vector2i in SIZES:
		for seed_value: int in SEEDS:
			_check_map(size, seed_value)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_map(size: Vector2i, seed_value: int) -> void:
	var grid: GridState = _make_grid(size, seed_value)
	var pathfinder: BattlePathfinder = BattlePathfinder.new()
	pathfinder.setup(grid, Callable(grid, "is_blocked_for_move"))
	var rng: DeterministicRng = DeterministicRng.new(seed_value * 31 + 7)
	var origins: Array[Vector2i] = [
		Vector2i(size.x / 2, size.y / 2),
		Vector2i(0, 0),
		Vector2i(size.x - 1, size.y - 1),
	]
	for origin: Vector2i in origins:
		for speed: int in SPEEDS:
			for ap: int in APS:
				var fresh: MoveRange = MoveRange.compute(pathfinder, origin, speed, ap)
				var legacy: MoveRange = _legacy_compute(pathfinder, origin, speed, ap)
				_compare("%d×%d seed=%d origin=%s speed=%d ap=%d" % [
					size.x, size.y, seed_value, str(origin), speed, ap], fresh, legacy)


func _compare(label: String, fresh: MoveRange, legacy: MoveRange) -> void:
	var fresh_cells: Array[Vector2i] = fresh.cells()
	var legacy_cells: Array[Vector2i] = legacy.cells()
	var fresh_set: Dictionary = {}
	for cell: Vector2i in fresh_cells:
		fresh_set[cell] = true
	var legacy_set: Dictionary = {}
	for cell: Vector2i in legacy_cells:
		legacy_set[cell] = true
	var missing: Array[String] = []
	for cell: Vector2i in legacy_cells:
		if not fresh_set.has(cell):
			missing.append(str(cell))
	var extra: Array[String] = []
	for cell: Vector2i in fresh_cells:
		if not legacy_set.has(cell):
			extra.append(str(cell))
	_check("%s：可达格数量一致（新 %d / 旧 %d）" % [label, fresh_cells.size(), legacy_cells.size()],
		fresh_cells.size() == legacy_cells.size())
	_check("%s：集合完全一致（缺 %d / 多 %d）" % [label, missing.size(), extra.size()],
		missing.is_empty() and extra.is_empty())
	var diff_tier: int = 0
	var diff_steps: int = 0
	for cell: Vector2i in legacy_cells:
		if fresh.tier_of(cell) != legacy.tier_of(cell):
			diff_tier += 1
		if fresh.steps_of(cell) != legacy.steps_of(cell):
			diff_steps += 1
	_check("%s：分档一致（差 %d 格）" % [label, diff_tier], diff_tier == 0)
	_check("%s：步数一致（差 %d 格）" % [label, diff_steps], diff_steps == 0)


## 旧实现（oracle）：与改造前的 `MoveRange.compute` 逐字等价。
func _legacy_compute(pathfinder: BattlePathfinder, from_cell: Vector2i, p_speed: int, p_ap: int) -> MoveRange:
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
			var drains_all_ap: bool = cost.ends_turn or (cost.ap > 0 and cost.ap >= p_ap)
			out._tiers[cell] = MoveRange.Tier.ALL_AP if drains_all_ap else MoveRange.Tier.ONE_AP
	return out


func _make_grid(size: Vector2i, seed_value: int) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	var rng: DeterministicRng = DeterministicRng.new(seed_value)
	var total: int = size.x * size.y
	for i: int in int(total * 0.10):
		grid.set_cell_kind(Vector2i(rng.roll_int(0, size.x - 1), rng.roll_int(0, size.y - 1)), CellKind.Type.PASSABLE_COVER)
	for i: int in int(total * 0.02):
		grid.set_cell_kind(Vector2i(rng.roll_int(0, size.x - 1), rng.roll_int(0, size.y - 1)), CellKind.Type.IMPASSABLE_COVER)
	return grid


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
