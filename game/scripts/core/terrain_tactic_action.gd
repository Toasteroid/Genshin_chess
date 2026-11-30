class_name TerrainTacticAction
extends BattleAction
## 阿廖莎【地形战术】：向正上/下/左/右射出冰块，飞行 6 格；每命中一名敌人，
## 随机击退 1~6 格（撞墙/撞人即停），每退 1 格造成 2 点伤害（击退当下一次性结算）。
## AP 0，不结束回合。

const MAX_TILES: int = 6
const DAMAGE_PER_TILE: int = 2

var caster: UnitState
var direction: Vector2i = Vector2i.ZERO
var grid: GridState
var units: Array = []
var rng: DeterministicRng
var events: Array = []
var cost: ApEconomy.Cost
var pushed: Array[Dictionary] = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState, p_direction: Vector2i, p_grid: GridState, p_units: Array,
	p_rng: DeterministicRng, p_events: Array = [], p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	direction = p_direction
	grid = p_grid
	units = p_units
	rng = p_rng
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.free_action()


func step() -> InterruptContext:
	if caster == null or caster.is_gone() or grid == null or rng == null:
		_reject("no_caster")
		return null
	if not _is_orthogonal(direction):
		_reject("bad_direction")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)

	var cell: Vector2i = grid.get_cell_of(caster.unit_id)
	for i: int in MAX_TILES:
		cell += direction
		if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
			break
		var occupant: int = grid.get_occupant(cell)
		if occupant < 0:
			continue
		var enemy: UnitState = _unit_by_id(occupant)
		if enemy == null or enemy.is_gone() or enemy.side == caster.side:
			continue
		if _already_pushed(enemy.unit_id):
			continue
		_push_enemy(enemy, cell)
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 击退：随机 1~6 格，前进方向；墙/单位处停止；伤害 = 实际退格 × 2
func _push_enemy(enemy: UnitState, from_cell: Vector2i) -> void:
	var want: int = rng.roll_int(1, 6)
	var cell: Vector2i = from_cell
	var moved: int = 0
	for i: int in want:
		var next: Vector2i = cell + direction
		if not grid.is_inside(next) or not grid.is_terrain_walkable(next):
			break
		if grid.get_occupant(next) >= 0:
			break
		grid.remove_unit(enemy.unit_id)
		cell = next
		grid.place_unit(enemy.unit_id, cell)
		moved += 1
	var damage: int = moved * DAMAGE_PER_TILE
	if damage > 0:
		enemy.apply_direct_hp_loss(damage)
	pushed.append({"unit_id": enemy.unit_id, "tiles": moved, "damage": damage, "cell": cell})
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, enemy.unit_id, float(moved), "terrain_push"
	))


func _already_pushed(unit_id: int) -> bool:
	for info: Dictionary in pushed:
		if int(info.get("unit_id", -1)) == unit_id:
			return true
	return false


func _is_orthogonal(dir: Vector2i) -> bool:
	return (absi(dir.x) + absi(dir.y)) == 1


func _unit_by_id(unit_id: int) -> UnitState:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "terrain_tactic(u%d %s)" % [caster.unit_id if caster != null else -1, str(direction)]
