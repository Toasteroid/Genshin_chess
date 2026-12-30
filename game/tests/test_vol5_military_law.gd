extends SceneTree
## vol5 愚人众指挥官【军法】（模块清单 §3.8）：被动 —— 被心控的友方单位立刻被处决（真实伤害 = 当前生命值，绕盾/甲）。
## 触发点唯一 = ControlAction 控制成功；执行者 = 目标同阵营里带 military_law 被动的活跃单位。

const ControlActionClass = preload("res://scripts/core/control_action.gd")

const SKILL_ID: String = "fatui_commander_military_law"

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== vol5 军法（处决被心控的友方单位）===")
	var balance: CombatBalance = CombatBalance.load_from()
	_test_data()
	_test_basic()
	_test_with_commander()
	_finish()


func _test_data() -> void:
	var path: String = "res://data/skills/%s.json" % SKILL_ID
	_check("技能数据存在", FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json(path)
	_check("军法数据：kind passive / effect military_law",
		str(raw.get("kind", "")) == "passive" and str(raw.get("effect", "")) == "military_law")
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_commander.json")
	_check("指挥官挂上【军法】", (cfg.get("skills", []) as Array).has(SKILL_ID))


func _setup_scene(with_commander: bool) -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var caster: UnitState = _unit(1, UnitState.Side.PLAYER, grid, Vector2i(3, 5), 40, 40)
	var target: UnitState = _unit(2, UnitState.Side.ENEMY, grid, Vector2i(8, 5), 30, 10)
	var units: Array = [caster, target]
	if with_commander:
		var commander: UnitState = _unit(3, UnitState.Side.ENEMY, grid, Vector2i(9, 5), 60, 40)
		commander.add_passive("military_law")
		units.append(commander)
	return {"grid": grid, "caster": caster, "target": target, "units": units}


func _test_basic() -> void:
	# 没有带军法的指挥官 → 目标被控但不会被处决
	var scene: Dictionary = _setup_scene(false)
	var events: Array = []
	var action = ControlActionClass.new(scene["caster"], [scene["target"]], CombatBalance.load_from(),
		DeterministicRng.new(7), null, null, events, ApEconomy.fixed_cost(0, true),
		{"chance_base": 1.0, "will_penalty": 0.0, "duration_turns": 1, "heal_to_full": false},
		scene["units"])
	action.step()
	var target: UnitState = scene["target"]
	_check("没有指挥官：控制成功且目标存活（hp=%d）" % target.get_hp(),
		target.is_controlled() and target.get_hp() == 30)


func _test_with_commander() -> void:
	# 有带军法的指挥官 → 控制成功的那一刻目标被处决（hp → 0）
	var scene: Dictionary = _setup_scene(true)
	var events: Array = []
	var action = ControlActionClass.new(scene["caster"], [scene["target"]], CombatBalance.load_from(),
		DeterministicRng.new(7), null, null, events, ApEconomy.fixed_cost(0, true),
		{"chance_base": 1.0, "will_penalty": 0.0, "duration_turns": 1, "heal_to_full": false},
		scene["units"])
	action.step()
	var target: UnitState = scene["target"]
	var sentenced: bool = false
	var officer_id: int = -1
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.text == "military_law_execute":
			sentenced = true
			officer_id = ev.unit_id
	_check("有指挥官：控制成功并发出 military_law_execute（执行者 u%d）" % officer_id, sentenced and officer_id == 3)
	_check("被心控的友军被立刻处决（hp=%d）" % target.get_hp(), target.get_hp() <= 0)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_counts[0], _counts[1]])
	quit(1 if int(_counts[1]) > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_counts[0] = int(_counts[0]) + 1
	if ok:
		print("  OK   " + label)
	else:
		_counts[1] = int(_counts[1]) + 1
		print("  FAIL " + label)


func _unit(p_id: int, p_side: int, grid: GridState, cell: Vector2i, hp: int, will: int) -> UnitState:
	var config: Dictionary = {
		"id": "test_law_%d" % p_id,
		"level1": {"HP": hp, "MOTIVE": 100, "WILL": will, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, p_side, config)
	grid.place_unit(p_id, cell)
	return u
