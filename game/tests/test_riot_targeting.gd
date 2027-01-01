extends SceneTree
## 第六章作乱：可破坏道具选格（ClickRouter allow_prop）+ 关卡装配把 tier/score 带进 TargetState。

const ClickRouterClass = preload("res://scripts/ui/battle/click_router.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 第六章作乱：目标选格与关卡装配 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var data: Dictionary = {
		"id": "riot_probe", "grid_size": [12, 12], "seed": 7,
		"units": [{"unit_id": 1, "side": "PLAYER", "config": "maxim", "cell": [5, 5]}],
		"targets": [
			{"cell": [4, 4], "hp": 10, "tier": "A", "score": 13},
			{"cell": [6, 5], "hp": 2, "tier": "D", "score": 3},
			{"cell": [5, 8], "hp": 1, "tier": "E", "score": 2},
		],
	}
	var scenario: BattleScenario = BattleScenario.from_dict(data, balance, registry)
	_check("装配无错（%s）" % str(scenario.errors), not scenario.has_errors())
	var targets: TargetState = scenario.targets
	_check("TargetState 读入 tier/score（A=%s/%d）" % [targets.tier(Vector2i(4, 4)), targets.score_of(Vector2i(4, 4))],
		targets.tier(Vector2i(4, 4)) == "A" and targets.score_of(Vector2i(4, 4)) == 13
		and targets.hp(Vector2i(4, 4)) == 10)
	var grid: GridState = scenario.grid
	var selection: SelectionState = SelectionState.new()
	selection.begin_skill_target(1, &"riot_wild_strike", 1, 1, false, false, false, false, false, false, true)
	var hit: ClickRouter.Result = ClickRouterClass.decide(Vector2i(4, 4), grid, scenario, selection, null)
	_check("allow_prop：点相邻高价值物品格 → SKILL_TARGET（%s unit=%d）" %
		[ClickRouterClass.pick_name(hit.pick), hit.unit_id],
		hit.pick == ClickRouterClass.Pick.SKILL_TARGET and hit.unit_id == -1)
	var far: ClickRouter.Result = ClickRouterClass.decide(Vector2i(5, 8), grid, scenario, selection, null)
	_check("allow_prop：射程外（距离 3）的靶子不选（%s）" % ClickRouterClass.pick_name(far.pick),
		far.pick != ClickRouterClass.Pick.SKILL_TARGET)
	var empty_cell: ClickRouter.Result = ClickRouterClass.decide(Vector2i(5, 6), grid, scenario, selection, null)
	_check("allow_prop：相邻空格不选（%s）" % ClickRouterClass.pick_name(empty_cell.pick),
		empty_cell.pick != ClickRouterClass.Pick.SKILL_TARGET)
	# 未开 allow_prop：同一靶子格不进入 SKILL_TARGET
	selection.begin_skill_target(1, &"some_other_skill", 1, 1)
	var plain: ClickRouter.Result = ClickRouterClass.decide(Vector2i(4, 4), grid, scenario, selection, null)
	_check("未开 allow_prop：道具格不会被技能选中（%s）" % ClickRouterClass.pick_name(plain.pick),
		plain.pick != ClickRouterClass.Pick.SKILL_TARGET)
	# 开 allow_prop 且目标格有单位时优先按道具格处理（高价值物品可通行）
	grid.place_unit(2, Vector2i(6, 5))
	scenario._by_id[2] = UnitState.new()
	scenario._by_id[2].setup(2, UnitState.Side.PLAYER, {"level1": {"HP": 10, "MOTIVE": 50}, "level2": {}})
	selection.begin_skill_target(1, &"riot_wild_strike", 1, 1, false, false, false, false, false, false, true)
	var occupied: ClickRouter.Result = ClickRouterClass.decide(Vector2i(6, 5), grid, scenario, selection, null)
	_check("allow_prop：道具格上站着单位也按道具选格（%s unit=%d）" %
		[ClickRouterClass.pick_name(occupied.pick), occupied.unit_id],
		occupied.pick == ClickRouterClass.Pick.SKILL_TARGET and occupied.unit_id == -1)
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
