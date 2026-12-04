class_name ContentValidator
extends RefCounted
## 内容校验器：只检查数据/引用，不依赖场景/UI，也不执行战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const Registry = preload("res://scripts/systems/assembly/content_registry.gd")


static func validate_all() -> Array[String]:
	var errors: Array[String] = []
	_validate_units(errors)
	_validate_maps(errors)
	_validate_ai_profiles(errors)
	return errors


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


static func _validate_unit(file_name: String, errors: Array[String]) -> void:
	var path: String = "res://data/units/" + file_name
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		errors.append("单位配置无法解析：" + path)
		return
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
		if not (raw is Dictionary):
			errors.append("技能不是对象：" + path)
			continue
		var skill: CharacterSkill = CharacterSkill.from_dict(raw as Dictionary)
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
