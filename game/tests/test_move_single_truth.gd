extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 4 + bug 7 守卫：
##   bug 4（双真相）：黄区里出现的格子必须一定可执行。旧代码 BFS（MoveRange）按 UnitState 现状态算固体，
##     A*（BattlePathfinder）只在棋盘脏格/显式 sync 时更新 —— 敌人死亡/单位倒地/心控改阵营不改棋盘格，
##     A* 仍把尸体当 solid → BFS 认为 6 步可达、A* 绕路 13 步（或直接无路）→ MoveCommit.build 返回 null
##     →「拒绝 移动：行动构造失败（路径 13 步 / SPEED 6 / AP 2）：u8 -> (108, 37)」。
##     守卫：占用单位状态变化后，A* 固体与 solid() 同步；MoveRange 每个可达格的步数 == find_path 步数，
##     且 MoveCommit.build 一定成功、代价与 MoveRange 分档一致（黄区格一定可执行）。
##   bug 7（友军挡路回归）：友军（同阵营活单位）应可穿过但不可停留；敌军仍然挡路。

const WALL: int = CellKind.Type.IMPASSABLE_COVER
const OPEN: int = CellKind.Type.OPEN
const CORRIDOR_Y: int = 3
const START: Vector2i = Vector2i(1, 3)
const MID: Vector2i = Vector2i(4, 3)
const FAR: Vector2i = Vector2i(7, 3)

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	print("=== 移动单一真相 + 友军可穿过（bug 4 / bug 7）===")
	_test_ally_pass()
	_test_enemy_blocks()
	_test_dead_enemy_refresh()
	_test_downed_unit_refresh()
	_finish()


