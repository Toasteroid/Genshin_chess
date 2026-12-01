extends SceneTree
## 选人四件套：主/副/护甲/小道具能覆盖关卡默认，并真正落到 BattleScenario。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 战斗 loadout 应用 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(
		"res://data/maps/fairy_village_01.json", balance, registry)
	_check("场景装配成功", scenario != null and not scenario.has_errors())
	var applied: int = scenario.apply_player_loadout(
		"alyosha", "bow_01", "sniper_01", "armor_light_01", "bandage")
	_check("找到并覆盖阿廖莎（%d）" % applied, applied >= 1)
	var unit: UnitState = scenario.unit_by_id(1)
	_check("主武器换成弓", scenario.main_weapon_of(1) != null
		and scenario.main_weapon_of(1).definition.id == "bow_01")
	_check("副武器换成狙击枪", scenario.side_weapon_of(1) != null
		and scenario.side_weapon_of(1).definition.id == "sniper_01")
	_check("护甲落到单位", unit != null and unit.armor_id() == "armor_light_01")
	_check("小道具授予绷带技能", unit != null and unit.has_gear("bandage"))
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
