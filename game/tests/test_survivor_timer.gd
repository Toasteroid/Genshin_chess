extends SceneTree
## 第二关救援的内容计时（B2）：
##   ① 幸存者按**大回合**递减（不排行动轴也能倒计时），被抱在怀里时冻结；
##   ② 全部死光 / 全部救走 = 已解决；
##   ③ 抱着走进撤离区 -> 幸存者撤离 + 计数 +1，怀里清空；
##   ④ 装饰性巡逻每大回合沿路线走 stride 格，被挡住就停并留痕。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 幸存者计时 / 撤离区 / 巡逻 ===")
	_test_timer()
	_test_extraction_logic()
	await _test_scene_entry()
	_quit()


func _make_scenario() -> BattleScenario:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var level: Dictionary = {
		"id": "probe_survivors",
		"grid_size": [16, 12],
		"seed": 11,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "", "side_weapon": ""},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [4, 2], "dying_in": 2},
			{"unit_id": 3, "config": "alyosha", "side": "PLAYER", "cell": [6, 2], "dying_in": 5},
			{"unit_id": 4, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [0, 0],
				"patrol": {"path": [[0, 0], [1, 0], [2, 0], [3, 0]], "stride": 2, "start": 0}},
		],
		"extraction": [[10, 8], [10, 9], [11, 8], [11, 9]],
	}
	return BattleScenario.from_dict(level, balance, registry)


## ① 计时：大回合递减 + 被抱冻结
func _test_timer() -> void:
	var scenario: BattleScenario = _make_scenario()
	_check("场景装配没有报错（%s）" % str(scenario.errors), scenario.errors.is_empty())
	if scenario.has_errors():
		return
	var session: BattleSession = scenario.make_session()
	var unit2: UnitState = scenario.unit_by_id(2)
	var unit3: UnitState = scenario.unit_by_id(3)
	_check("幸存者字段从数据读进来（%d / %d）" % [unit2.survivor_turns_left(), unit3.survivor_turns_left()],
		unit2.survivor_turns_left() == 2 and unit3.survivor_turns_left() == 5)
	_check("非幸存者不会参与（u1）", not scenario.unit_by_id(1).is_survivor())

	# 被抱着时冻结：直接标记抱人关系（等价于抱起动作的结果）
	unit3.set_carried_by(1)
	session._start_new_round()
	_check("抱在怀里的人不倒数（%d）" % unit3.survivor_turns_left(), unit3.survivor_turns_left() == 5)
	_check("没被抱的人正常倒数（%d）" % unit2.survivor_turns_left(), unit2.survivor_turns_left() == 1)
	_check("还有幸存者没被解决", not SurvivorTimer.all_resolved(session.units))
	session._start_new_round()
	_check("倒数到 0 就死（u2）", unit2.is_dead())
	_check("死掉的幸存者进尸体场", session.corpses != null)
	unit3.set_carried_by(-1)
	for i: int in 5:
		session._start_new_round()
	_check("全部解决后 all_resolved", SurvivorTimer.all_resolved(session.units))
	_check("剩下没被解决的 = 0（%d）" % SurvivorTimer.remaining(session.units),
		SurvivorTimer.remaining(session.units) == 0)
	_check("救走数量为 0（都是死掉的）", SurvivorTimer.rescued(session.units) == 0)

	# ② 巡逻：每大回合沿路线走 stride 格
	var patrol_unit: UnitState = scenario.unit_by_id(4)
	var cell_after: Vector2i = scenario.grid.get_cell_of(4)
	print("  .. 巡逻单位走了 %d 个回合后站在 %s" % [session.round_number(), str(cell_after)])
	_check("巡逻单位沿路线前进（%s）" % str(cell_after), cell_after != Vector2i(0, 0))
	_check("巡逻路线计划读到了（%d 点）" % scenario.patrol_plan_of(4).get("path", []).size(),
		(scenario.patrol_plan_of(4).get("path", []) as Array).size() == 4)


## ③ 撤离区：逻辑层
func _test_extraction_logic() -> void:
	var scenario: BattleScenario = _make_scenario()
	var cells: Array[Vector2i] = scenario.extraction_cells()
	_check("撤离区格子读到了（%d 格）" % cells.size(), cells.size() == 4)
	var carrier: UnitState = scenario.unit_by_id(1)
	var survivor: UnitState = scenario.unit_by_id(3)
	carrier.set_carrying(survivor.unit_id)
	survivor.set_carried_by(carrier.unit_id)
	var rescued: int = ExtractionZone.try_extract(carrier, scenario.units, cells, Vector2i(2, 2))
	_check("不在撤离区里不撤（%d）" % rescued, rescued < 0)
	rescued = ExtractionZone.try_extract(carrier, scenario.units, cells, Vector2i(10, 8))
	_check("走进撤离区就撤走（u%d）" % rescued, rescued == survivor.unit_id)
	_check("幸存者标记为已撤离", survivor.is_retreating())
	_check("抱人者腾出手", carrier.carrying_id() < 0)
	_check("救走计数 = 1", SurvivorTimer.rescued(scenario.units) == 1)


## ④ 真实入口：场景里走出一步 -> 撤离区计数 +1 + 视图同步
func _test_scene_entry() -> void:
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(8)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(6)

	var carrier: UnitState = null
	var survivor: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER or unit.is_scripted_idle():
			continue
		if scene.grid.get_cell_of(unit.unit_id).x < 0:
			continue
		if carrier == null:
			carrier = unit
		elif survivor == null:
			survivor = unit
	_check("找到抱起者与幸存者（前置）", carrier != null and survivor != null)
	if carrier == null or survivor == null:
		scene.queue_free()
		return
	# 造一个撤离区：就在抱起者脚下（等价于关卡 JSON 的 extraction 段；真实数据由 B4/B5 落盘）
	var here: Vector2i = scene.grid.get_cell_of(carrier.unit_id)
	var exit_cells: Array[Vector2i] = [here]
	scene.extraction_cells = exit_cells
	survivor.set_survivor_turns_left(3)
	carrier.set_carrying(survivor.unit_id)
	survivor.set_carried_by(carrier.unit_id)
	scene.grid.remove_unit(survivor.unit_id)
	scene.unit_views.sync_carry(scene.scenario)
	scene._on_moved(carrier.unit_id, 1)
	await _frames(3)
	_check("场景里撤离成功（计数 %d）" % scene.session.rescued_count(), scene.session.rescued_count() == 1)
	_check("幸存者已撤离（is_retreating）", survivor.is_retreating())
	_check("怀里清空", carrier.carrying_id() < 0)
	_check("撤离的视图被移除（表现层）", not scene.unit_views.views.has(survivor.unit_id))

	scene.queue_free()
	await _frames(1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
