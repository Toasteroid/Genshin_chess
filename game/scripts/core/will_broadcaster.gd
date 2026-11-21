class_name WillBroadcaster
extends RefCounted
## 逻辑层：士气（WILL）的目击广播。
##
## 依据 doc/战棋战斗机制.md 与已确认的 P0-2(a)：
##   受伤   -> 所有「有 LoS 且欧氏距离 <= witness_range」的队友 -loss_on_damaged
##   HP 归零 -> -loss_on_downed（同样受 LoS + 距离限制）
##   死亡   -> 在倒地基础上再 -loss_on_death_extra
##
## Hediff 造成的伤害不触发「受伤 -1」（P0-3），但倒地/死亡惩罚照常（P0-9 = a）。
## 队友 = 同一 side 的其它单位。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")


## 找出能看到 target 的队友（不含 target 自己）。
static func witnesses_of(
	target: UnitState,
	allies: Array,
	grid: GridState,
	witness_range: int
) -> Array:
	var out: Array = []
	if target == null or grid == null:
		return out

	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if target_cell.x < 0:
		return out

	for other: UnitState in allies:
		if other == null or other.unit_id == target.unit_id:
			continue
		if other.side != target.side:
			continue
		if other.is_dead() or other.is_retreating():
			continue

		var other_cell: Vector2i = grid.get_cell_of(other.unit_id)
		if other_cell.x < 0:
			continue
		if BoardMetrics.euclidean_tiles(other_cell, target_cell) > witness_range:
			continue

		var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
		if not CombatTargeting.can_be_targeted(other_cell, target_cell, cell_kind_of, false):
			continue
		out.append(other)

	return out


## 对目击者施加 WILL 变化，返回 [{"unit_id": int, "delta": float}] 形式的变更清单。
static func broadcast(
	target: UnitState,
	allies: Array,
	grid: GridState,
	delta: float,
	witness_range: int
) -> Array:
	var changes: Array = []
	if delta == 0.0:
		return changes
	for witness: UnitState in witnesses_of(target, allies, grid, witness_range):
		witness.change_will(delta)
		changes.append({"unit_id": witness.unit_id, "delta": delta})
	return changes
