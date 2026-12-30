class_name FearMoveAction
extends BattleAction
## vol5 恐惧（模块清单 §3.7）：被【冷峻无情的至冬人】施加【恐惧】的目标，在**自己的下一个自己回合开始前**
## （BattleSession NEED_TURN_START 压栈，先于 TurnStartAction）不受控制地四处乱跑：
## 在自己 4 格内随机挑一个可站立空格挪过去。1 回合后由 Hediff 时长自动解除（duration_turns = 1）。
## 不消耗 AP；不触发移动反应（不是 MoveAction）；随机走 session.rng → 同 seed 同结果（digest 可对拍）。

const FEAR_ID: String = "fear"
const RUN_RADIUS: int = 4

var target: UnitState
var units: Array = []
var grid: GridState = null
var events: Array = []
var rng: DeterministicRng = null
var moved: bool = false
var rejected_reason: String = ""


func _init(p_target: UnitState, p_units: Array, p_grid: GridState, p_events: Array = [],
		p_rng: DeterministicRng = null) -> void:
	target = p_target
	units = p_units
	grid = p_grid
	events = p_events
	rng = p_rng


func step() -> InterruptContext:
	if target == null or grid == null:
		_reject("no_rule_context")
		return null
	if not target.is_active() or not target.has_hediff(FEAR_ID):
		_reject("no_fear")
		return null
	var from_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if from_cell.x < 0:
		_reject("off_board")
		return null
	var candidates: Array[Vector2i] = []
	for dy: int in range(-RUN_RADIUS, RUN_RADIUS + 1):
		for dx: int in range(-RUN_RADIUS, RUN_RADIUS + 1):
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = from_cell + Vector2i(dx, dy)
			if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
				continue
			if grid.get_occupant(cell) >= 0:
				continue
			candidates.append(cell)
	if candidates.is_empty():
		push_warning("FearMoveAction: u%d 周围 %d 格内没有合法空格，恐惧乱跑没发生" % [
			target.unit_id, RUN_RADIUS])
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, -1, 0.0, "fear_move_blocked"))
		complete()
		return null
	var pick_index: int = 0
	if rng != null:
		pick_index = rng.roll_int(0, candidates.size() - 1)
	var destination: Vector2i = candidates[pick_index]
	if not grid.place_unit(target.unit_id, destination):
		push_warning("FearMoveAction: 落位失败 %s（target=u%d）" % [str(destination), target.unit_id])
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, -1, 0.0, "fear_move_blocked"))
		complete()
		return null
	moved = true
	events.append(BattleEvent.make(BattleEvent.Kind.MOVED, target.unit_id))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, target.unit_id, -1, 0.0, "fear_move"))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, target.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("FearMoveAction rejected: %s（target=%s）" % [reason, str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, target.unit_id if target != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return target.unit_id if target != null else -1


func label() -> String:
	return "fear_move(u%d%s)" % [target.unit_id if target != null else -1, " moved" if moved else ""]
