extends SceneTree
## 居高临下：打靶场，主/副武器都必须消耗飞行次数。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 居高临下：靶场主/副武器消耗次数 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "takeoff_targets", "grid_size": [12, 8], "seed": 9,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2],
				"main_weapon": "sniper_01", "side_weapon": "standard_pistol"},
		],
		"targets": [{"cell": [6, 2], "hp": 9}, {"cell": [7, 2], "hp": 9}],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var actor: UnitState = scenario.unit_by_id(1)
	actor.set_flying(3)
	_check("起始 3 次", actor.flying_shots_left() == 3)
	actor.set_ap(2)
	var main_shot: TargetShotAction = TargetShotAction.new(
		actor, Vector2i(6, 2), scenario.targets, [], ApEconomy.free_action(), "main",
		scenario.main_weapon_of(1), scenario.grid.get_cell_of(1),
		Callable(scenario.grid, "cell_kind_at"))
	main_shot.step()
	_check("主武器打靶成功", main_shot.fired and main_shot.rejected_reason.is_empty())
	_check("主武器打靶消耗飞行次数（剩 %d）" % actor.flying_shots_left(),
		actor.flying_shots_left() == 2)
	actor.set_ap(2)
	var side_shot: TargetShotAction = TargetShotAction.new(
		actor, Vector2i(7, 2), scenario.targets, [], ApEconomy.free_action(), "secondary",
		scenario.side_weapon_of(1), scenario.grid.get_cell_of(1),
		Callable(scenario.grid, "cell_kind_at"))
	side_shot.step()
	_check("副武器打靶成功", side_shot.fired and side_shot.rejected_reason.is_empty())
	_check("副武器打靶消耗飞行次数（剩 %d）" % actor.flying_shots_left(),
		actor.flying_shots_left() == 1)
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
