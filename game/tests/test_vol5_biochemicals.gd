extends SceneTree
## vol5 愚人众生化兵：数据 + 机制（【滤毒罐】免疫中毒族伤害 / 【喷洒毒气】正前 3 格挂【中毒】）。
## 文档：doc/关卡说明/复仇者们/新增敌人单位（小型）.md 第 78-112 行。

const IgniteActionClass = preload("res://scripts/core/ignite_action.gd")
const GasAction = "res://data/skills/fatui_biochemicals_gas.json"

var _counts: Array = [0, 0]
var _hediffs: HediffRegistry


func _initialize() -> void:
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	print("=== vol5 生化兵：滤毒罐 / 喷洒毒气 ===")
	_test_data()
	_test_poison_tick()
	_test_filter_immune()
	_test_gas_action()
	_finish()


func _test_data() -> void:
	var raw: Dictionary = ConfigLoader.read_json(GasAction)
	_check("喷洒毒气数据：line_forward / range 3 / effect burning / hediff poison / CD3",
		str(raw.get("targets", "")) == "line_forward" and int(raw.get("range", 0)) == 3
		and str(raw.get("effect", "")) == "burning" and str(raw.get("hediff", "")) == "poison"
		and int(raw.get("cd", 0)) == 3)
	var poison: Dictionary = ConfigLoader.read_json("res://data/hediffs/poison.json")
	_check("中毒 Hediff：2 回合 / 每回合 2 点真实伤害",
		int(poison.get("duration_turns", 0)) == 2 and int(poison.get("tick_damage", 0)) == 2
		and bool(poison.get("tick_ignores_defense", false)))
	var filt: Dictionary = ConfigLoader.read_json("res://data/skills/fatui_biochemicals_filter.json")
	_check("滤毒罐数据：被动 immune_hediff_family / 免疫「中毒」",
		str(filt.get("kind", "")) == "passive" and str(filt.get("effect", "")) == "immune_hediff_family"
		and (filt.get("immune_families", []) as Array).has("中毒"))
	var unit_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_biochemicals.json")
	_check("生化兵挂上【滤毒罐】与【喷洒毒气】",
		(unit_cfg.get("skills", []) as Array).has("fatui_biochemicals_filter")
		and (unit_cfg.get("skills", []) as Array).has("fatui_biochemicals_gas"))


func _test_poison_tick() -> void:
	var u: UnitState = _unit(1, 20)
	var definition: HediffDefinition = _hediffs.get_definition("poison")
	_check("中毒 Hediff 定义可查（family=中毒）",
		definition != null and definition.family_key() == "中毒")
	if definition == null:
		return
	u.apply_hediff(definition)
	u.settle_hediff_at(0)
	_check("普通单位：回合开始掉 2 点 HP（20 → %d）" % u.get_hp(), u.get_hp() == 18)


func _test_filter_immune() -> void:
	var u: UnitState = _unit(2, 20)
	PassiveSkills.apply(u, {"skills": ["fatui_biochemicals_filter"]})
	_check("滤毒罐生效：immune_families 含「中毒」", u.is_immune_to_family("中毒"))
	var definition: HediffDefinition = _hediffs.get_definition("poison")
	if definition == null:
		return
	u.apply_hediff(definition)
	u.settle_hediff_at(0)
	_check("免疫中毒伤害：HP 不变（20 → %d）" % u.get_hp(), u.get_hp() == 20)
	_check("中毒 Hediff 仍在并继续计时（2 → 1 回合）",
		u.has_hediff("poison") and u.get_hediff("poison") != null
		and int(u.get_hediff("poison").remaining_turns) == 1)


func _test_gas_action() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var definition: HediffDefinition = _hediffs.get_definition("poison")
	var hit_seed: int = -1
	var behind_hit: bool = false
	for seed_value: int in range(1, 41):
		var grid: GridState = GridState.new()
		grid.set_grid_size(Vector2i(10, 10))
		var caster: UnitState = _unit(1, 10)
		caster.begin_turn(2)
		var front: UnitState = _unit(2, 10)
		var behind: UnitState = _unit(3, 10)
		grid.place_unit(1, Vector2i(2, 5))
		grid.place_unit(2, Vector2i(4, 5))
		grid.place_unit(3, Vector2i(1, 5))
		var events: Array = []
		var action = IgniteActionClass.new(caster, grid, [caster, front, behind], Vector2i(1, 0), definition,
			ApEconomy.fixed_cost(1, true), DeterministicRng.new(seed_value), events, &"fatui_biochemicals_gas", 3, balance)
		action.step()
		if front.has_hediff("poison"):
			hit_seed = seed_value
			behind_hit = behind.has_hediff("poison")
			break
	_check("喷洒毒气：正前 3 格内的目标获得【中毒】（命中 seed=%d）" % hit_seed, hit_seed > 0)
	_check("不在正前的人不受影响（behind has=%s）" % str(behind_hit), hit_seed > 0 and not behind_hit)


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


func _unit(p_id: int, hp: int) -> UnitState:
	var config: Dictionary = {
		"id": "test_bio_%d" % p_id,
		"level1": {"HP": hp, "MOTIVE": 100, "WILL": 0, "SHOOT": 0.55, "STRIKE": 0.55},
		"level2": {"DEF": 1, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "fatui_rifle", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, UnitState.Side.ENEMY, config)
	return u
