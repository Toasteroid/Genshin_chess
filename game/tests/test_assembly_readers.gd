extends SceneTree
## 装配读取器守卫：字段校验/归一化必须与旧行为一致，且不修改传入的配置。
const ScenarioReaderClass = preload("res://scripts/systems/assembly/scenario_reader.gd")
const UnitConfigReaderClass = preload("res://scripts/systems/assembly/unit_config_reader.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 装配读取器 ===")
	var size: Dictionary = ScenarioReaderClass.read_grid_size({"grid_size": [16, 10]})
	_check("合法 grid_size", str(size["error"]).is_empty() and size["size"] == Vector2i(16, 10))
	var bad_size: Dictionary = ScenarioReaderClass.read_grid_size({"grid_size": [16]})
	_check("grid_size 缺一维报错并回落", not str(bad_size["error"]).is_empty() and bad_size["size"] == ScenarioReaderClass.DEFAULT_GRID)
	var zero_size: Dictionary = ScenarioReaderClass.read_grid_size({"grid_size": [0, 10]})
	_check("grid_size 非正报错", not str(zero_size["error"]).is_empty())

	_check("合法 seed", int(ScenarioReaderClass.read_seed({"seed": 42})["seed"]) == 42)
	var bad_seed: Dictionary = ScenarioReaderClass.read_seed({"seed": 0})
	_check("seed 非正报错并回落", int(bad_seed["seed"]) == ScenarioReaderClass.DEFAULT_SEED and not str(bad_seed["error"]).is_empty())

	var cells: Dictionary = ScenarioReaderClass.read_cells([
		{"cell": [2, 3], "kind": "BLOCKER"},
		{"cell": [4]}, 7,
	])
	_check("合法 cell 解析", (cells["cells"] as Array).size() == 1 and cells["cells"][0]["cell"] == Vector2i(2, 3))
	_check("非法 cell 记错", (cells["errors"] as Array).size() == 2)
	_check("kind 原样返回（映射留给 core）", str(cells["cells"][0]["kind_name"]) == "BLOCKER")

	var config: Dictionary = {"level1": {"HP": 10}, "equipment": {"main": "sword_01"}}
	ScenarioReaderClass.apply_level1_override(config, {"HP": 20, "SPD": 7})
	_check("level1_override 覆盖同名键", int(config["level1"]["HP"]) == 20 and int(config["level1"]["SPD"]) == 7)
	ScenarioReaderClass.apply_level1_override(config, "坏数据")
	_check("非字典 override 忽略", int(config["level1"]["HP"]) == 20)
	_check("as_id 处理 null", ScenarioReaderClass.as_id(null) == "")
	_check("as_id 去空白", ScenarioReaderClass.as_id("  sword_01 ") == "sword_01")

	var setup_config: Dictionary = {
		"level1": {"HP": 9}, "level2": {"SPD": 6}, "level3": {"WILL": 78},
		"reactions": ["overwatch"],
		"equipment": {"main": "burst_rifle", "side": "pistol_01", "armor": "light_01"},
		"pawn": {"body": "b"},
	}
	var setup: Dictionary = UnitConfigReaderClass.read_setup(setup_config)
	_check("level1/2/3 都取到", int(setup["level1"]["HP"]) == 9 and int(setup["level2"]["SPD"]) == 6 and int(setup["level3"]["WILL"]) == 78)
	_check("reactions 转字符串数组", (setup["reactions"] as Array) == ["overwatch"])
	_check("equipment 取 main/side/armor", str(setup["equipment"]["main"]) == "burst_rifle" and str(setup["equipment"]["side"]) == "pistol_01")
	_check("pawn 取到", str(setup["pawn"]["body"]) == "b")
	(setup["level1"] as Dictionary)["HP"] = 999
	_check("读取结果是副本（不污染原配置）", int(setup_config["level1"]["HP"]) == 9)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
