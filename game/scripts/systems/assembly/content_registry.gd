class_name ContentRegistry
extends RefCounted
## 内容注册表：所有内容按 ID 解析，场景不拼路径。
## 只负责读取与定位，不做战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const Migration = preload("res://scripts/systems/assembly/content_migration.gd")
const ContentFamilies = preload("res://scripts/systems/assembly/content_families.gd")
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


## vol6 高价值物品池（文案池 + 图片池）：唯一文件 res://data/valuables/<pool_id>.json。
static func load_valuable_pool(pool_id: String) -> Dictionary:
	var path: String = "res://data/valuables/%s.json" % pool_id
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("ContentRegistry: 高价值物品池缺失/损坏 %s" % path)
		return {}
	return data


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


## 仅测试/工具用：虚拟单位配置覆盖（生产流程永不注册，为空时行为与原来完全一致）。
## 用途：P5 onboarding 夹具在不写入 data/units、不进内容清单的前提下被真实场景加载与校验。
static var _unit_overrides_for_test: Dictionary = {}


static func register_unit_override_for_test(config: Dictionary) -> bool:
	var config_id: String = str(config.get("id", ""))
	if config_id.is_empty():
		push_error("ContentRegistry: register_unit_override_for_test 缺 id，拒绝注册")
		return false
	_unit_overrides_for_test[config_id] = config.duplicate(true)
	_volume_cache.erase("units:" + config_id)
	return true


static func clear_unit_overrides_for_test() -> void:
	for config_id: Variant in _unit_overrides_for_test.keys():
		_volume_cache.erase("units:" + str(config_id))
	_unit_overrides_for_test.clear()


static func has_unit_override_for_test(config_id: String) -> bool:
	return _unit_overrides_for_test.has(config_id)


static func load_unit_config(config_id: String) -> Dictionary:
	if _unit_overrides_for_test.has(config_id):
		var override: Dictionary = (_unit_overrides_for_test[config_id] as Dictionary).duplicate(true)
		return Migration.migrate_unit(override, "override://units/%s" % config_id)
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


## 内容归属查询（DEVELOPMENT.md §2）：kind ∈ units/skills/weapons/hediffs/ai/target_profiles/maps/story。
## 结果缓存：一个战斗里会被查很多次，文件很小但别反复读盘。
## **由 ContentFamilies 派生**（边界④ 2026-12-07：一族只登记一次）。
static var VOLUME_DIRS: Dictionary = {}


static func _static_init() -> void:
	VOLUME_DIRS = ContentFamilies.volume_dirs()
static var _volume_cache: Dictionary = {}


static func volume_of(kind: String, id: String) -> String:
	if id.is_empty() or not VOLUME_DIRS.has(kind):
		return ""
	if kind == "units" and _unit_overrides_for_test.has(id):
		return str((_unit_overrides_for_test[id] as Dictionary).get("volume", ""))
	var key: String = kind + ":" + id
	if _volume_cache.has(key):
		return str(_volume_cache[key])
	var path: String = str(VOLUME_DIRS[kind]) + id + ".json"
	var data: Dictionary = ConfigLoader.read_json(path)
	var volume: String = str(data.get("volume", ""))
	_volume_cache[key] = volume
	return volume


## 测试/工具用：清缓存（改过文件后重新读）。
static func clear_volume_cache() -> void:
	_volume_cache.clear()


## 按章节作用域载入单位配置：越界返回空并留下原因（调用方负责拒绝，不许静默降级）。
static func load_unit_config_scoped(scope, config_id: String) -> Dictionary:
	if scope != null and not scope.allows_content("units", config_id):
		push_error("ContentRegistry: 单位 %s 不属于本卷（%s）" % [config_id, str(scope.allowed)])
		return {}
	return load_unit_config(config_id)
