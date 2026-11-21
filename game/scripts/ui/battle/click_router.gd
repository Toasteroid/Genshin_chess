class_name ClickRouter
extends RefCounted
## 表现层：把「点在了哪一格」翻译成「该做什么」（UI-04b）。
##
## 纯判定 —— **不修改任何状态**，只返回一个结果对象，由场景去执行。
## 这样鼠标语义可以在 headless 下断言，不必模拟输入事件。
##
## 判定优先级（与 UI-03 的四条转移一一对应）：
##   格里是我方可操作单位            → SELECT_UNIT
##   格里是敌人 且 已选中我方单位    → TARGET_ENEMY
##   空格 且 已选中我方单位 且 可达  → MOVE_TO
##   其余（越界 / 倒地者 / 没选中时的敌人 / 不可达空格）→ CLEAR


enum Pick { CLEAR, SELECT_UNIT, TARGET_ENEMY, MOVE_TO }


## 判定结果（值对象，便于断言）。
class Result extends RefCounted:
	var pick: int = Pick.CLEAR
	var cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var unit_id: int = -1


static func decide(
	cell: Vector2i,
	grid: GridState,
	scenario: BattleScenario,
	selection: SelectionState,
	move_range: MoveRange
) -> Result:
	var result: Result = Result.new()
	result.cell = cell
	if grid == null or not grid.is_inside(cell):
		return result

	var occupant_id: int = grid.get_occupant(cell)
	if occupant_id >= 0:
		var unit: UnitState = scenario.unit_by_id(occupant_id) if scenario != null else null
		if SelectionState.can_select(unit):
			result.pick = Pick.SELECT_UNIT
			result.unit_id = unit.unit_id
			return result
		if selection != null and selection.mode == SelectionState.Mode.UNIT \
				and SelectionState.can_attack(unit):
			result.pick = Pick.TARGET_ENEMY
			result.unit_id = unit.unit_id
			return result
		return result

	if selection != null and selection.mode == SelectionState.Mode.UNIT \
			and move_range != null and move_range.is_reachable(cell):
		result.pick = Pick.MOVE_TO
	return result


## 便于日志的可读名（不要用裸 enum 数字打日志）。
static func pick_name(pick: int) -> String:
	match pick:
		Pick.CLEAR:
			return "CLEAR"
		Pick.SELECT_UNIT:
			return "SELECT_UNIT"
		Pick.TARGET_ENEMY:
			return "TARGET_ENEMY"
		Pick.MOVE_TO:
			return "MOVE_TO"
	return "UNKNOWN(%d)" % pick
