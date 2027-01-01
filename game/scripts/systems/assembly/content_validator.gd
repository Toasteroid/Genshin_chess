class_name ContentValidator
extends RefCounted
## 内容校验器：只检查数据/引用，不依赖场景/UI，也不执行战斗规则。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const Registry = preload("res://scripts/systems/assembly/content_registry.gd")
const ContentFamilies = preload("res://scripts/systems/assembly/content_families.gd")
const AiRoleRegistryClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const AiDirectiveRegistryClass = preload("res://scripts/systems/ai/ai_directive_registry.gd")
const AiTacticalResolverClass = preload("res://scripts/systems/ai/ai_tactical_resolver.gd")


static func validate_all() -> Array[String]:
	var errors: Array[String] = []
	_validate_manifest(errors)
	_validate_units(errors)
	_validate_skills(errors)
	_validate_maps(errors)
	_validate_ai_profiles(errors)
	_validate_ai_tactics(errors)
	_validate_hediffs(errors)
	_validate_target_profiles(errors)
	_validate_valuables(errors)
	_validate_volumes(errors)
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


## vol6 高价值物品池：schema / id / tiers / items（id 唯一、tier 合法、name/text/image 齐全、图片路径在 vol6 素材目录）
static func _validate_valuables(errors: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open("res://data/valuables")
	if dir == null:
		return   # 该内容族可选：目录尚未建立不算错
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json") and not name.begins_with("_"):
			_validate_valuable_file("res://data/valuables/" + name, errors)
		name = dir.get_next()
	dir.list_dir_end()


static func _validate_valuable_file(path: String, errors: Array[String]) -> void:
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		errors.append("高价值物品池无法解析：" + path)
		return
	if int(data.get("schema_version", 0)) < 1:
		errors.append("高价值物品池缺 schema_version：" + path)
	if str(data.get("id", "")) != path.get_file().get_basename():
		errors.append("高价值物品池 id 与文件名不一致：" + path)
	var tiers: Dictionary = data.get("tiers", {}) as Dictionary
	if tiers.is_empty():
		errors.append("高价值物品池缺 tiers：" + path)
	var items: Array = data.get("items", []) as Array
	if items.is_empty():
		errors.append("高价值物品池缺 items：" + path)
	var seen: Dictionary = {}
	var count_by_tier: Dictionary = {}
	for index: int in items.size():
		var raw: Variant = items[index]
		if not (raw is Dictionary):
			errors.append("高价值物品池 items[%d] 不是对象：%s" % [index, path])
			continue
		var item: Dictionary = raw as Dictionary
		var item_id: String = str(item.get("id", ""))
		var tier: String = str(item.get("tier", ""))
		if item_id.is_empty() or seen.has(item_id):
			errors.append("高价值物品池物品 id 空或重复：%s（%s）" % [item_id, path])
		seen[item_id] = true
		if not tiers.has(tier):
			errors.append("高价值物品池物品 %s 的 tier 非法：%s" % [item_id, tier])
		if str(item.get("name", "")).is_empty() or str(item.get("text", "")).is_empty():
			errors.append("高价值物品池物品 %s 缺 name/text：%s" % [item_id, path])
		var image: String = str(item.get("image", ""))
		if not image.begins_with("res://") or not image.contains("/valuables/items/") or not image.ends_with(".png"):
			errors.append("高价值物品池物品 %s 的图片路径非法：%s" % [item_id, image])
		count_by_tier[tier] = int(count_by_tier.get(tier, 0)) + 1
	for tier_key: String in tiers.keys():
		if int(count_by_tier.get(tier_key, 0)) <= 0:
			errors.append("高价值物品池 %s 级没有任何物品：%s" % [tier_key, path])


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


## P5：通用单位数据校验（正式 data/units 与测试夹具共用；只读，不写盘）。
## 覆盖：pressure / id 与文件名 / schema_version / level1 / ai_profile / 武器与技能 / volume / tactical 强制与合法性。
static func validate_unit_fixture(file_name: String, data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if data.is_empty():
		errors.append("单位配置无法解析：" + file_name)
		return errors
	_validate_unit_data(file_name, data, errors)
	var path: String = "res://data/units/" + file_name
	var volume: String = str(data.get("volume", ""))
	if volume.is_empty():
		errors.append(missing_volume_hint(path))
	elif not known_volumes().has(volume):
		errors.append("内容 volume 未在 manifest 登记：%s -> %s" % [path, volume])
	var roles: AiRoleRegistry = AiRoleRegistryClass.new()
	if not roles.load_default():
		for message: String in roles.errors:
			errors.append("AI roles 校验失败：%s" % message)
		return errors
	_validate_unit_tactics_data(file_name, data, errors, roles)
	return errors


static func _validate_unit(file_name: String, errors: Array[String]) -> void:
	var path: String = "res://data/units/" + file_name
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		errors.append("单位配置无法解析：" + path)
		return
	_validate_unit_data(file_name, data, errors)


## 单位内容规则（不含 volume 与 tactical；这两项由调用方分别校验）。
static func _validate_unit_data(file_name: String, data: Dictionary, errors: Array[String]) -> void:
	var path: String = "res://data/units/" + file_name
	if not (data.get("level1", {}) is Dictionary):
		errors.append("单位缺 level1：" + path)
	var pressure_problem: String = pressure_error(data)
	if not pressure_problem.is_empty():
		errors.append("单位 %s：%s" % [file_name, pressure_problem])
	var unit_id: String = str(data.get("id", ""))
	if unit_id != file_name.get_basename():
		errors.append("单位 id 与文件名不一致：%s / %s" % [unit_id, file_name])
	if int(data.get("schema_version", 0)) < 1:
		errors.append("单位缺 schema_version：" + path)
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
				# 结束条件必须显式声明且合法（AGENTS §15.5 判例表「关卡结束条件」）：
				# 以前「敌方全灭 = 胜利」写死在会话里，营救关会被巡逻兵全灭误判收摊。
				var clear_rule: LevelClearRule = LevelClearRule.from_level(data)
				for message: String in clear_rule.errors:
					errors.append("地图结束条件错误（%s）：%s" % [path, message])
		name = dir.get_next()
	dir.list_dir_end()


## P1：角色/指令注册表、profile/unit/map 条目的 tactical 数据与覆盖校验。
## 所有错误都必须进入 errors（未知字段/越界覆盖/未声明覆盖/原语越权一律报错，不静默）。
static func _validate_ai_tactics(errors: Array[String]) -> void:
	var roles: AiRoleRegistry = AiRoleRegistryClass.new()
	if not roles.load_default():
		for message: String in roles.errors:
			errors.append("AI roles 校验失败：%s" % message)
		return
	var directives: AiDirectiveRegistry = AiDirectiveRegistryClass.new()
	if not directives.load_default(roles):
		for message: String in directives.errors:
			errors.append("AI directives 校验失败：%s" % message)
	_validate_profile_tactics(errors, roles)
	_validate_unit_tactics(errors, roles)
	_validate_map_tactics(errors, roles)


static func _validate_profile_tactics(errors: Array[String], roles: AiRoleRegistry) -> void:
	for name: String in _sorted_json_files("res://data/ai/profiles"):
		var data: Dictionary = ConfigLoader.read_json("res://data/ai/profiles/" + name)
		if data.is_empty() or not data.has("tactical"):
			continue
		var layer_errors: Array[String] = AiTacticalResolverClass.validate_layer(data["tactical"], "profile_default(%s)" % name, roles)
		for message: String in layer_errors:
			errors.append("AI profile tactical 错误（%s）：%s" % [name, message])


static func _validate_unit_tactics(errors: Array[String], roles: AiRoleRegistry) -> void:
	for name: String in _sorted_json_files("res://data/units"):
		var config: Dictionary = ConfigLoader.read_json("res://data/units/" + name)
		if config.is_empty():
			continue
		_validate_unit_tactics_data(name, config, errors, roles)


## P5：敌方单位必须存在且非空 tactical 块（行为差异只能来自数据/角色/原语）；玩家角色不强制。
## 所有单位（含玩家）只要提供 tactical（或 profile 提供 tactical）均按既有解析器校验合法性。
static func _validate_unit_tactics_data(file_name: String, config: Dictionary, errors: Array[String], roles: AiRoleRegistry) -> void:
	var side_hint: String = str(config.get("side_hint", "")).to_lower()
	var raw_tactical: Variant = config.get("tactical", null)
	if side_hint == "enemy" and (not (raw_tactical is Dictionary) or (raw_tactical as Dictionary).is_empty()):
		errors.append("敌方单位缺少 tactical 块（P5 强制，行为差异只能来自数据/角色/原语）：%s" % file_name)
	var profile_id: String = str(config.get("ai_profile", "default"))
	var profile_tactical: Variant = _profile_tactical(profile_id)
	var resolved: Dictionary = AiTacticalResolverClass.resolve(raw_tactical, profile_tactical, null, roles)
	if not bool(resolved.get("ok", false)):
		for message: Variant in (resolved.get("errors", []) as Array):
			errors.append("单位 tactical 错误（%s）：%s" % [file_name, str(message)])

static func _validate_map_tactics(errors: Array[String], roles: AiRoleRegistry) -> void:
	for name: String in _sorted_json_files("res://data/maps"):
		var data: Dictionary = ConfigLoader.read_json("res://data/maps/" + name)
		if data.is_empty():
			continue
		var groups: Array = []
		var raw_units: Variant = data.get("units", null)
		if raw_units is Array:
			groups.append({"label": "units", "entries": raw_units})
		var raw_waves: Variant = data.get("waves", null)
		if raw_waves is Array:
			for wave_index: int in (raw_waves as Array).size():
				var wave: Variant = (raw_waves as Array)[wave_index]
				if wave is Dictionary and (wave as Dictionary).get("units", null) is Array:
					groups.append({"label": "waves[%d].units" % wave_index, "entries": (wave as Dictionary)["units"]})
		for group: Variant in groups:
			var group_dict: Dictionary = group as Dictionary
			var entries: Array = group_dict["entries"] as Array
			for entry_index: int in entries.size():
				var raw_entry: Variant = entries[entry_index]
				if not (raw_entry is Dictionary):
					continue
				var entry: Dictionary = raw_entry as Dictionary
				if not entry.has("tactical"):
					continue
				var config_id: String = str(entry.get("config", ""))
				if config_id.is_empty():
					continue
				var config_path: String = "res://data/units/%s.json" % config_id
				if not FileAccess.file_exists(config_path):
					continue
				var config: Dictionary = ConfigLoader.read_json(config_path)
				if config.is_empty():
					continue
				var profile_id: String = str(config.get("ai_profile", "default"))
				var resolved: Dictionary = AiTacticalResolverClass.resolve(
					config.get("tactical", null), _profile_tactical(profile_id), entry["tactical"], roles)
				if not bool(resolved.get("ok", false)):
					for message: Variant in (resolved.get("errors", []) as Array):
						errors.append("关卡 tactical 覆盖错误（%s %s[%d] config=%s）：%s" % [
							name, str(group_dict["label"]), entry_index, config_id, str(message)])


static func _profile_tactical(profile_id: String) -> Variant:
	if profile_id.is_empty() or not FileAccess.file_exists(Registry.ai_profile_path(profile_id)):
		return null
	var data: Dictionary = ConfigLoader.read_json(Registry.ai_profile_path(profile_id))
	if data.is_empty():
		return null
	return data.get("tactical", null)


static func _sorted_json_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.ends_with(".json") and not name.begins_with("_"):
			out.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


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


## §14/DEVELOPMENT.md：每个内容文件必须显式声明 volume（不默认 shared）。
## 只检查「归属字段是否存在且合法」；跨章引用方向由 VolumeAudit 负责。
## **由 ContentFamilies 派生**（边界④ 2026-12-07：一族只登记一次）。
static var VOLUME_CONTENT_DIRS: Array[String] = []


static func _static_init() -> void:
	for kind: String in ContentFamilies.owned_kinds():
		VOLUME_CONTENT_DIRS.append(ContentFamilies.dir_of(kind))


static func known_volumes() -> Array[String]:
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var out: Array[String] = []
	for key: String in volumes:
		out.append(key)
	return out


## 缺 volume 的报错文案（2026-12-07 用户关切：缺失是最隐蔽的红牌 —— 不报错、不崩溃，只是归属静默失控）。
## 单独抽成函数，是为了让测试能断言「文案真的点名了怎么修」，而不是只断言「报了一个错」。
static func missing_volume_hint(path: String) -> String:
	var hint: String = "内容缺 volume 归属（= 内容归属失控！）：" + path + " —— 请在 JSON 顶层加 "
	hint += "'volume': 'volN'（本章私有）或 'volume': 'shared'（多章共用/基础设施）。"
	hint += "不写不会崩，但章节隔离对它完全失效。"
	return hint


static func _validate_volumes(errors: Array[String]) -> void:
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	if int(manifest.get("schema_version", 0)) < 2:
		errors.append("content_manifest 需要 schema_version >= 2（缺失 volumes 章节归属）")
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	if volumes.is_empty():
		errors.append("content_manifest 缺 volumes（章节归属表）")
	var known: Array[String] = known_volumes()
	for dir_path: String in VOLUME_CONTENT_DIRS:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			continue
		for file: String in dir.get_files():
			if not file.ends_with(".json") or file.begins_with("_"):
				continue
			var path: String = dir_path + "/" + file
			var data: Dictionary = ConfigLoader.read_json(path)
			if data.is_empty():
				continue   # 损坏由各分类自己的校验报
			var volume: String = str(data.get("volume", ""))
			if volume.is_empty():
				errors.append(missing_volume_hint(path))
			elif not known.has(volume):
				errors.append("内容 volume 未在 manifest 登记：%s -> %s" % [path, volume])
	# 每卷声明的关卡必须存在
	for key: String in volumes:
		if key == "shared":
			continue
		var entry: Dictionary = volumes[key] as Dictionary
		for level_id: Variant in entry.get("levels", []):
			var level_path: String = "res://data/maps/%s.json" % str(level_id)
			if not FileAccess.file_exists(level_path):
				errors.append("volumes[%s] 声明的关卡不存在：%s" % [key, level_path])
