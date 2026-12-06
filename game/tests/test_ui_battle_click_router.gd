extends SceneTree
## UI-04b 验收：点击语义路由（ClickRouter）。
##
## 纯判定套件：不模拟鼠标事件，直接问「点这一格该做什么」。
## 覆盖四条转移 + 越界 / 倒地 / 死亡 / 没选中时的敌人 / 不可达空格。

const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 点击语义路由（UI-04b）===")
	var scenario: BattleScenario = _make_scenario()
	if scenario == null or scenario.has_errors():
		print("  [FAIL] 场景装配失败: %s" % str(scenario.errors if scenario != null else "null"))
		quit(1)
		return
	var grid: GridState = scenario.grid
	var pathfinder: BattlePathfinder = scenario.make_pathfinder()
	var ally: UnitState = scenario.units_of_side(UnitState.Side.PLAYER)[0]
	var foe: UnitState = scenario.units_of_side(UnitState.Side.ENEMY)[0]
	var ally_cell: Vector2i = grid.get_cell_of(ally.unit_id)
	var foe_cell: Vector2i = grid.get_cell_of(foe.unit_id)
	var speed: int = ally.attributes.get_final_int(AttributeSet.SPEED)
	# 这里还没开打，单位 AP 是 0；直接按「一个大回合的 AP」算范围，避免范围为空
	var move_range: MoveRange = MoveRange.compute(pathfinder, ally_cell, speed, 2)

	_test_unit_cells(grid, scenario, ally, foe, ally_cell, foe_cell, move_range)
	_test_empty_cells(grid, scenario, ally, ally_cell, move_range)
	_test_invalid(scenario, ally, foe_cell)
	# 注意：前面的用例会把单位打成倒地/死亡，所以这一组必须用**全新**的 scenario
	_test_confirm_target()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_unit_cells(grid: GridState, scenario: BattleScenario, ally: UnitState, foe: UnitState,
		ally_cell: Vector2i, foe_cell: Vector2i, move_range: MoveRange) -> void:
	var empty: SelectionState = SelectionState.new()
	var r1: ClickRouter.Result = ClickRouter.decide(ally_cell, grid, scenario, empty, move_range)
	_check("点我方单位 -> SELECT_UNIT", r1.pick == ClickRouter.Pick.SELECT_UNIT)
	_check("带回我方 id", r1.unit_id == ally.unit_id)

	var r2: ClickRouter.Result = ClickRouter.decide(foe_cell, grid, scenario, empty, move_range)
	_check("没选中时点敌人 -> CLEAR", r2.pick == ClickRouter.Pick.CLEAR)

	var armed: SelectionState = SelectionState.new()
	armed.pick_unit(ally)
	var r3: ClickRouter.Result = ClickRouter.decide(foe_cell, grid, scenario, armed, move_range)
	_check("选中后点敌人 -> TARGET_ENEMY", r3.pick == ClickRouter.Pick.TARGET_ENEMY)
	_check("带回敌方 id", r3.unit_id == foe.unit_id)

	# 死者不可被瞄准
	foe.apply_damage(9999.0)
	var r4: ClickRouter.Result = ClickRouter.decide(foe_cell, grid, scenario, armed, move_range)
	_check("点死亡敌人 -> CLEAR", r4.pick == ClickRouter.Pick.CLEAR)


func _test_empty_cells(grid: GridState, scenario: BattleScenario, ally: UnitState,
		ally_cell: Vector2i, move_range: MoveRange) -> void:
	var armed: SelectionState = SelectionState.new()
	armed.pick_unit(ally)

	var reachable: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	for cell: Vector2i in move_range.cells_of_tier(MoveRange.Tier.ONE_AP):
		if grid.get_occupant(cell) < 0:
			reachable = cell
			break
	_check("场上存在可达空格", reachable != BoardInteraction.OUT_OF_BOUNDS)
	if reachable != BoardInteraction.OUT_OF_BOUNDS:
		var r1: ClickRouter.Result = ClickRouter.decide(reachable, grid, scenario, armed, move_range)
		_check("选中后点可达空格 -> MOVE_TO", r1.pick == ClickRouter.Pick.MOVE_TO)
		var empty_sel: SelectionState = SelectionState.new()
		var r2: ClickRouter.Result = ClickRouter.decide(reachable, grid, scenario, empty_sel, move_range)
		_check("没选中时点空格 -> CLEAR", r2.pick == ClickRouter.Pick.CLEAR)

	# 找一个「在棋盘内、没单位、但不可达」的格
	var far: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var size: Vector2i = grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			if grid.get_occupant(cell) >= 0:
				continue
			if move_range.is_reachable(cell):
				continue
			far = cell
			break
		if far != BoardInteraction.OUT_OF_BOUNDS:
			break
	_check("场上存在不可达空格", far != BoardInteraction.OUT_OF_BOUNDS)
	if far != BoardInteraction.OUT_OF_BOUNDS:
		var r3: ClickRouter.Result = ClickRouter.decide(far, grid, scenario, armed, move_range)
		_check("选中后点不可达空格 -> CLEAR", r3.pick == ClickRouter.Pick.CLEAR)


