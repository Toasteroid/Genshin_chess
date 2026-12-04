extends SceneTree
## 愚人众四单位标准数据守门：配置/装备/技能/Hediff 能被现有装配器读取。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 愚人众标准单位 ===")
	var expected: Dictionary = {
		"fatui_guerrilla": ["愚人众游击兵", "Normal", "support", 4],
		"fatui_line_infantry": ["愚人众线列军", "Normal", "strike", 4],
		"fatui_7thguard_captain": ["第七近卫军队长", "Elite", "shield", 9],
		"fatui_7thguard_arsonist": ["第七近卫军纵火者", "Elite", "strike", 8],
	}
	for id: String in expected.keys():
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % id)
		var meta: Array = expected[id]
		_check("%s 配置存在" % id, not cfg.is_empty())
		_check("%s 名称/位阶/定位正确" % id,
			str(cfg.get("name", "")) == meta[0] and str(cfg.get("rank", "")) == meta[1]
			and str(cfg.get("role", "")) == meta[2])
		_check("%s HP=%d" % [id, int(meta[3])], int((cfg.get("level1", {}) as Dictionary).get("HP", 0)) == int(meta[3]))
		_check("%s 敌人无 WILL" % id, int((cfg.get("level1", {}) as Dictionary).get("WILL", -1)) == 0)
		_check("%s 装备主/副武器" % id,
			str((cfg.get("equipment", {}) as Dictionary).get("main", "")) == "fatui_rifle"
			and str((cfg.get("equipment", {}) as Dictionary).get("side", "")) == "fatui_pistol")

	# 技能数据：精确瞄准 / 纵火狂 / 防御强化
	var aim_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_guerrilla.json")
	var aim: Dictionary = ConfigLoader.read_json("res://data/skills/" + str((aim_cfg.get("skills", []) as Array)[0]) + ".json")
	_check("游击兵精确瞄准 CD5/0AP/自身",
		int(aim.get("cd", 0)) == 5 and int(aim.get("ap", -1)) == 0 and str(aim.get("targets", "")) == "self")
	var fire_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_7thguard_arsonist.json")
	var fire: Dictionary = ConfigLoader.read_json("res://data/skills/" + str((fire_cfg.get("skills", []) as Array)[0]) + ".json")
	_check("纵火狂 CD4/射程3/燃烧/Hediff",
		int(fire.get("cd", 0)) == 4 and int(fire.get("range", 0)) == 3
		and str(fire.get("effect", "")) == "burning" and bool(fire.get("end_turn", false)))
	var def_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_7thguard_captain.json")
	var def_skill: Dictionary = ConfigLoader.read_json("res://data/skills/" + str((def_cfg.get("skills", []) as Array)[0]) + ".json")
	_check("防御强化 CD5/2目标/DEF Hediff",
		int(def_skill.get("cd", 0)) == 5 and str(def_skill.get("hediff", "")) == "fatui_defense")

	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载 fatui_rifle / fatui_pistol",
		registry.load_all() and registry.has_definition("fatui_rifle") and registry.has_definition("fatui_pistol"))
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载 fatui_aim / fatui_defense",
		hediffs.load_all() and hediffs.has_definition("fatui_aim") and hediffs.has_definition("fatui_defense"))

	var balance: CombatBalance = CombatBalance.load_from()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "fatui_equipment", "grid_size": [20, 20], "seed": 1,
		"units": [
			{"unit_id": 1, "config": "fatui_guerrilla", "side": "ENEMY", "cell": [1, 1]},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [2, 1]},
			{"unit_id": 3, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [3, 1]},
			{"unit_id": 4, "config": "fatui_7thguard_arsonist", "side": "ENEMY", "cell": [4, 1]},
		],
	}, balance, registry)
	_check("四单位装配无错误（%s）" % str(scenario.errors), not scenario.has_errors())
	for unit_id: int in [1, 2, 3, 4]:
		_check("u%d 主武器来自装备配置" % unit_id, scenario.main_weapon_of(unit_id) != null)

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
