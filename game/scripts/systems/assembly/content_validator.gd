class_name ContentValidator
extends RefCounted
## 内容校验器：只检查数据/引用，不依赖场景/UI，也不执行战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const Registry = preload("res://scripts/systems/assembly/content_registry.gd")


static func validate_all() -> Array[String]:
	var errors: Array[String] = []
	_validate_manifest(errors)
	_validate_units(errors)
	_validate_skills(errors)
	_validate_maps(errors)
	_validate_ai_profiles(errors)
	_validate_hediffs(errors)
	_validate_target_profiles(errors)
	return errors


static func _validate_manifest(errors: Array[String]) -> void:
	var data: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	if data.is_empty():
		errors.append("缺失 content_manifest.json")
		return
	if int(data.get("schema_version", 0)) < 1:
		errors.append("content_manifest 缺 schema_version")
	var categories: Dictionary = data.get("categories", {}) as Dictionary
	for key: String in categories:
		var entry: Dictionary = categories[key] as Dictionary
		var path: String = str(entry.get("path", ""))
		if path.is_empty() or not DirAccess.dir_exists_absolute(path):
			errors.append("manifest 分类目录不存在：" + key + " -> " + path)
		if int(entry.get("schema_version", 0)) < 1:
			errors.append("manifest 分类缺 schema_version：" + key)


static func _validate_skills(errors: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://data/skills")
	if dir == null:
		errors.append("缺失 data/skills 目录")
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json"):
			var path: String = "res://data/skills/" + name
			var data: Dictionary = ConfigLoader.read_json(path)
			if data.is_empty():
				errors.append("技能无法解析：" + path)
			else:
				if int(data.get("schema_version", 0)) < 1:
					errors.append("技能缺 schema_version：" + path)
				if str(data.get("id", "")) != name.get_basename():
					errors.append("技能 id 与文件名不一致：" + path)
		name = dir.get_next()
	dir.list_dir_end()


static func _validate_hediffs(errors: Array[String]) -> void:
	_validate_schema_dir("res://data/hediffs", errors, true)


static func _validate_target_profiles(errors: Array[String]) -> void:
	_validate_schema_dir("res://data/combat/target_profiles", errors, false)


static func _validate_schema_dir(path: String, errors: Array[String], skip_index: bool) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		errors.append("缺失内容目录：" + path)
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json") and not (skip_index and name.begins_with("_")):
			var file_path: String = path.path_join(name)
			var data: Dictionary = ConfigLoader.read_json(file_path)
			if data.is_empty():
				errors.append("内容无法解析：" + file_path)
			elif int(data.get("schema_version", 0)) < 1:
				errors.append("内容缺 schema_version：" + file_path)
		name = dir.get_next()
	dir.list_dir_end()


static func _validate_units(errors: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://data/units")
	if dir == null:
		errors.append("缺失 data/units 目录")
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json"):
			_validate_unit(name, errors)
		name = dir.get_next()
	dir.list_dir_end()


## 内容纪律：**一个敌人一件事**。每个单位必须用一句话写清它在战斗里施加的
## 唯一主导压力（火力压制 / 精确瞄准 / 区域封锁 / 防御强化……）。
## 复杂度来自编成组合，不来自单兵堆五种行为（见 doc/.../DECISIONS 内容纪律一节）。
const PRESSURE_MAX_LEN: int = 16

static func pressure_error(data: Dictionary) -> String:
	var pressure: String = str(data.get("pressure", "")).strip_edges()
	if pressure.is_empty():
		return "单位缺 pressure（一句话说明它在战斗里施加的唯一压力）"
	if pressure.length() > PRESSURE_MAX_LEN:
		return "单位 pressure 太长（%d > %d）：%s" % [pressure.length(), PRESSURE_MAX_LEN, pressure]
	return ""


static func _validate_unit(file_name: String, errors: Array[String]) -> void:
	var path: String = "res://data/units/" + file_name
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		errors.append("单位配置无法解析：" + path)
		return
	var pressure_problem: String = pressure_error(data)
	if not pressure_problem.is_empty():
		errors.append("单位 %s：%s" % [file_name, pressure_problem])
	var unit_id: String = str(data.get("id", ""))
	if unit_id != file_name.get_basename():
		errors.append("单位 id 与文件名不一致：%s / %s" % [unit_id, file_name])
	if int(data.get("schema_version", 0)) < 1:
		errors.append("单位缺 schema_version：" + path)
	if not (data.get("level1", {}) is Dictionary):
		errors.append("单位缺 level1：" + path)
	var profile_id: String = str(data.get("ai_profile", "default"))
	if not FileAccess.file_exists(Registry.ai_profile_path(profile_id)):
		errors.append("单位 AI profile 不存在：%s -> %s" % [path, profile_id])
	var equipment: Dictionary = data.get("equipment", {}) as Dictionary
	for key: String in ["main", "side"]:
		var raw_weapon: Variant = equipment.get(key, null)
		if raw_weapon == null:
			continue
		var weapon_id: String = str(raw_weapon)
		if not weapon_id.is_empty() and not FileAccess.file_exists("res://data/weapons/" + weapon_id + ".json"):
			errors.append("单位武器不存在：%s -> %s" % [path, weapon_id])
	var seen_skills: Dictionary = {}
	for raw: Variant in (data.get("skills", []) as Array):
		var skill_data: Dictionary = {}
		if raw is String:
			skill_data = Registry.load_skill(str(raw))
			if skill_data.is_empty():
				errors.append("单位技能文件不存在：%s -> %s" % [path, str(raw)])
				continue
		elif raw is Dictionary:
			skill_data = raw as Dictionary
		else:
			errors.append("技能不是对象/ID：" + path)
			continue
		var skill: CharacterSkill = CharacterSkill.from_dict(skill_data)
		if skill.id.is_empty() or skill.display_name.is_empty():
			errors.append("技能缺 id/name：" + path)
		if seen_skills.has(skill.id):
			errors.append("技能 id 重复：%s -> %s" % [path, skill.id])
		seen_skills[skill.id] = true
		if not skill.effect.is_empty() and not CharacterSkill.KNOWN_EFFECTS.has(skill.effect):
			errors.append("未知技能 effect：%s -> %s" % [path, skill.effect])


static func _validate_maps(errors: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://data/maps")
	if dir == null:
		errors.append("缺失 data/maps 目录")
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json"):
			var path: String = "res://data/maps/" + name
			var data: Dictionary = ConfigLoader.read_json(path)
			if data.is_empty():
				errors.append("地图无法解析：" + path)
			else:
				if int(data.get("schema_version", 0)) < 1:
					errors.append("地图缺 schema_version：" + path)
				if str(data.get("id", "")) != name.get_basename():
					errors.append("地图 id 与文件名不一致：" + path)
		name = dir.get_next()
	dir.list_dir_end()


static func _validate_ai_profiles(errors: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://data/ai/profiles")
	if dir == null:
		errors.append("缺失 data/ai/profiles 目录")
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json"):
			var data: Dictionary = ConfigLoader.read_json("res://data/ai/profiles/" + name)
			if data.is_empty():
				errors.append("AI profile 无法解析：" + name)
			elif float(data.get("hp_damage", 0.0)) <= 0.0:
				errors.append("AI profile 缺有效 hp_damage：" + name)
		name = dir.get_next()
	dir.list_dir_end()
