class_name TerrainTacticAction
extends BattleAction
## 阿廖莎【地形战术】：向正上/下/左/右射出冰块，飞行 6 格；每命中一名敌人，
## 随机击退 1~6 格（撞墙/撞人即停），每退 1 格造成 2 点伤害（击退当下一次性结算）。
## AP 0，不结束回合。
## 击退（失衡移动）统一走共用模块 Displacement（AGENTS §15：不得另造第二套击退）。

const DisplacementClass = preload("res://scripts/core/displacement.gd")

var max_tiles: int = 0
var damage_per_tile: int = 0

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
	p_rng: DeterministicRng, p_events: Array = [], p_cost: ApEconomy.Cost = null,
	p_max_tiles: int = 0, p_damage_per_tile: int = 0
) -> void:
	caster = p_caster
	# 容忍选中「正上方第二格」这类长度 >1 的方向；动作实际只沿单位方向推。
	direction = _unit_direction(p_direction)
	grid = p_grid
	units = p_units
	rng = p_rng
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.free_action()
	max_tiles = p_max_tiles
	damage_per_tile = p_damage_per_tile


func step() -> InterruptContext:
	if caster == null or caster.is_gone() or grid == null or rng == null:
		_reject("no_caster")
		return null
	if not _is_orthogonal(direction):
		_reject("bad_direction")
		return null
	if max_tiles <= 0 or damage_per_tile <= 0:
		_reject("no_rule_data")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)

	var cell: Vector2i = grid.get_cell_of(caster.unit_id)
	for i: int in max_tiles:
		cell += direction
		if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
			break
		var occupant: int = grid.get_occupant(cell)
		if occupant < 0:
			continue
		var enemy: UnitState = _unit_by_id(occupant)
		if enemy == null or enemy.is_gone() or enemy.side == caster.side:
			continue
		if enemy.is_untargetable():
			continue   # 幽灵隐现 / 不可被攻击：范围技能也不能击中它
		if _already_pushed(enemy.unit_id):
			continue
		_push_enemy(enemy, cell)
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 击退（失衡移动）：随机 1~6 格，前进方向；墙/单位处停止；伤害 = 实际退格 × 2。
## 移动本身走 Displacement.displace —— 地形战术只是「随机格数 + 每格伤害」的参数化调用方。
func _push_enemy(enemy: UnitState, from_cell: Vector2i) -> void:
	var want: int = rng.roll_int(1, max_tiles)
	var result: Dictionary = DisplacementClass.displace(grid, enemy.unit_id, from_cell, direction, want)
	var cell: Vector2i = result["cell"]
	var moved: int = int(result["moved"])
	var damage: int = moved * damage_per_tile
	if damage > 0:
		enemy.apply_direct_hp_loss(damage)
	if moved > 0:
		# 表现层要看见击退：先同步视图移动，再跳伤害。
		events.append(BattleEvent.make(BattleEvent.Kind.MOVED, enemy.unit_id))
	if damage > 0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, enemy.unit_id, float(damage), "terrain_push"))
	pushed.append({"unit_id": enemy.unit_id, "tiles": moved, "damage": damage, "cell": cell})
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, enemy.unit_id, float(moved), "terrain_push"
	))


func _already_pushed(unit_id: int) -> bool:
	for info: Dictionary in pushed:
		if int(info.get("unit_id", -1)) == unit_id:
			return true
	return false


func _unit_direction(dir: Vector2i) -> Vector2i:
	if dir.x != 0 and dir.y != 0:
		return Vector2i.ZERO
	if dir.x != 0:
		return Vector2i(signi(dir.x), 0)
	if dir.y != 0:
		return Vector2i(0, signi(dir.y))
	return Vector2i.ZERO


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
