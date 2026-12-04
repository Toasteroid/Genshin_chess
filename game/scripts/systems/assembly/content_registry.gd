class_name ContentRegistry
extends RefCounted
## 内容注册表：所有内容按 ID 解析，场景不拼路径。
## 只负责读取与定位，不做战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const UNITS_DIR: String = "res://data/units/"
const AI_PROFILE_DIR: String = "res://data/ai/profiles/"


static func unit_path(config_id: String) -> String:
	return UNITS_DIR + config_id + ".json"


static func ai_profile_path(profile_id: String) -> String:
	return AI_PROFILE_DIR + profile_id + ".json"


static func load_level_json(path: String) -> Dictionary:
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 关卡/地图 JSON 缺失/损坏 %s" % path)
	return data


static func load_map_data(path: String):
	var data: Dictionary = load_level_json(path)
	if data.is_empty():
		return null
	return MapData.from_dict(data)


static func load_unit_config(config_id: String) -> Dictionary:
	var path: String = unit_path(config_id)
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 单位配置缺失/损坏 %s" % path)
	return data


static func load_ai_profile(profile_id: String) -> Dictionary:
	var path: String = ai_profile_path(profile_id)
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: AI profile 缺失/损坏 %s" % path)
	return data
