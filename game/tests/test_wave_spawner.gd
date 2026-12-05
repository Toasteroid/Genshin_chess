extends SceneTree
## P0-3 守卫：WaveDirector → WaveSpawner → BattleScenario/GridState。
## 覆盖 start 触发、8 邻逐圈找空格、失败不标记、清空触发下一波。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 波次生成适配器 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	# 目标出生格被全掩体挡住，必须扩到相邻格
	grid.set_cell_kind(Vector2i(10, 10), CellKind.Type.IMPASSABLE_COVER)
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "waves", "grid_size": [20, 20], "seed": 1, "units": [],
	}, balance, registry)
	_check("Scenario 装配无错误（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("adopt_grid", scenario.adopt_grid(grid))
	var director: WaveDirector = WaveDirector.new()
	_check("波次配置", director.setup_from_waves([
		{"id": 1, "trigger": {"type": "start"}, "units": [
			{"config": "fatui_guerrilla", "side": "ENEMY", "cell": [10, 10], "rank": "Normal"},
		]},
	]))
	var spawner: WaveSpawner = WaveSpawner.new()
	_check("Spawner 装配", spawner.setup(director, scenario, grid))
	var before: int = scenario.units.size()
	spawner.start()
	_check("start 波次生成 1 个单位", scenario.units.size() == before + 1)
	var spawned_at: Vector2i = grid.get_cell_of(scenario.units.back().unit_id)
	_check("出生格被占时扩到相邻格（%s）" % str(spawned_at),
		spawned_at != Vector2i(10, 10) and maxi(absi(spawned_at.x - 10), absi(spawned_at.y - 10)) == 1)
	_check("生成成功后 mark_spawned", director.spawned.has(1))

	# 边界情况（用户 2026-12-05）：新单位不能刷在尸体格上——尸体层在小人上面，
	# 刷上去就会把红叉盖在活人身上。blocked 里最靠近出生点的格子必须被跳过。
	var corpse_cell: Vector2i = WaveSpawner.find_spawn_cell(grid, Vector2i(5, 5))
	_check("空棋盘先找到出生格（%s）" % str(corpse_cell), corpse_cell.x >= 0)
	var next_cell: Vector2i = WaveSpawner.find_spawn_cell(grid, Vector2i(5, 5), [corpse_cell])
	_check("尸体格被跳过（%s != %s）" % [str(next_cell), str(corpse_cell)],
		next_cell.x >= 0 and next_cell != corpse_cell)

	# 单位死亡 -> tick 上报清空；第二波 wave_cleared 自动刷
	var first: UnitState = scenario.units.back()
	first.apply_damage(9999.0)
	director.waves.append({"id": 2, "trigger": {"type": "wave_cleared", "wave": 1},
		"trigger_type": "wave_cleared", "units": [
			{"config": "fatui_guerrilla", "side": "ENEMY", "cell": [15, 15], "rank": "Normal"},
		]})
	# 直接追加的 wave 没有经过 setup 校验，但 director._trigger_met 依赖 waves 数据
	spawner.tick(1)
	_check("清空后刷出第二波", scenario.units.size() == before + 2 and director.spawned.has(2))
	# turn 触发：不到回合不刷，到回合才刷
	director.waves.append({"id": 3, "trigger": {"type": "turn", "at": 3},
		"trigger_type": "turn", "units": [
			{"config": "fatui_guerrilla", "side": "ENEMY", "cell": [16, 16], "rank": "Normal"},
		]})
	spawner.tick(2)
	_check("turn 触发未到回合不刷", not director.spawned.has(3))
	spawner.tick(3)
	_check("turn 触发到回合刷出", director.spawned.has(3) and scenario.units.size() == before + 3)

	# 整图没有空格：失败且不 mark
	var blocked: GridState = GridState.new()
	blocked.set_grid_size(Vector2i(5, 5))
	for y: int in 5:
		for x: int in 5:
			blocked.set_cell_kind(Vector2i(x, y), CellKind.Type.IMPASSABLE_COVER)
	var scenario2: BattleScenario = BattleScenario.from_dict({
		"id": "blocked", "grid_size": [5, 5], "seed": 1, "units": [],
	}, balance, registry)
	scenario2.adopt_grid(blocked)
	var director2: WaveDirector = WaveDirector.new()
	director2.setup_from_waves([{"id": 1, "trigger": {"type": "start"}, "units": [
		{"config": "fatui_guerrilla", "side": "ENEMY", "cell": [2, 2], "rank": "Normal"},
	]}])
	var spawner2: WaveSpawner = WaveSpawner.new()
	spawner2.setup(director2, scenario2, blocked)
	spawner2.start()
	var failure_messages: Array = []
	spawner2.on_failed = func(message: String) -> void: failure_messages.append(message)
	# 重新跑一遍（失败时不会 mark，可重试），这次挂上回调
	spawner2.start()
	_check("无空格时失败并记录", spawner2.errors.size() > 0)
	_check("失败不 mark_spawned", not director2.spawned.has(1))
	_check("失败回调交给场景做 HUD 双通道（%d 次：%s）" % [failure_messages.size(), str(failure_messages)],
		failure_messages.size() >= 1 and str(failure_messages[0]).contains("波次 1 生成失败"))

	# 本波存活数（波次 HUD 用）
	var alive_first: int = spawner.alive_in_wave(1)
	_check("本波存活数只统计活着的（第 1 波已阵亡 → %d）" % alive_first, alive_first == 0)
	var alive_second: int = spawner.alive_in_wave(2)
	_check("第 2 波存活 1（%d）" % alive_second, alive_second == 1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
