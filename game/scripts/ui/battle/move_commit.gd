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
	# 表现层按这条真实路径逐格播放；不能只拿终点做直线补间。
	unit.set_move_path(path)
	return MoveAction.new(
		unit.unit_id, path, on_enter, is_alive, motive, cost, Callable(unit, "spend_ap")
	)
## 构造一条「悔棋」行动：把单位放回 `from_cell`、AP 还原成 `ap_before`。
##
## **为什么必须放在这里**：`BattlePathfinder` 内部是带状态的 `AStarGrid2D`。
## 直接 `grid.place_unit/remove_unit` 而不 `sync_cells()`，刚离开的那格仍然算「被占用」，
## 于是悔棋之后那格会被排除在可移动范围外（用户 2026-11-21 报的 bug）。
## 落格 + 同步拓扑只有这一个入口，撤销也走它。
static func build_undo(
	unit: UnitState,
	from_cell: Vector2i,
	to_cell: Vector2i,
	ap_before: int,
	grid: GridState,
	pathfinder: BattlePathfinder,
	restore_state: Callable = Callable()
) -> UndoMoveAction:
	if unit == null or grid == null:
		return null
	var on_restore: Callable = func(unit_id: int, target_cell: Vector2i, current_cell: Vector2i) -> void:
		grid.remove_unit(unit_id)
		grid.place_unit(unit_id, target_cell)
		if pathfinder != null:
			# 两格都要同步：离开的那格腾出来、回去的那格被占用
			pathfinder.sync_cells([current_cell, target_cell])
	var restore_ap: Callable = func(_unit_id: int, value: int) -> void:
		unit.set_ap(value)
	return UndoMoveAction.new(unit.unit_id, from_cell, to_cell, ap_before, on_restore, restore_ap, restore_state)
