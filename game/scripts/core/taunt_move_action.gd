class_name TauntMoveAction
extends BattleAction
## 被【竖中指】嘲讽的目标：自己的下一个自己回合开始前（BattleSession NEED_TURN_START 压栈，
## 先于 TurnStartAction 执行）立刻移动到嘲讽者周围 8 格的最近合法空格。
## 选取：周围 8 格中界内、可站立、无人占据；离目标当前位置欧氏距离最近；同距按 x 升序、y 升序。
## 若目标已在 8 格内：原地不动（只消耗标记）；若嘲讽者不在场/无合法空格：留日志与事件，不移动。
## 不消耗 AP；不触发移动反应（不是 MoveAction）。

var target: UnitState
var units: Array = []
var grid: GridState = null
var events: Array = []
var moved: bool = false
var rejected_reason: String = ""


func _init(p_target: UnitState, p_units: Array, p_grid: GridState, p_events: Array = []) -> void:
	target = p_target
	units = p_units
	grid = p_grid
	events = p_events


func step() -> InterruptContext:
	if target == null or grid == null:
		_reject("no_rule_context")
		return null
	if not target.is_active() or not target.has_taunt():
		_reject("no_taunt")
		return null
	var taunt: Dictionary = target.taunt()
	target.clear_taunt()
	var source_id: int = int(taunt.get("source_id", -1))
	var label: String = str(taunt.get("label", ""))
	var source: UnitState = _unit_by_id(source_id)
	if source == null or not source.is_active():
		push_warning("TauntMoveAction: 嘲讽者 u%d 已不在场，跳过强制移动（target=u%d）" % [
			source_id, target.unit_id])
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, source_id, 0.0,
			"taunt_move_source_gone", [], label))
		complete()
		return null
	var source_cell: Vector2i = grid.get_cell_of(source.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if source_cell.x < 0 or target_cell.x < 0:
		push_warning("TauntMoveAction: 站位非法（source=%s target=%s）" % [str(source_cell), str(target_cell)])
		_reject("off_board")
		return null
	if BoardMetrics.is_adjacent8(source_cell, target_cell):
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, source.unit_id, 0.0,
			"taunt_move_stay", [], label))
		complete()
		return null
	var destination: Vector2i = _pick_destination(source_cell, target_cell)
	if destination == Vector2i(-1, -1):
		push_warning("TauntMoveAction: 嘲讽者 u%d 周围没有合法空格，无法强制移动（target=u%d）" % [
			source.unit_id, target.unit_id])
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, source.unit_id, 0.0,
			"taunt_move_blocked", [], label))
		complete()
		return null
	if not grid.place_unit(target.unit_id, destination):
		push_warning("TauntMoveAction: 落位失败 %s（target=u%d）" % [str(destination), target.unit_id])
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, source.unit_id, 0.0,
			"taunt_move_blocked", [], label))
		complete()
		return null
	moved = true
	events.append(BattleEvent.make(BattleEvent.Kind.MOVED, target.unit_id))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, source.unit_id, 0.0,
		"taunt_move", [], label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, target.unit_id)


func _pick_destination(source_cell: Vector2i, target_cell: Vector2i) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = source_cell + Vector2i(dx, dy)
			if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
				continue
			if grid.get_occupant(cell) >= 0:
				continue
			candidates.append(cell)
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: float = INF
	for cell: Vector2i in candidates:
		var distance: float = Vector2(cell - target_cell).length()
		if distance < best_distance - 1e-9:
			best_distance = distance
			best = cell
		elif absf(distance - best_distance) <= 1e-9:
			if cell.x < best.x or (cell.x == best.x and cell.y < best.y):
				best = cell
	return best


func _unit_by_id(unit_id: int) -> UnitState:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("TauntMoveAction rejected: %s（target=%s）" % [reason, str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, target.unit_id if target != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return target.unit_id if target != null else -1


func label() -> String:
	return "taunt_move(u%d%s)" % [
		target.unit_id if target != null else -1, " moved" if moved else ""]
