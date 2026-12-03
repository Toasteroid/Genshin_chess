extends SceneTree
## 居高临下：必须走真实 AttackAction 三次开火，而不是直接调用 consume_flying_shot。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 居高临下：真实开火 3 次 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "high_ground_fire", "grid_size": [12, 9], "seed": 41,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 3], "main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [5, 3],
				"main_weapon": "fatui_rifle", "level1_override": {"HP": 999}},
		],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var actor: UnitState = scenario.unit_by_id(1)
	var enemy: UnitState = scenario.unit_by_id(2)
	_check("高 HP 测试配置生效", enemy.get_max_hp() >= 999)
	actor.set_ap(2)
	var takeoff: HediffDefinition = hediffs.get_definition("alyosha_takeoff")
	_check("起飞 Hediff 定义存在", takeoff != null)
	var hg: HighGroundAction = HighGroundAction.new(actor, [], 3, null, takeoff)
	hg.step()
	_check("进入飞行", actor.is_flying())
	_check("起飞 Hediff 剩余 3 次", actor.get_hediff("alyosha_takeoff") != null
		and actor.get_hediff("alyosha_takeoff").remaining_turns == 3)
	actor.advance_hediff_turns_by_one()
	_check("过回合不扣起飞次数（仍是 3 次）",
		actor.get_hediff("alyosha_takeoff") != null
		and actor.get_hediff("alyosha_takeoff").remaining_turns == 3)
	for i: int in 3:
		actor.set_ap(2)
		var atk: AttackAction = AttackAction.new(
			actor, enemy, scenario.main_weapon_of(1),
			scenario.grid.get_cell_of(1), scenario.grid.get_cell_of(2), false,
			Callable(scenario.grid, "cell_kind_at"), balance,
			DeterministicRng.new(100 + i), [], ApEconomy.free_action(), false)
		atk.step()
		_check("第 %d 次真实开火后仍在飞" % (i + 1) if i < 2 else "第 3 次真实开火后落地",
			actor.is_flying() if i < 2 else not actor.is_flying())
		if i < 2:
			_check("第 %d 次后起飞 Hediff 剩 %d" % [i + 1, actor.flying_shots_left()],
				actor.get_hediff("alyosha_takeoff") != null
				and actor.get_hediff("alyosha_takeoff").remaining_turns == actor.flying_shots_left())
		else:
			_check("第 3 次后起飞 Hediff 立即移除", not actor.has_hediff("alyosha_takeoff"))
	_check("3 次后 Hediff 已移除", not actor.has_hediff("alyosha_takeoff"))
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
