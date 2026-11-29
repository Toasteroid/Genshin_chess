extends SceneTree
## 友军单位数据守卫：维萨戈（第一波）/ 帕拉萨提（第二波）
## 数值必须与 doc/人物技能/精英NPC/*.md 一致；数据必须能装配、能生成、能进名册。

const LEVEL: String = "res://data/maps/fairy_village_01.json"
const EXPECTED: Dictionary = {
	"visage": {"HP": 6, "SPEED": 6, "SHOOT": 0.27, "STRIKE": 0.88, "WILL": 94, "MOTIVE": 102, "DEF": 4},
	"prasatige": {"HP": 7, "SPEED": 7, "SHOOT": 0.24, "STRIKE": 0.37, "WILL": 69, "MOTIVE": 92, "DEF": 7},
}

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 友军单位（维萨戈 / 帕拉萨提）===")
	for config: String in EXPECTED.keys():
		var path: String = "res://data/units/%s.json" % config
		_check("%s 单位数据存在" % config, ResourceLoader.exists(path))
		var unit: Dictionary = ConfigLoader.read_json(path)
		var want: Dictionary = EXPECTED[config]
		var ok: bool = true
		var detail: Array[String] = []
		for key: String in want.keys():
			var got: float = float((unit.get("level1", {}) as Dictionary).get(key, (unit.get("level2", {}) as Dictionary).get(key, -1.0)))
			# level1 里没有的（DEF）从 level2 取
			if key == "DEF":
				got = float((unit.get("level2", {}) as Dictionary).get("DEF", -1.0))
			if absf(got - float(want[key])) > 0.001:
				ok = false
				detail.append("%s=%s(应 %s)" % [key, str(got), str(want[key])])
		_check("%s 数值与 md 一致（%s）" % [config, ", ".join(detail)], ok)
		_check("%s 主武器是单手剑" % config, str((unit.get("equipment", {}) as Dictionary).get("main", "")) == "sword_01")
		_check("%s 至少录入 3 个技能文本" % config, (unit.get("skills", []) as Array).size() >= 3)

	# 友军由**剧本 spawn_unit** 入场（不进波次数据）：验证装配路径可用
	var raw: Dictionary = ConfigLoader.read_json(LEVEL)
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(LEVEL, balance, registry)
	_check("关卡装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var grid: GridState = MapLoader.load_grid(MapData.from_json(LEVEL))
	_check("adopt_grid", scenario.adopt_grid(grid))
	var before: int = scenario.units.size()
	var visage_entry: Dictionary = {
		"unit_id": 11, "config": "visage", "side": "PLAYER", "cell": [48, 42], "main_weapon": "sword_01",
	}
	var visage: UnitState = scenario.spawn_unit(visage_entry, Vector2i(48, 42))
	_check("剧本 spawn 维萨戈成功（%s）" % str(scenario.errors), visage != null)
	_check("维萨戈是我方、带单手剑", visage != null and visage.side == UnitState.Side.PLAYER
		and scenario.main_weapon_of(visage.unit_id) != null and scenario.main_weapon_of(visage.unit_id).definition.id == "sword_01")
	var prasatige_entry: Dictionary = {
		"unit_id": 12, "config": "prasatige", "side": "PLAYER", "cell": [50, 42], "main_weapon": "sword_01",
	}
	var prasatige: UnitState = scenario.spawn_unit(prasatige_entry, Vector2i(50, 42))
	_check("剧本 spawn 帕拉萨提成功", prasatige != null)
	_check("场上多了两个友军（%d → %d）" % [before, scenario.units.size()], scenario.units.size() == before + 2)

	# 编辑器名册里能看到两个友军
	var roster: Dictionary = ConfigLoader.read_json("res://data/mapgen/unit_roster.json")
	var roster_units: Array = roster.get("units", []) as Array
	var configs: Array = roster_units.map(func(u: Dictionary) -> String: return str(u.get("config", "")))
	_check("名册含 visage / prasatige", "visage" in configs and "prasatige" in configs)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _find_config(scenario: BattleScenario, name: String) -> UnitState:
	for unit: UnitState in scenario.units:
		if scenario.name_of(unit.unit_id) == name:
			return unit
	return null


func _unused_kill_enemies(scenario: BattleScenario) -> void:
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			unit.apply_direct_hp_loss(unit.get_hp() + 999)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
