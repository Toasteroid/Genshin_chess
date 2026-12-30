extends SceneTree
## vol5 愚人众工程兵（fatui_meteorology）【百折不挠的至冬人】：
##   · 数据面 = data/reactions/fatui_tenacious_winter.json（module=counter_fire / points=[DAMAGE_DEALT] / params.trigger=damaged）
##   · 语义（doc/关卡说明/复仇者们/新增敌人单位（小型）.md）：受到伤害后若来源处于自身近战范围内，立刻进行一次近战攻击
##   · 复用现有 CounterFireModule + AttackAction（统一开火链），不新增第二条反击链（AGENTS §12.4 / §15）

const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")

const REACTION_ID: String = "fatui_tenacious_winter"
const UNIT_ID: String = "fatui_meteorology"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _weapons: WeaponRegistry = null
var _hediffs: HediffRegistry = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol5 工程兵【百折不挠的至冬人】（受伤后近战反击） ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_reaction_data()
	_test_unit_data()
	_test_counter_adjacent()
	_test_no_counter_out_of_melee()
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


func _test_reaction_data() -> void:
	var data: Dictionary = ConfigLoader.read_json("res://data/reactions/%s.json" % REACTION_ID)
	_check("反应定义文件存在：%s.json" % REACTION_ID, not data.is_empty())
	_check("反应 id / module = counter_fire（复用既有模块，不新建模块类）",
		str(data.get("id", "")) == REACTION_ID and str(data.get("module", "")) == "counter_fire")
	var points: Array = data.get("points", []) as Array
	_check("插入点只有 DAMAGE_DEALT（%s）" % str(points), points.size() == 1 and str(points[0]) == "DAMAGE_DEALT")
	var params: Dictionary = data.get("params", {}) as Dictionary
	_check("params.trigger = damaged（数据开关，不是新模块）", str(params.get("trigger", "")) == "damaged")
	_check("passive = true（常驻被动，无需开启）", bool(data.get("passive", false)))
	var index: Dictionary = ConfigLoader.read_json("res://data/reactions/_index.json")
	_check("反应索引已登记 %s" % REACTION_ID, (index.get("ids", []) as Array).has(REACTION_ID))


func _test_unit_data() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("单位配置存在：%s.json" % UNIT_ID, not cfg.is_empty())
	var l1: Dictionary = cfg.get("level1", {}) as Dictionary
	var l2: Dictionary = cfg.get("level2", {}) as Dictionary
	_check("属性取自设计文档：HP4 / SPEED4 / SHOOT0.45 / STRIKE0.45 / MOTIVE82",
		int(l1.get("HP", -1)) == 4 and int(l1.get("SPEED", -1)) == 4
		and absf(float(l1.get("SHOOT", -1.0)) - 0.45) < 0.001
		and absf(float(l1.get("STRIKE", -1.0)) - 0.45) < 0.001
		and int(l1.get("MOTIVE", -1)) == 82)
	_check("DEF3 / SHIELD8 / ARMOR0",
		int(l2.get("DEF", -1)) == 3 and int(l2.get("SHIELD", -1)) == 8 and int(l2.get("ARMOR", -1)) == 0)
	var equipment: Dictionary = cfg.get("equipment", {}) as Dictionary
	_check("主武器 sword_01（文档的 gladius 按用户口径复用 sword_01）/ 副武器 fatui_pistol",
		str(equipment.get("main", "")) == "sword_01" and str(equipment.get("side", "")) == "fatui_pistol")
	_check("reactions = [%s]" % REACTION_ID, (cfg.get("reactions", []) as Array) == [REACTION_ID])
	_check("位阶 Elite / role support", str(cfg.get("rank", "")) == "Elite" and str(cfg.get("role", "")) == "support")


