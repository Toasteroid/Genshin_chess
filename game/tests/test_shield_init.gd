extends SceneTree
## T2 vol3 公用机制：单位初始护盾（SHIELD 属性）与护盾上限（level3.shield_cap）。
## 规则：入场时 _shield = 配置的 SHIELD（护具盾，掉完不恢复）；level3.shield_cap > 0 时
##       作为技能盾上限并入 _shield_skill_caps（apply_skill_shield 的上限来源）。
## 运行：godot --headless --path game -s res://tests/test_shield_init.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const PassiveSkills = preload("res://scripts/systems/combat/passive_skills.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 初始护盾 / 护盾上限自测 ===")
	_test_initial_and_cap()
	_test_mutant_like_growth()
	_test_existing_units_unchanged()
	_test_prasatige_wings_unchanged()
	_test_serialization()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _expect(label: String, got: float, want: float) -> void:
	_check("%s（期望 %.1f，实际 %.1f）" % [label, want, got], is_equal_approx(got, want))


func _unit(p_id: int, shield: float, cap: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	var level3: Dictionary = {"shield_skill_cap": 45, "shield_charges": 0, "is_cryo_awake": false}
	if cap > 0.0:
		level3["shield_cap"] = cap
	unit.setup(p_id, UnitState.Side.ENEMY, {
		"id": "test_unit",
		"level1": {"HP": 10, "MOTIVE": 100, "WILL": 0, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": shield},
		"level3": level3,
		"equipment": {"main": "fatui_rifle", "side": "fatui_pistol", "armor": null, "gear": null},
	})
	return unit


func _test_initial_and_cap() -> void:
	var tower: UnitState = _unit(1, 12.0, 12.0)
	_expect("塔卫型：入场护盾 = 配置 SHIELD = 12", tower.get_shield(), 12.0)
	_expect("塔卫型：技能给盾 4 不会超过上限 12", tower.apply_skill_shield(4.0), 12.0)
	_expect("上限 12 的初始盾已满：再给 4 仍是 12", tower.get_shield(), 12.0)


func _test_mutant_like_growth() -> void:
	var mutant: UnitState = _unit(2, 1.0, 10.0)
	_expect("异变者型：入场护盾 = 1", mutant.get_shield(), 1.0)
	_expect("龟裂皮肤 +2 → 3", mutant.apply_skill_shield(2.0), 3.0)
	_expect("再 +2 → 5", mutant.apply_skill_shield(2.0), 5.0)
	_expect("连给 2 到 9", mutant.apply_skill_shield(2.0), 7.0)
	_expect("再给 2 到上限 10", mutant.apply_skill_shield(2.0), 9.0)
	_expect("再给 2 封顶 10", mutant.apply_skill_shield(2.0), 10.0)
	_expect("再给 2 仍是 10", mutant.apply_skill_shield(2.0), 10.0)


func _test_existing_units_unchanged() -> void:
	for config_id: String in ["alyosha", "fatui_guerrilla", "fatui_line_infantry", "vesna"]:
		var config: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % config_id)
		var unit: UnitState = UnitState.new()
		unit.setup(1, UnitState.Side.PLAYER, config)
		_expect("%s 的 SHIELD 为 0 → 入场护盾仍为 0" % config_id, unit.get_shield(), 0.0)
		_expect("%s 原 level3.shield_skill_cap=45 不被自动并入盾上限（技能给 4 仍是 0）" % config_id,
			unit.apply_skill_shield(4.0), 0.0)


func _test_prasatige_wings_unchanged() -> void:
	var config: Dictionary = ConfigLoader.read_json("res://data/units/prasatige.json")
	var unit: UnitState = UnitState.new()
	unit.setup(3, UnitState.Side.PLAYER, config)
	PassiveSkills.apply(unit, config)
	_expect("帕拉萨提【双翼复仇者】仍入场 15 盾", unit.get_shield(), 15.0)
	_expect("双翼盾上限仍是 15（给 20 封顶 15）", unit.apply_skill_shield(20.0), 15.0)


func _test_serialization() -> void:
	var mutant: UnitState = _unit(4, 1.0, 10.0)
	mutant.apply_skill_shield(2.0)
	var data: Dictionary = mutant.to_dict()
	var restored: UnitState = UnitState.new()
	var ok: bool = restored.load_from_dict(data, Callable())
	_check("load_from_dict 成功", ok)
	_expect("读档后护盾 = 3", restored.get_shield(), 3.0)
	_expect("读档后上限仍是 10（再给 8 → 10）", restored.apply_skill_shield(8.0), 10.0)
