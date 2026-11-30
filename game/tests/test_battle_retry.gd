extends SceneTree
## 章节快照（失败重试 B 方案）核心守卫：单位状态/站位、靶子、波次状态可回填。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 章节快照 / 失败重试 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "snapshot", "grid_size": [12, 10], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 5], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var grid: GridState = scenario.grid
	var targets: TargetState = TargetState.new()
	targets.setup([{"cell": [3, 3], "hp": 1}, {"cell": [4, 4], "hp": 1}])
	scenario.targets = targets
	var director: WaveDirector = WaveDirector.new()
	director.spawned.append(1)
	director.cleared.append(0)
	director.mark_flow_started()

	var unit: UnitState = scenario.unit_by_id(1)
	unit.set_ap(2)
	var snapshot: Dictionary = BattleSnapshot.capture(scenario, grid, director, null, "wave_1")
	_check("快照含章节/单位/靶子/波次", str(snapshot.get("chapter", "")) == "wave_1"
		and (snapshot["units"] as Array).size() == 2
		and not (snapshot["targets"] as Dictionary).is_empty()
		and not (snapshot["waves"] as Dictionary).is_empty())

	# 制造偏差：掉血、移动、打靶、推进波次
	unit.apply_direct_hp_loss(2)
	grid.remove_unit(1)
	grid.place_unit(1, Vector2i(7, 7))
	targets.damage(Vector2i(3, 3))
	director.mark_flow_started()
	director.mark_spawned(0)

	var errors: Array[String] = BattleSnapshot.apply(
		snapshot, scenario, grid, director, null, Callable(hediffs, "get_definition"))
	_check("回填无错误（%s）" % str(errors), errors.is_empty())
	_check("HP 回填（%d）" % unit.get_hp(), unit.get_hp() == unit.get_max_hp())
	_check("站位回填（%s）" % str(grid.get_cell_of(1)), grid.get_cell_of(1) == Vector2i(2, 2))
	_check("靶子回填（%d 个）" % targets.remaining(), targets.remaining() == 2)
	_check("波次回填（spawned=%s）" % str(director.spawned), director.spawned == [1])

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
