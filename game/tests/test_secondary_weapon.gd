extends SceneTree
## 副武器（standard_pistol）守卫：
## ① 数据：阿廖莎有副武器；② 动作层：副武器打靶/打人只花 1 AP 且不结束回合；
## ③ 真场景：Shift+点靶子 = 副武器射击（AP 1、靶子掉、剧本 weapon_fired 记录 secondary）。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 副武器 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()

	# ① 数据：关卡里的阿廖莎带副武器
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/%s.json" % LEVEL)
	var scenario: BattleScenario = BattleScenario.from_json("res://data/maps/%s.json" % LEVEL, balance, registry)
	_check("战场装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var side: WeaponState = scenario.side_weapon_of(1)
	_check("阿廖莎有副武器（%s）" % ("无" if side == null else side.definition.id),
		side != null and side.definition.id == "standard_pistol")
	_check("主武器仍是狙击枪", scenario.main_weapon_of(1).definition.id == "sniper_01")

	# ② 动作层：副武器打靶 1 AP、不结束回合
	var session: BattleSession = scenario.make_session()
	session.set_victory_enabled(false)
	session.begin()
	session.advance()
	var actor: UnitState = session.current_unit()
	_check("轮到我方（u%d, AP %d）" % [actor.unit_id if actor != null else -1, actor.get_ap() if actor != null else -1],
		actor != null and actor.unit_id == 1)
	_check("开局满 AP", actor.get_ap() == 2)
	var target_cell: Vector2i = Vector2i(int(level["targets"][0]["cell"][0]), int(level["targets"][0]["cell"][1]))
	var events: Array = []
	var shot: TargetShotAction = TargetShotAction.new(
		actor, target_cell, scenario.targets, events, ApEconomy.fixed_cost(1, false), "secondary",
		scenario.side_weapon_of(actor.unit_id), scenario.grid.get_cell_of(actor.unit_id),
		Callable(scenario.grid, "cell_kind_at"))
	session.submit(shot)
	session.advance()
	_check("副武器射击成功", shot.fired and shot.destroyed_now)
	_check("只花 1 AP（剩 %d）" % actor.get_ap(), actor.get_ap() == 1)
	_check("槽位记录为 secondary", shot.slot == "secondary")
	_check("回合没有结束（当前单位仍是 u1）", session.current_unit() != null and session.current_unit().unit_id == 1)

	# 主武器仍是「全部 AP + 结束回合」：用同一把枪打第二个靶子做对照
	var second_cell: Vector2i = Vector2i(int(level["targets"][1]["cell"][0]), int(level["targets"][1]["cell"][1]))
	var main_shot: TargetShotAction = TargetShotAction.new(actor, second_cell, scenario.targets, [],
		ApEconomy.all_remaining(), "main", scenario.main_weapon_of(actor.unit_id),
		scenario.grid.get_cell_of(actor.unit_id), Callable(scenario.grid, "cell_kind_at"))
	main_shot.step()
	_check("主武器打靶花掉全部 AP（剩 %d）" % actor.get_ap(), actor.get_ap() == 0)

	# ③ 真场景：Shift+点靶子 = 副武器射击
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(4)
	_check("场景进入我方回合", scene.session.current_unit() != null and scene.session.current_unit().unit_id == 1)
	# 把阿廖莎放到靶子旁边（省去走路），再点自己选中
	_check("阿廖莎能站到靶子旁", scene.grid.place_unit(1, Vector2i(29, 72)))
	await _frames(2)
	scene.intents.on_click(Vector2i(29, 72))
	await _frames(2)
	var ap_before: int = scene.session.current_unit().get_ap()
	var targets_before: int = scene.scenario.targets.remaining()
	# Shift+点靶子：第一下只瞄准，第二下才开火
	scene.intents.on_click(Vector2i(28, 72), true)
	await _frames(3)
	_check("首次 Shift 点击只瞄准（靶子还在 %d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == targets_before)
	scene.intents.on_click(Vector2i(28, 72), true)
	await _frames(10)
	_check("Shift+点靶子打掉了靶子（%d → %d）" % [targets_before, scene.scenario.targets.remaining()],
		scene.scenario.targets.remaining() == targets_before - 1)
	_check("副武器只花 1 AP（%d → %d）" % [ap_before, scene.session.current_unit().get_ap() if scene.session.current_unit() != null else -1],
		scene.session.current_unit() != null and scene.session.current_unit().get_ap() == maxi(0, ap_before - 1))
	_check("剧本记录到 secondary 开火", scene.story_adapter.weapon_fired(1, "secondary"))
	_check("回合没有结束", scene.session.current_unit() != null and scene.session.current_unit().unit_id == 1)

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
