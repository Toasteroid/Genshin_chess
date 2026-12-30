class_name TurnEndAction
extends BattleAction
## 逻辑层：一个单位回合的「结束」阶段。
##
## 原子步拆两步：
##   step 1 —— 开 TURN_END 插入点（让反应技能响应「某人回合结束」）
##   step 2 —— 清 AP、清监视、把该单位移出本大回合行动轴


var unit: UnitState
var turn_manager: TurnManager
var events: Array
## 脚底抹油地形查询：cell_of(unit_id) -> Vector2i；terrain_lookup(cell) -> 地形贴图名（缺失则不判定）
var cell_of: Callable = Callable()
var terrain_lookup: Callable = Callable()

var _opened: bool = false


func _init(p_unit: UnitState, p_turn_manager: TurnManager, p_events: Array,
		p_cell_of: Callable = Callable(), p_terrain_lookup: Callable = Callable()) -> void:
	unit = p_unit
	turn_manager = p_turn_manager
	events = p_events
	cell_of = p_cell_of
	terrain_lookup = p_terrain_lookup


func step() -> InterruptContext:
	if not _opened:
		_opened = true
		return InterruptContext.make(InterruptContext.Point.TURN_END, unit.unit_id)

	# 脚底抹油：自身回合结束时站在浅水/沙地 → 下一大回合必定最先行动 + 该回合 SPEED+5
	if unit != null and unit.has_slip_passive() and not unit.is_gone() \
			and cell_of.is_valid() and terrain_lookup.is_valid():
		var cell: Vector2i = cell_of.call(unit.unit_id)
		if cell.x >= 0 and unit.slip_matches_terrain(str(terrain_lookup.call(cell))):
			unit.mark_slip_ready()
	if turn_manager != null:
		if not turn_manager.is_pending_wait():
			turn_manager.note_turn_ended(unit)
		turn_manager.end_turn()
	if unit != null:
		unit.end_slip_turn()
	if events != null:
		events.append(BattleEvent.make(BattleEvent.Kind.TURN_END, unit.unit_id))
	complete()
	return null


func interrupt_unit_id() -> int:
	return unit.unit_id


func interrupt_motive() -> float:
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "turn_end(u%d)" % unit.unit_id
