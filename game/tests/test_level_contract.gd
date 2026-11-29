extends SceneTree
## P1-4 关卡 v2 契约守卫：地图引用 / 编队来源 / 必需单位 / 敌人波次（含位阶）/ 校验错误必须可读。
const LevelContractClass = preload("res://scripts/systems/campaign/level_contract.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 关卡 v2 契约 ===")
	var level = LevelContractClass.new()
	_check("加载 fairy_village_01.json 成功", level.load_from_file("res://data/maps/fairy_village_01.json"))
	_check("无校验错误（%s）" % "; ".join(level.errors), level.errors.is_empty())
	_check("id / 标题", level.id == "fairy_village_01" and not level.title.is_empty())
	_check("grid_size = 115×90", level.grid_size == Vector2i(115, 90))
	_check("单文件关卡：map_res 就是关卡文件自己且存在", level.map_res.ends_with("fairy_village_01.json") and FileAccess.file_exists(level.map_res))
	_check("玩家单位来源 = party", level.player_units_source == "party")
	_check("必需单位 = 阿廖莎 + 沃雅妮莎", level.required_units == ["alyosha", "vodyanitsa"])
	_check("阿廖莎在自动加入名单里", level.auto_units.has("alyosha"))
	_check("初始单位 2 个（都是我方）", level.units.size() == 2
		and level.units.all(func(u: Dictionary) -> bool: return u["side"] == "PLAYER"))
	_check("初始单位里包含阿廖莎与沃雅妮莎", level.config_list().has("alyosha") and level.config_list().has("vodyanitsa"))

	_check("三个波次", level.waves.size() == 3)
	_check("WAVE1 = 6 名 Normal", level.wave_by_id(1).units.size() == 6
		and level.wave_by_id(1).units.all(func(u: Dictionary) -> bool: return u["rank"] == "Normal"))
	_check("WAVE2 = 7 名（含 1 名 Elite）", level.wave_by_id(2).units.size() == 7
		and level.wave_by_id(2).units.any(func(u: Dictionary) -> bool: return u["rank"] == "Elite"))
	_check("WAVE3 = 3 名 Elite（原文档 Inscribed，用户已改）", level.wave_by_id(3).units.size() == 3
		and level.wave_by_id(3).units.all(func(u: Dictionary) -> bool: return u["rank"] == "Elite"))
	_check("WAVE3 标记为脚本演出（玩家不操作）", level.wave_by_id(3).scripted == "vodyanitsa_finale")
	# 第 1 波是 flow_start（进入战斗流程后入场，用户 2026-11-28），第 2 波清空前一波后才入场
	_check("波次触发方式可读（%s / %s）" % [level.wave_by_id(1).trigger_type, level.wave_by_id(2).trigger_type],
		level.wave_by_id(1).trigger_type == "flow_start" and level.wave_by_id(2).trigger_type == "wave_cleared")
	_check("触发方式都在白名单里", LevelContract.VALID_TRIGGERS.has(level.wave_by_id(1).trigger_type)
		and LevelContract.VALID_TRIGGERS.has(level.wave_by_id(3).trigger_type))
	_check("敌人总数 16", level.enemy_count() == 16)
	_check("敌人配置都在 data/units 里存在", level.missing_unit_configs().is_empty())

	# 标准敌人：四个愚人众配置必须存在、不再使用 _placeholder、带装备
	for id: String in ["fatui_line_infantry", "fatui_guerrilla", "fatui_7thguard_captain", "fatui_7thguard_arsonist"]:
		var unit = level.unit_config_of(id)
		_check("标准敌人 %s 存在且不再是占位" % id,
			unit != null and not bool(unit.get("_placeholder", false))
			and not str((unit.get("equipment", {}) as Dictionary).get("main", "")).is_empty())

	# 反例：坏 rank / 重复 unit_id / 越界 / 空波次
	var bad_rank = LevelContractClass.new()
	bad_rank.load_from_dict({"id": "x", "grid_size": [10, 10], "map": "res://data/maps/fairy_village_01.json",
		"player_units_source": "party", "required_units": [], "units": [], "waves": [{"id": 1, "trigger": {"type": "start"},
		"units": [{"config": "fatui_guerrilla", "side": "ENEMY", "cell": [1, 1], "rank": "Mythic"}]}]})
	_check("非法位阶被拒且原因可读", not bad_rank.errors.is_empty() and "".join(bad_rank.errors).contains("位阶"))

	var duplicate = LevelContractClass.new()
	duplicate.load_from_dict({"id": "x", "grid_size": [10, 10], "map": "res://data/maps/fairy_village_01.json",
		"player_units_source": "party", "required_units": [],
		"units": [{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [1, 1], "main_weapon": "sniper_01"},
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 1], "main_weapon": "burst_rifle"}], "waves": []})
	_check("重复 unit_id 被拒", not duplicate.errors.is_empty())

	var outside = LevelContractClass.new()
	outside.load_from_dict({"id": "x", "grid_size": [10, 10], "map": "res://data/maps/fairy_village_01.json",
		"player_units_source": "party", "required_units": [],
		"units": [{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [99, 99], "main_weapon": "sniper_01"}], "waves": []})
	_check("越界格被拒", not outside.errors.is_empty())

	var no_wave_units = LevelContractClass.new()
	no_wave_units.load_from_dict({"id": "x", "grid_size": [10, 10], "map": "res://data/maps/fairy_village_01.json",
		"player_units_source": "party", "required_units": [], "units": [], "waves": [{"id": 1, "trigger": {"type": "start"}, "units": []}]})
	_check("空波次被拒", not no_wave_units.errors.is_empty())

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