## 用户 2026-11-21 报「点第二次没反应」：第二次点击时模式已是 ATTACK_TARGET，
## 曾经落到 CLEAR（把选中清掉）。现在必须是 CONFIRM_TARGET。
func _test_confirm_target() -> void:
	var scenario: BattleScenario = _make_scenario()
	var grid: GridState = scenario.grid
	var pathfinder: BattlePathfinder = scenario.make_pathfinder()
	var ally: UnitState = scenario.units_of_side(UnitState.Side.PLAYER)[0]
	var foe: UnitState = scenario.units_of_side(UnitState.Side.ENEMY)[0]
	var ally_cell: Vector2i = grid.get_cell_of(ally.unit_id)
	var foe_cell: Vector2i = grid.get_cell_of(foe.unit_id)
	var move_range: MoveRange = MoveRange.compute(
		pathfinder, ally_cell, ally.attributes.get_final_int(AttributeSet.SPEED), 2)
	var selection: SelectionState = SelectionState.new()
	selection.pick_unit(ally)
	var first: ClickRouter.Result = ClickRouter.decide(foe_cell, grid, scenario, selection, move_range)
	_check("第一次点敌人 -> TARGET_ENEMY", first.pick == ClickRouter.Pick.TARGET_ENEMY)
	selection.pick_enemy(foe)
	var second: ClickRouter.Result = ClickRouter.decide(foe_cell, grid, scenario, selection, move_range)
	_check("第二次点同一个敌人 -> CONFIRM_TARGET（不是 CLEAR）",
		second.pick == ClickRouter.Pick.CONFIRM_TARGET)
	_check("CONFIRM_TARGET 带上了目标 id", second.unit_id == foe.unit_id)
	_check("CONFIRM_TARGET 可读名",
		ClickRouter.pick_name(ClickRouter.Pick.CONFIRM_TARGET) == "CONFIRM_TARGET")

	# 用户 2026-12-06 报障：锁定敌人之后，标黄的（可达）格子点上去没反应。
	# 根因：MOVE_TO 只认 UNIT 模式，ATTACK_TARGET 落到 CLEAR。
	var reachable_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	for cell: Vector2i in move_range.cells():
		if grid.get_occupant(cell) < 0:
			reachable_cell = cell
			break
	_check("夹具：有可达空格（%s）" % str(reachable_cell),
		reachable_cell != BoardInteraction.OUT_OF_BOUNDS)
	var locked: SelectionState = SelectionState.new()
	locked.pick_unit(ally)
	locked.pick_enemy(foe)
	_check("夹具：已锁定敌人（mode=%d）" % locked.mode,
		locked.mode == SelectionState.Mode.ATTACK_TARGET)
	var locked_move: ClickRouter.Result = ClickRouter.decide(
		reachable_cell, grid, scenario, locked, move_range)
	_check("锁定敌人后点可达空格 -> MOVE_TO（不是 %s）" % ClickRouter.pick_name(locked_move.pick),
		locked_move.pick == ClickRouter.Pick.MOVE_TO)

	# 点**另一个**敌人 = 换目标（不是确认）
	var others: Array = scenario.units_of_side(UnitState.Side.ENEMY)
	if others.size() > 1:
		var other: UnitState = others[1]
		var other_cell: Vector2i = grid.get_cell_of(other.unit_id)
		var switched: ClickRouter.Result = ClickRouter.decide(other_cell, grid, scenario, selection, move_range)
		_check("锁定目标时点另一个敌人 -> 换目标（TARGET_ENEMY）",
			switched.pick == ClickRouter.Pick.TARGET_ENEMY and switched.unit_id == other.unit_id)

	# 锁定目标时点自己 -> 回到 SELECT_UNIT
	var self_pick: ClickRouter.Result = ClickRouter.decide(ally_cell, grid, scenario, selection, move_range)
	_check("锁定目标时点自己 -> SELECT_UNIT", self_pick.pick == ClickRouter.Pick.SELECT_UNIT)


func _test_invalid(scenario: BattleScenario, ally: UnitState, foe_cell: Vector2i) -> void:
	var armed: SelectionState = SelectionState.new()
	armed.pick_unit(ally)
	var r1: ClickRouter.Result = ClickRouter.decide(Vector2i(-1, -1), scenario.grid, scenario, armed, null)
	_check("越界格 -> CLEAR", r1.pick == ClickRouter.Pick.CLEAR)
	var r2: ClickRouter.Result = ClickRouter.decide(foe_cell, null, scenario, armed, null)
	_check("grid 为空 -> CLEAR", r2.pick == ClickRouter.Pick.CLEAR)
	_check("pick_name 可读", ClickRouter.pick_name(ClickRouter.Pick.MOVE_TO) == "MOVE_TO")


func _make_scenario() -> BattleScenario:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return BattleScenario.from_json(SCENARIO_PATH, balance, registry)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
