extends SceneTree
## 「破门攻击」守卫（用户 2026-12-05 口径：先开门，再涌入进去打）。
##
## 场景：敌人躲在**关着门**的屋子里固守，我方在屋外。
## 断言（不看内部实现，只看行为）：
##   ① 第一回合就走到门口并**把门打开**（不是拖到最后、也不是在墙外绕圈）；
##   ② 开门之后**进屋**（远程可停在门口内侧，近战必须进到屋里）；
##   ③ 最终能打到屋里的敌人；
##   ④ 全程不去贴「离敌人最近的墙外位置」那种假目标。
##
## 注意：必须传路线距离场（AiDriver 生产路径就是这么传的）。不传的话近战会退回切比雪夫，
## 在外面贴着墙绕圈 —— 这是本轮实测踩到的真实坑，所以在这里钉死。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

const ROOM_MIN: Vector2i = Vector2i(6, 6)
const ROOM_MAX: Vector2i = Vector2i(14, 14)
const DOOR: Vector2i = Vector2i(10, 14)
const ENEMY_CELL: Vector2i = Vector2i(10, 8)
const ACTOR_CELL: Vector2i = Vector2i(10, 18)

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


func _initialize() -> void:
	print("=== 破门攻击（开门 -> 涌入 -> 打）===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_run("远程：弓（射程 10）", "bow_01", false)
	_run("远程：步枪（射程 6）", "fatui_rifle", false)
	_run("近战：剑（射程 1）", "sword_01", true)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run(label: String, weapon_id: String, must_enter: bool) -> void:
	var grid: GridState = _build_room()
	var actor: UnitState = _unit(1, UnitState.Side.PLAYER, grid, ACTOR_CELL)
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY, grid, ENEMY_CELL)
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var weapon: WeaponState = _registry.create_state(weapon_id)
	var door_opened_turn: int = -1
	var attacked_turn: int = -1
	var entered: bool = false
	var wall_hug: int = 0

	for turn: int in 10:
		actor.begin_turn(2)
		var field: AiPathField = AiPathField.build(grid, finder, [enemy], 80, false)
		for action: int in 6:
			var decision: AiDecision = TacticalAi.decide(
				actor, grid.get_cell_of(actor.unit_id), weapon, finder, [enemy], grid,
				Callable(grid, "cell_kind_at"), _balance, AiWeights.load_from(),
				[], [], &"", null, {}, field)
			if decision == null:
				break
			if decision.kind == AiDecision.Kind.MOVE:
				var path: Array[Vector2i] = decision.path
				if path.is_empty():
					break
				var dest: Vector2i = path[path.size() - 1]
				grid.place_unit(actor.unit_id, dest)
				finder.sync_cells(path)
				actor.set_ap(maxi(0, actor.get_ap() - ApEconomy.move_cost(path.size(),
					actor.attributes.get_final_int(AttributeSet.SPEED)).ap))
				if _inside_room(dest):
					entered = true
				# ④ 贴墙外（x 在 4~5 且 y 在上半区）= 只是"离敌人直线最近"，不是破门
				if dest.x <= ROOM_MIN.x - 1 and dest.y < DOOR.y - 2:
					wall_hug += 1
			elif decision.kind == AiDecision.Kind.OPEN_DOOR:
				if grid.is_door(decision.dest_cell):
					if door_opened_turn < 0:
						door_opened_turn = turn
					grid.set_door_open(decision.dest_cell, true)
					finder.sync_cells([decision.dest_cell])
			elif decision.kind == AiDecision.Kind.ATTACK:
				if decision.target_unit_id == enemy.unit_id:
					attacked_turn = turn
					break
			else:
				break
			if attacked_turn >= 0:
				break
		if attacked_turn >= 0:
			break

	print("  [%s] 开门回合=%d 进屋=%s 命中回合=%d 贴墙外=%d" % [
		label, door_opened_turn, str(entered), attacked_turn, wall_hug])
	_check("%s：第一回合就把门打开（%d）" % [label, door_opened_turn], door_opened_turn == 0)
	_check("%s：没有在墙外绕圈（贴墙外 %d 次）" % [label, wall_hug], wall_hug == 0)
	if must_enter:
		_check("%s：真的涌进屋里（entered=%s）" % [label, str(entered)], entered)
	_check("%s：最终打到屋里的敌人（回合 %d）" % [label, attacked_turn], attacked_turn >= 0)


func _inside_room(cell: Vector2i) -> bool:
	return cell.x > ROOM_MIN.x and cell.x < ROOM_MAX.x \
		and cell.y > ROOM_MIN.y and cell.y < ROOM_MAX.y


func _build_room() -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(24, 24))
	for x: int in range(ROOM_MIN.x, ROOM_MAX.x + 1):
		for y: int in range(ROOM_MIN.y, ROOM_MAX.y + 1):
			if x == ROOM_MIN.x or x == ROOM_MAX.x or y == ROOM_MIN.y or y == ROOM_MAX.y:
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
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


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
