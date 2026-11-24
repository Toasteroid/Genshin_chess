extends SceneTree
## S2 结构护栏：**关卡模型**边界（见 doc/.../SCENE_MODEL.md）。
##
## 钉三件事：
##   ① 战斗场景只有**一份**（禁止按关卡 fork 第二份场景）；
##   ② 每个 data/battles/*.json 都能被公用装配器读通（errors 为空）；
##   ③ 关卡数据里**不许**出现平衡 / AI 规则数值（那属于 data/combat、data/ai）。

const BATTTLE_DIR: String = "res://scenes/battle/"
const LEVEL_DIR: String = "res://data/battles/"
const BALANCE_KEYS: Array = [
	"hp_damage", "shield_damage", "lethal", "low_hp", "move_fire_bonus",
	"cover_scale", "safe_from_enemy", "approach_scale", "travel_penalty",
	"reposition_margin", "heal", "cover_full", "cover_half", "defense_softness",
	"evasion_min", "evasion_max", "damage_floor", "free_range",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 关卡模型边界 ===")
	_test_single_battle_scene()
	_test_every_level_loads()
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 只有一份战斗场景
func _test_single_battle_scene() -> void:
	var scenes: Array[String] = []
	for name: String in DirAccess.get_files_at(BATTTLE_DIR):
		if name.begins_with("battle_") and name.ends_with(".tscn"):
			scenes.append(name)
	_check("scenes/battle/ 下只有一个战斗场景（实际 %s）" % str(scenes), scenes.size() == 1)
	_check("那个场景是通用战斗场景（%s）" % (scenes[0] if scenes.size() > 0 else "-"),
		scenes.size() > 0 and scenes[0] == "battle_scene_innertest.tscn")


# ---------------------------------------------------------------- ② / ③ 关卡数据契约
func _test_every_level_loads() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var levels: Array[String] = []
	for name: String in DirAccess.get_files_at(LEVEL_DIR):
		if name.ends_with(".json"):
			levels.append(name)
	_check("找到关卡数据（%d 份）" % levels.size(), levels.size() > 0)
	for name: String in levels:
		var path: String = LEVEL_DIR + name
		var scenario: BattleScenario = BattleScenario.from_json(path, balance, weapons)
		_check("[%s] 公用装配器读通（errors=%s）" % [name, str(scenario.errors)],
			scenario.errors.is_empty())
		_check("[%s] 有参战部队" % name, scenario.units.size() > 0)
		var data: Dictionary = ConfigLoader.read_json(path)
		_check("[%s] 声明了 id" % name, str(data.get("id", "")).length() > 0)
		var rule_keys: Array = []
		for key: String in BALANCE_KEYS:
			if data.has(key):
				rule_keys.append(key)
		_check("[%s] 不含规则/AI 数值（发现 %s）" % [name, str(rule_keys)], rule_keys.is_empty())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
