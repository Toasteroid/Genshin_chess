class_name ContentRegistry
extends RefCounted
## 内容注册表：所有内容按 ID 解析，场景不拼路径。
## 只负责读取与定位，不做战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const Migration = preload("res://scripts/systems/assembly/content_migration.gd")
const UNITS_DIR: String = "res://data/units/"
const AI_PROFILE_DIR: String = "res://data/ai/profiles/"
const SKILLS_DIR: String = "res://data/skills/"


static func unit_path(config_id: String) -> String:
	return UNITS_DIR + config_id + ".json"


static func ai_profile_path(profile_id: String) -> String:
	return AI_PROFILE_DIR + profile_id + ".json"


static func load_level_json(path: String) -> Dictionary:
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 关卡/地图 JSON 缺失/损坏 %s" % path)
		return {}
	return Migration.migrate_map(data, path)


static func load_map_data(path: String):
	var data: Dictionary = load_level_json(path)
	if data.is_empty():
		return null
	data = Migration.migrate_map(data, path)
	if data.is_empty():
		return null
	return MapData.from_dict(data)


static func load_skill(skill_id: String) -> Dictionary:
	var path: String = SKILLS_DIR + skill_id + ".json"
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 技能定义缺失/损坏 %s" % path)
		return {}
	return Migration.migrate_skill(data, path)


## 兼容旧内嵌对象：把单位 skills 数组展开成完整技能字典。
static func expand_skills(config: Dictionary) -> Dictionary:
	var out: Dictionary = config.duplicate(true)
	var expanded: Array = []
	for raw: Variant in out.get("skills", []):
		if raw is String:
			var data: Dictionary = load_skill(str(raw))
			if not data.is_empty():
				expanded.append(data)
		elif raw is Dictionary:
			expanded.append(raw)
	out["skills"] = expanded
	return out


static func load_unit_config(config_id: String) -> Dictionary:
	var path: String = unit_path(config_id)
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 单位配置缺失/损坏 %s" % path)
		return {}
	return Migration.migrate_unit(data, path)


static func load_ai_profile(profile_id: String) -> Dictionary:
	var path: String = ai_profile_path(profile_id)
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: AI profile 缺失/损坏 %s" % path)
	return data
