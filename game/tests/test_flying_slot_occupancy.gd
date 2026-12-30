extends SceneTree
## 飞行单位的落点口径（审计后第 54 轮，vol5 全流程点击 round 36 的真实阻塞）：
## 飞行「穿人不穿墙」= 可以穿过被占格，但不能落在被占格上。
## MoveRange 对飞行单位仍排除占用格；AI 的 TacticalPosition.gather 也必须如此，
## 否则 AI 会给出一个 MoveRange 不认的落点 → 点击被拒 → 决策翻译失败。

func _initialize() -> void:
	var checks: int = 0
	var fails: int = 0
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	grid.place_unit(1, Vector2i(2, 2))
	grid.place_unit(2, Vector2i(4, 2))
	var pf: BattlePathfinder = BattlePathfinder.new()
	pf.setup(grid)
	var flyer: UnitState = _unit(1, true)
	var walker: UnitState = _unit(3, false)
	var slots_fly: Array = TacticalPosition.gather(flyer, Vector2i(2, 2), pf, grid, 6)
	var fly_has_4_2: bool = false
	var fly_has_5_2: bool = false
	for s in slots_fly:
		if s.cell == Vector2i(4, 2):
			fly_has_4_2 = true
		if s.cell == Vector2i(5, 2):
			fly_has_5_2 = true
	checks += 1
	if not fly_has_4_2:
		print("  OK   飞行落点不含被占格 (4,2)")
	else:
		fails += 1
		print("  FAIL 飞行落点包含被占格 (4,2)（MoveRange 不认这个落点）")
	checks += 1
	if fly_has_5_2:
		print("  OK   飞行可以穿过 (4,2) 落到 (5,2)（穿人不穿墙）")
	else:
		fails += 1
		print("  FAIL 飞行无法穿过被占格到 (5,2)")
	var mr: MoveRange = MoveRange.compute(pf, Vector2i(2, 2), 6, 2, true, grid)
	checks += 1
	if not mr.is_reachable(Vector2i(4, 2)) and mr.is_reachable(Vector2i(5, 2)):
		print("  OK   MoveRange(飞行)：(4,2) 不可达、(5,2) 可达 —— 与 gather 一致")
	else:
		fails += 1
		print("  FAIL MoveRange(飞行) 与 gather 不一致")
	var slots_walk: Array = TacticalPosition.gather(walker, Vector2i(2, 2), pf, grid, 6)
	var walk_has_4_2: bool = false
	for s2 in slots_walk:
		if s2.cell == Vector2i(4, 2):
			walk_has_4_2 = true
	checks += 1
	if not walk_has_4_2:
		print("  OK   非飞行落点不含被占格 (4,2)")
	else:
		fails += 1
		print("  FAIL 非飞行落点包含被占格 (4,2)")
	# 闭合门前的截断落点必须是可落脚格（vol5 全流程 round 106：飞行穿过被占格 → 截断点被占 → 点不动）
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(12, 6))
	grid2.place_unit(1, Vector2i(2, 2))
	grid2.place_unit(2, Vector2i(4, 2))
	grid2.set_door(Vector2i(5, 2), CellKind.Type.IMPASSABLE_COVER)
	var pf2: BattlePathfinder = BattlePathfinder.new()
	pf2.setup(grid2)
	var flyer2: UnitState = _unit(1, true)
	var slots2: Array = TacticalPosition.gather(flyer2, Vector2i(2, 2), pf2, grid2, 6)
	var door_slot: TacticalPosition.Slot = null
	for s3 in slots2:
		if s3.cell.x >= 6 and s3.cell.y == 2:
			door_slot = s3
			break
	var clipped: Array[Vector2i] = []
	if door_slot != null:
		clipped = TacticalPosition.clip_before_closed_door(door_slot.path, grid2)
	checks += 1
	if not clipped.is_empty() and grid2.get_occupant(clipped[clipped.size() - 1]) < 0:
		print("  OK   闭合门前截断落点没落在被占格上（%s）" % str(clipped))
	else:
		fails += 1
		print("  FAIL 闭合门前截断落点被占或为空（%s）" % str(clipped))
	var mr2: MoveRange = MoveRange.compute(pf2, Vector2i(2, 2), 6, 2, true, grid2)
	checks += 1
	if not clipped.is_empty() and mr2.is_reachable(clipped[clipped.size() - 1]):
		print("  OK   截断落点在 MoveRange(飞行) 内可达")
	else:
		fails += 1
		print("  FAIL 截断落点不在 MoveRange(飞行) 内")
	print("")
	print("检查 %d 项，失败 %d 项" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _unit(p_id: int, flying: bool) -> UnitState:
	var config: Dictionary = {
		"id": "test_fly_%d" % p_id,
		"level1": {"HP": 20, "MOTIVE": 100, "WILL": 0, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, UnitState.Side.PLAYER, config)
	if flying:
		u.set_flying(-1)
	return u