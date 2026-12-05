extends SceneTree
## 出门行为守卫（先红后绿）：屋里的人应当**一次性朝门走**，不是先蹭到离敌人最近的墙角。
##
## 现场复现（用户 2026-12-05）：「人会在屋子里面先转一圈，到达屋子的左上角（实则门在下方），
## 然后再从下方的门走出去」。
##
## 断言口径（不看具体坐标实现，只看行为）：
##   ① 每一手的落格，到敌人的**路径距离**（绕墙 + 可穿门）必须严格变小；
##   ② 出门过程不能先跑到「房间里离敌人最近的墙角」；
##   ③ 12 手之内必须走出房间（穿过门或到达门外）。
##
## 运行：godot --headless --path game -s res://tests/test_ai_door_exit.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

## 房间：墙 (6,6)-(14,14)，门在底边中间 (10,14)
const ROOM_MIN: Vector2i = Vector2i(6, 6)
const ROOM_MAX: Vector2i = Vector2i(14, 14)
const DOOR: Vector2i = Vector2i(10, 14)
const ACTOR_START: Vector2i = Vector2i(10, 10)
const ENEMY_CELL: Vector2i = Vector2i(4, 4)

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== 出门行为（屋里的人朝门走）===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()
	_run.call_deferred()


func _run() -> void:
	var grid: GridState = _build_room()
	var actor: UnitState = _unit(1, UnitState.Side.PLAYER, grid, ACTOR_START)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY, grid, ENEMY_CELL)
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())

	var distance_before: int = _path_distance(grid, ACTOR_START, ENEMY_CELL)
	var trail: Array[Vector2i] = [ACTOR_START]
	var detour_hits: int = 0
	var exited: bool = false
	var actor_cell: Vector2i = ACTOR_START

	var same_turn_exit: bool = false
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	for turn: int in 12:
		actor.begin_turn(2)
		var opened_this_turn: bool = false
		for action: int in 6:
			var decision: AiDecision = TacticalAi.decide(
				actor, actor_cell, _registry.create_state("bow_01"), finder, [enemy], grid,
				Callable(grid, "cell_kind_at"), _balance, _weights)
			if decision == null:
				break
			if decision.kind == AiDecision.Kind.MOVE:
				var path: Array[Vector2i] = decision.path
				if path.is_empty():
					break
				actor_cell = path[path.size() - 1]
				grid.place_unit(actor.unit_id, actor_cell)
				finder.sync_cells(path)
				actor.set_ap(maxi(0, actor.get_ap() - ApEconomy.move_cost(path.size(), speed).ap))
				trail.append(actor_cell)
				if _is_corner_of_room(actor_cell):
					detour_hits += 1
				if actor_cell.y > ROOM_MAX.y:
					exited = true
					if opened_this_turn:
						same_turn_exit = true
					break
			elif decision.kind == AiDecision.Kind.OPEN_DOOR:
				if grid.is_door(decision.dest_cell):
					grid.set_door_open(decision.dest_cell, true)
					finder.sync_cells([decision.dest_cell])
					opened_this_turn = true
			else:
				# 监视/结束回合 = 没在往门口走；本回合结束
				break
		if exited:
			break

	var distance_after: int = _path_distance(grid, actor_cell, ENEMY_CELL)
	print("轨迹：" + _trail_text(trail))
	_check("没有先绕到房间墙角（命中 %d 次）" % detour_hits, detour_hits == 0)
	_check("到敌人的路径距离变小（%d -> %d）" % [distance_before, distance_after],
		distance_after < distance_before)
	_check("12 回合内走出房间（终点 %s，exited=%s）" % [str(actor_cell), str(exited)], exited)
	_check("开门与出门在**同一回合**内完成（exited=%s, same_turn=%s）" % [str(exited), str(same_turn_exit)],
		exited and same_turn_exit)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 房间：四周墙 + 底边中间一扇闭合门（其余保持空地，敌人能站在外面）。
func _build_room() -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(24, 24))
	for x: int in range(ROOM_MIN.x, ROOM_MAX.x + 1):
		for y: int in range(ROOM_MIN.y, ROOM_MAX.y + 1):
			var on_edge: bool = x == ROOM_MIN.x or x == ROOM_MAX.x \
				or y == ROOM_MIN.y or y == ROOM_MAX.y
			if on_edge:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	# 门开在底边：先清成空地再登记成门
	grid.set_cell_kind(DOOR, CellKind.Type.OPEN)
	grid.set_door(DOOR, CellKind.Type.IMPASSABLE_COVER)
	grid.set_door_open(DOOR, false)
	return grid


func _unit(unit_id: int, side: int, grid: GridState, cell: Vector2i) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, {
		"level1": {"HP": 90, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": 4},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	grid.place_unit(unit_id, cell)
	return unit


## 房间内「离敌人最近的墙角」（左上角一带）：先去这里再出门 = 用户报的现象。
func _is_corner_of_room(cell: Vector2i) -> bool:
	var inner_min: Vector2i = ROOM_MIN + Vector2i.ONE
	return cell.x <= inner_min.x + 1 and cell.y <= inner_min.y + 1 \
		and cell.y < ROOM_MAX.y


## 独立的路径距离口径（绕墙、门当可过）：断言用的 oracle，不复用被测代码。
func _path_distance(grid: GridState, from_cell: Vector2i, to_cell: Vector2i) -> int:
	if from_cell == to_cell:
		return 0
	var visited: Dictionary = {from_cell: 0}
	var frontier: Array[Vector2i] = [from_cell]
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < frontier.size():
		var cell: Vector2i = frontier[head]
		head += 1
		var steps: int = int(visited[cell])
		for dir: Vector2i in dirs:
			var next: Vector2i = cell + dir
			if visited.has(next) or not grid.is_inside(next):
				continue
			if next == to_cell:
				return steps + 1
			if grid.is_door(next):
				# 门可以开，按可过算
				pass
			elif not grid.is_terrain_walkable(next):
				continue
			visited[next] = steps + 1
			frontier.append(next)
	return 9999


func _trail_text(trail: Array[Vector2i]) -> String:
	var parts: PackedStringArray = []
	for cell: Vector2i in trail:
		parts.append(str(cell))
	return " ".join(parts)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
