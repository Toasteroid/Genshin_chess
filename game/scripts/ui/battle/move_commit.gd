class_name MoveCommit
extends RefCounted
## 表现层：把「玩家点了某个可达格」变成一条**可提交**的 MoveAction（UI-04）。
##
## 三条红线（R-27 / R-38 / AGENTS §3.4）：
##   1. AP 代价必须来自 `ApEconomy.move_cost()` —— UI 里不许写死 1/2；
##   2. 扣费只能由状态所有者完成（A-17），所以注入 `Callable(unit, "spend_ap")`；
##   3. **先校验后扣减**：校验在 MoveAction 的第一步执行（付不出就整条作废，一格都不走），
##      本类只负责把「代价」和「扣费能力」带给它。
##
## 不做什么：不判断可达性（那是 MoveRange / BattlePathfinder 的事）、
## 不改棋盘（落格仍由 GridState.place_unit 完成，A-20 的注入方式）。


## 构造一条移动行动。path 是**不含起点**的格子序列（BattlePathfinder.find_path 的形态）。
## 路径为空、单位不合法、或距离超过 2×SPEED 时返回 null（调用方视为「不可执行」）。
static func build(
	unit: UnitState,
	path: Array[Vector2i],
	grid: GridState,
	pathfinder: BattlePathfinder
) -> MoveAction:
	if unit == null or grid == null or path.is_empty():
		return null
	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED)
	var cost: ApEconomy.Cost = ApEconomy.move_cost(path.size(), speed)
	if cost.impossible:
		return null

	# 逐格落格 + 同步寻路拓扑（否则会踩到过期的固体状态）
	var on_enter: Callable = func(unit_id: int, cell: Vector2i) -> void:
		var from_cell: Vector2i = grid.get_cell_of(unit_id)
		grid.place_unit(unit_id, cell)
		if pathfinder != null:
			pathfinder.sync_cells([from_cell, cell])

	var is_alive: Callable = func(unit_id: int) -> bool:
		return unit.is_active()

	var motive: float = unit.attributes.get_final(AttributeSet.MOTIVE)
	return MoveAction.new(
		unit.unit_id, path, on_enter, is_alive, motive, cost, Callable(unit, "spend_ap")
	)