func _build(attacker_config: String, attacker_weapon: String, attacker_cell: Vector2i, enemy_cell: Vector2i) -> Dictionary:
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_tenacious_probe", "grid_size": [14, 14], "seed": 5,
		"units": [
			{"unit_id": 1, "config": attacker_config, "side": "PLAYER",
				"cell": [attacker_cell.x, attacker_cell.y], "main_weapon": attacker_weapon},
			{"unit_id": 2, "config": UNIT_ID, "side": "ENEMY", "cell": [enemy_cell.x, enemy_cell.y]},
		],
	}, _balance, _weapons)
	scenario.hediff_lookup = Callable(_hediffs, "get_definition")
	return {"scenario": scenario, "session": scenario.make_session()}


func _has_reaction(session, owner_id: int) -> bool:
	for raw: Variant in session.reaction_modules():
		var module: ReactionModule = raw as ReactionModule
		if module != null and str(module.definition_id) == REACTION_ID \
				and module.owner_unit() != null and module.owner_unit().unit_id == owner_id:
			return true
	return false


func _shots_by(events: Array, shooter_id: int, target_id: int) -> int:
	var n: int = 0
	for raw: Variant in events:
		var e: BattleEvent = raw as BattleEvent
		if e != null and e.kind == BattleEvent.Kind.SHOT_RESOLVED and e.unit_id == shooter_id and e.other_id == target_id:
			n += 1
	return n


func _test_counter_adjacent() -> void:
	var built: Dictionary = _build("maxim", "sword_01", Vector2i(5, 5), Vector2i(6, 5))
	var scenario: BattleScenario = built["scenario"]
	var session = built["session"]
	_check("装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("战斗开始即登记工程兵的【百折不挠的至冬人】模块（被动常驻）", _has_reaction(session, 2))
	session.advance()
	_check("轮到玩家（u%d）" % (session.current_unit().unit_id if session.current_unit() != null else -1),
		session.current_unit() != null and session.current_unit().unit_id == 1)
	var player: UnitState = scenario.unit_by_id(1)
	var enemy: UnitState = scenario.unit_by_id(2)
	session.drain_events()
	var attack: AttackAction = AttackAction.new(
		player, enemy, scenario.main_weapon_of(1),
		scenario.grid.get_cell_of(1), scenario.grid.get_cell_of(2), false,
		Callable(scenario.grid, "cell_kind_at"), _balance, session.rng, session.event_sink(),
		ApEconomy.free_action(), false)
	_check("提交玩家近战攻击（相邻 1 格）", session.submit(attack))
	session.advance()
	var events: Array = session.drain_events()
	var player_shots: int = _shots_by(events, 1, 2)
	var counter_shots: int = _shots_by(events, 2, 1)
	_check("玩家开火 1 次（%d）" % player_shots, player_shots >= 1)
	_check("工程兵立刻反击 1 次（SHOT_RESOLVED u2→u1 = %d）" % counter_shots, counter_shots == 1)
	_check("反击不消耗 AP（工程兵 AP 仍为 %d）" % enemy.get_ap(), enemy.get_ap() == 2)


func _test_no_counter_out_of_melee() -> void:
	var built: Dictionary = _build("fatui_line_infantry", "fatui_rifle", Vector2i(5, 5), Vector2i(8, 5))
	var scenario: BattleScenario = built["scenario"]
	var session = built["session"]
	_check("远距离装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	session.advance()
	var player: UnitState = scenario.unit_by_id(1)
	var enemy: UnitState = scenario.unit_by_id(2)
	session.drain_events()
	var attack: AttackAction = AttackAction.new(
		player, enemy, scenario.main_weapon_of(1),
		scenario.grid.get_cell_of(1), scenario.grid.get_cell_of(2), false,
		Callable(scenario.grid, "cell_kind_at"), _balance, session.rng, session.event_sink(),
		ApEconomy.free_action(), false)
	_check("提交玩家步枪攻击（距离 3 格）", session.submit(attack))
	session.advance()
	var events: Array = session.drain_events()
	var counter_shots: int = _shots_by(events, 2, 1)
	_check("来源不在近战范围内 → 不反击（SHOT_RESOLVED u2→u1 = %d）" % counter_shots, counter_shots == 0)