func _make_corridor_world(mid_config: String, mid_side: String, with_start_ally: bool = true) -> Dictionary:
	# 9x7 地图：只有 y=3 的 x=1..7 是走廊（1 格宽），其它全是墙 → 必须从 MID 穿过才能到 FAR
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 7))
	for y: int in 7:
		for x: int in 10:
			grid.set_cell_kind(Vector2i(x, y), OPEN if (y == CORRIDOR_Y and x >= 1 and x <= 8) else WALL)
	var units: Array = [
		{"unit_id": 1, "config": "semion", "side": "PLAYER", "cell": [START.x, START.y]},
		{"unit_id": 2, "config": mid_config, "side": mid_side, "cell": [MID.x, MID.y]},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": "move_truth", "grid_size": [10, 7], "seed": 1, "units": units}, _balance, _weapons)
	if s == null or s.has_errors():
		_check("场景装配（%s）" % str(s.errors if s != null else ["null"]), false)
		return {}
	if not s.adopt_grid(grid):
		_check("adopt_grid 成功（%s）" % str(s.errors), false)
		return {}
	var driver: UnitState = s.unit_by_id(1)
	var speed: int = driver.attributes.get_final_int(AttributeSet.SPEED)
	return {"scenario": s, "grid": grid, "pf": s.make_pathfinder(), "driver": driver, "speed": speed}


func _expected_steps(mr: MoveRange, pf: BattlePathfinder, from_cell: Vector2i, pass_side: int, label: String) -> void:
	# 单一真相：MoveRange 的每个可达格都能被 find_path 以同样步数到达，并且能构造出可提交的 MoveAction
	var cells: Array[Vector2i] = mr.cells()
	var bad_steps: Array[String] = []
	var bad_build: Array[String] = []
	for cell: Vector2i in cells:
		var path: Array[Vector2i] = pf.find_path(from_cell, cell, false, pass_side)
		var want: int = mr.steps_of(cell)
		if path.size() != want:
			bad_steps.append("%s:%d≠%d" % [str(cell), path.size(), want])
			continue
		var action: MoveAction = MoveCommit.build(mr_owner_unit, path, _current_grid, pf)
		if action == null or action.ap_cost == null or action.ap_cost.impossible:
			bad_build.append(str(cell))
		else:
			var cost: ApEconomy.Cost = mr.cost_of(cell)
			if cost == null or action.ap_cost.ap != cost.ap or action.ap_cost.ends_turn != cost.ends_turn:
				bad_build.append(str(cell) + ":代价不一致")
	_check("%s：MoveRange 全部 %d 格与 A* 步数一致（不一致 %s）" % [label, cells.size(), str(bad_steps.slice(0, 6))],
		cells.size() > 0 and bad_steps.is_empty())
	_check("%s：MoveRange 全部可达格都能构造可提交 MoveAction（失败 %s）" % [label, str(bad_build.slice(0, 6))],
		cells.size() > 0 and bad_build.is_empty())


var mr_owner_unit: UnitState = null
var _current_grid: GridState = null


func _test_ally_pass() -> void:
	# bug 7：u2 是友军（PLAYER），挡在 1 格宽走廊中间 → 应该可以穿过，但不能停在它那一格
	var w: Dictionary = _make_corridor_world("vodyanitsa", "PLAYER")
	if w.is_empty():
		return
	var s: BattleScenario = w["scenario"]
	var grid: GridState = w["grid"]
	var pf: BattlePathfinder = w["pf"]
	var actor: UnitState = w["driver"]
	var speed: int = int(w["speed"])
	mr_owner_unit = actor
	_current_grid = grid
	var mr: MoveRange = MoveRange.compute(pf, START, speed, 2, false, grid, actor.side)
	_check("友军站在走廊中：远格 %s 在移动范围内（%d 步 / SPEED %d，旧代码被友军挡住不可达）" % [
		str(FAR), mr.steps_of(FAR), speed], mr.is_reachable(FAR) and mr.steps_of(FAR) == 6)
	_check("友军所在格本身不可作为落点（%s）" % str(MID), not mr.is_reachable(MID))
	var path: Array[Vector2i] = pf.find_path(START, FAR, false, actor.side)
	_check("find_path(友军穿行) 步数 = 6 且经过友军格（path=%d，含 MID=%s）" % [
		path.size(), str(path.has(MID))], path.size() == 6 and path.has(MID))
	_check("停在友军格的 find_path 为空（不可落点）",
		pf.find_path(START, MID, false, actor.side).is_empty())
	# 默认口径（不传 pass_side）仍按旧规则阻挡：验证规则是显式注入而不是误伤所有调用方
	_check("旧口径（不传 pass_side）友军仍挡路：find_path 为空（对照）",
		pf.find_path(START, FAR).is_empty())
	_expected_steps(mr, pf, START, actor.side, "友军穿行")


func _test_enemy_blocks() -> void:
	var w: Dictionary = _make_corridor_world("fatui_line_infantry", "ENEMY")
	if w.is_empty():
		return
	var grid: GridState = w["grid"]
	var pf: BattlePathfinder = w["pf"]
	var actor: UnitState = w["driver"]
	var speed: int = int(w["speed"])
	mr_owner_unit = actor
	_current_grid = grid
	var mr: MoveRange = MoveRange.compute(pf, START, speed, 2, false, grid, actor.side)
	_check("敌军站在走廊中：远格不可达（敌人仍然挡路）", not mr.is_reachable(FAR))
	_check("敌军挡路：find_path 为空",
		pf.find_path(START, FAR, false, actor.side).is_empty())


func _test_dead_enemy_refresh() -> void:
	# bug 4 根因复现：敌军在走廊中被击杀（留在棋盘格上变成尸体；不调 sync_cell / 不标脏格）
	var w: Dictionary = _make_corridor_world("fatui_line_infantry", "ENEMY")
	if w.is_empty():
		return
	var s: BattleScenario = w["scenario"]
	var grid: GridState = w["grid"]
	var pf: BattlePathfinder = w["pf"]
	var actor: UnitState = w["driver"]
	var speed: int = int(w["speed"])
	var enemy: UnitState = s.unit_by_id(2)
	mr_owner_unit = actor
	_current_grid = grid
	# 死前：敌军挡路
	_check("死前：敌军格是固体（pf.solid=%s）" % str(pf.solid(MID)), pf.solid(MID))
	_check("死前：find_path 不能穿过敌军", pf.find_path(START, FAR, false, actor.side).is_empty())
	# 击杀：只改 UnitState 状态（真实流程：死亡不 remove_unit，尸体留在棋盘格）
	enemy.force_death()
	_check("击杀后 enemy.is_dead 且仍在棋盘格（occupant=%d）" % grid.get_occupant(MID),
		enemy.is_dead() and grid.get_occupant(MID) == 2)
	# A* 与 BFS 固体同一真相（旧代码：A* 还是 solid=True，find_path 为空 → 与黄区矛盾）
	_check("击杀后：pf.solid(尸体格)=false（%s）且 is_cell_solid=false（%s）" % [
		str(pf.solid(MID)), str(pf.is_cell_solid(MID))],
		not pf.solid(MID) and not pf.is_cell_solid(MID))
	var path: Array[Vector2i] = pf.find_path(START, FAR, false, actor.side)
	_check("击杀后：A* 立刻穿过尸体格（path=%d，旧代码 A* 仍把尸体当 solid → 空路径/绕路）" % path.size(),
		path.size() == 6)
	var mr: MoveRange = MoveRange.compute(pf, START, speed, 2, false, grid, actor.side)
	_check("击杀后：尸体格不可作为落点（%s）" % str(MID), not mr.is_reachable(MID))
	_check("击杀后：远格 %s 在黄区且 6 步（reachable=%s steps=%d）" % [
		str(FAR), str(mr.is_reachable(FAR)), mr.steps_of(FAR)],
		mr.is_reachable(FAR) and mr.steps_of(FAR) == 6)
	_expected_steps(mr, pf, START, actor.side, "击杀后（尸体穿行）")


func _test_downed_unit_refresh() -> void:
	# 另一类状态变化：我方单位倒地（enter_downed）→ occupant_blocks 从阻挡变不阻挡；旧 A* 不刷新
	var w: Dictionary = _make_corridor_world("vodyanitsa", "PLAYER", false)
	if w.is_empty():
		return
	var s: BattleScenario = w["scenario"]
	var grid: GridState = w["grid"]
	var pf: BattlePathfinder = w["pf"]
	var actor: UnitState = s.unit_by_id(2)  # 让 u2（走廊中间）倒地，u1 在起点
	var mover: UnitState = s.unit_by_id(1)
	var speed: int = mover.attributes.get_final_int(AttributeSet.SPEED)
	mr_owner_unit = mover
	_current_grid = grid
	# 无 pass_side 口径（默认所有活单位挡路；倒地者不挡）
	var before: Array[Vector2i] = pf.find_path(START, FAR)
	_check("倒地前（无 pass_side）：活人 u2 挡路 → find_path 为空（%s）" % str(before.is_empty()), before.is_empty())
	# u2 是玩家单位：enter_downed 只改 UnitState 状态；注意 u1/u2 同阵营 → 无 pass_side 时活人仍挡路
	actor.enter_downed(5)
	_check("倒地状态（u2.is_downed=%s）" % str(actor.is_downed()), actor.is_downed())
	var path: Array[Vector2i] = pf.find_path(START, FAR)
	_check("倒地后（无 pass_side）：A* 立刻可穿过倒地者（path=%d；旧代码 A* 仍 solid → 空）" % path.size(),
		path.size() == 6)
	var mr: MoveRange = MoveRange.compute(pf, START, speed, 2, false, grid)
	_check("倒地后：远格 %s 在黄区且 6 步" % str(FAR), mr.is_reachable(FAR) and mr.steps_of(FAR) == 6)
	_expected_steps(mr, pf, START, -1, "倒地后（无 pass_side）")


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
