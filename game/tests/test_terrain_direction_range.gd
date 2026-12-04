extends SceneTree
## 地形战术方向选择：正上/下/左/右 1~2 格，且 2 格也真的会推敌人/扣血。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 地形战术方向 2 格 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "terrain_range", "grid_size": [12, 9], "seed": 11,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [3, 3], "main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 3], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var selection: SelectionState = SelectionState.new()
	selection.begin_skill_direction(1, &"alyosha_terrain", 2)
	var r2: ClickRouter.Result = ClickRouter.decide(
		Vector2i(5, 3), scenario.grid, scenario, selection, MoveRange.new())
	_check("第二格可点入 SKILL_DIRECTION", r2.pick == ClickRouter.Pick.SKILL_DIRECTION)
	var r3: ClickRouter.Result = ClickRouter.decide(
		Vector2i(6, 3), scenario.grid, scenario, selection, MoveRange.new())
	_check("第三格不可点", r3.pick != ClickRouter.Pick.SKILL_DIRECTION)
	var diagonal: ClickRouter.Result = ClickRouter.decide(
		Vector2i(5, 4), scenario.grid, scenario, selection, MoveRange.new())
	_check("斜向不可点", diagonal.pick != ClickRouter.Pick.SKILL_DIRECTION)
	var actor: UnitState = scenario.unit_by_id(1)
	actor.set_ap(2)
	var action: TerrainTacticAction = TerrainTacticAction.new(
		actor, Vector2i(2, 0), scenario.grid, scenario.units, DeterministicRng.new(9), [],
		null, 6, 2)
	action.step()
	_check("长度 2 的方向会归一化后命中敌人", action.pushed.size() == 1)
	var kinds: Array[String] = []
	for event: BattleEvent in action.events:
		kinds.append(BattleEvent.kind_name(event.kind))
	_check("击退事件进入表现层（%s）" % str(kinds),
		kinds.has("MOVED") and kinds.has("DAMAGE"))
	if action.pushed.size() == 1:
		var info: Dictionary = action.pushed[0]
		var tiles: int = int(info["tiles"])
		_check("击退 1~6 格（%d）" % tiles, tiles >= 1 and tiles <= 6)
		_check("伤害 = 2×格数（%d = %d）" % [int(info["damage"]), tiles * 2],
			int(info["damage"]) == tiles * 2)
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
