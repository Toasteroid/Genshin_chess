class_name AiRoleRegistry
extends RefCounted
## P1：角色/原语/允许标签注册表（data/ai/roles.json 的唯一读取入口；只读、无战斗逻辑）。

const Schema = preload("res://scripts/systems/ai/ai_tactical_schema.gd")
const DEFAULT_PATH: String = "res://data/ai/roles.json"
const REQUIRED_ROLE_IDS: Array[String] = ["anchor", "vanguard", "fire_support", "flanker", "artillery", "protector"]

var errors: Array[String] = []
var tags: Array[String] = []
var primitives: Array[String] = []
var roles: Dictionary = {}


func load_default() -> bool:
	return load_from(DEFAULT_PATH)


func load_from(path: String) -> bool:
	errors.clear()
	tags.clear()
	primitives.clear()
	roles.clear()
	if not FileAccess.file_exists(path):
		errors.append("roles 文件不存在：%s" % path)
		push_error("AiRoleRegistry: roles 文件不存在：%s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("roles 无法解析为对象：%s" % path)
		push_error("AiRoleRegistry: roles 无法解析为对象：%s" % path)
		return false
	var data: Dictionary = parsed as Dictionary
	for key: Variant in data.keys():
		if not ["schema_version", "tags", "primitives", "roles"].has(str(key)):
			errors.append("roles 未知顶层字段：%s" % str(key))
	if not Schema.is_int_like(data.get("schema_version", 0)) or int(data.get("schema_version", 0)) < 1:
		errors.append("roles 缺合法 schema_version")
	_validate_tags(data.get("tags", null))
	_validate_primitives(data.get("primitives", null))
	_validate_roles(data.get("roles", null))
	if not errors.is_empty():
		push_error("AiRoleRegistry: %d 项错误（%s）" % [errors.size(), path])
		return false
	return true


func role_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in roles.keys():
		ids.append(str(key))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var pa: int = int((roles[a] as Dictionary).get("slot_priority", 0))
		var pb: int = int((roles[b] as Dictionary).get("slot_priority", 0))
		if pa != pb:
			return pa < pb
		return a < b)
	return ids


func has_role(role_id: String) -> bool:
	return roles.has(role_id)


func has_primitive(primitive_id: String) -> bool:
	return primitives.has(primitive_id)


func is_valid_tag(tag: String) -> bool:
	return tags.has(tag)


func primitive_ids() -> Array[String]:
	var ids: Array[String] = primitives.duplicate()
	ids.sort()
	return ids


func role_definition(role_id: String) -> Dictionary:
	var raw: Variant = roles.get(role_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func enabled_primitives_of(role_id: String) -> Array[String]:
	var out: Array[String] = []
	var role: Dictionary = role_definition(role_id)
	for raw: Variant in (role.get("enabled_primitives", []) as Array):
		out.append(str(raw))
	return out


func _validate_tags(raw: Variant) -> void:
	if not (raw is Array):
		errors.append("roles.tags 必须是字符串数组")
		return
	var seen: Dictionary = {}
	for item: Variant in (raw as Array):
		var tag: String = str(item)
		if not (item is String) or tag.is_empty():
			errors.append("roles.tags 含空/非字符串项")
			continue
		if seen.has(tag):
			errors.append("roles.tags 重复：%s" % tag)
			continue
		seen[tag] = true
		tags.append(tag)
	if tags.is_empty():
		errors.append("roles.tags 不能为空")


func _validate_primitives(raw: Variant) -> void:
	if not (raw is Dictionary):
		errors.append("roles.primitives 必须是对象")
		return
	var data: Dictionary = raw as Dictionary
	if data.is_empty():
		errors.append("roles.primitives 不能为空")
		return
	var keys: Array = data.keys()
	keys.sort()
	for key: Variant in keys:
		var pid: String = str(key)
		var desc: Variant = data[key]
		if pid.strip_edges().is_empty():
			errors.append("roles.primitives 含空 id")
			continue
		if not (desc is String) or str(desc).strip_edges().is_empty():
			errors.append("roles.primitives.%s 缺说明" % pid)
		if primitives.has(pid):
			errors.append("roles.primitives 重复：%s" % pid)
			continue
		primitives.append(pid)


func _validate_roles(raw: Variant) -> void:
	if not (raw is Dictionary):
		errors.append("roles.roles 必须是对象")
		return
	var data: Dictionary = raw as Dictionary
	for required: String in REQUIRED_ROLE_IDS:
		if not data.has(required):
			errors.append("roles 缺少初始角色：%s" % required)
	var keys: Array = data.keys()
	keys.sort()
	for key: Variant in keys:
		var role_id: String = str(key)
		var entry: Variant = data[key]
		if not (entry is Dictionary):
			errors.append("roles.%s 必须是对象" % role_id)
			continue
		var role: Dictionary = entry as Dictionary
		for field: Variant in role.keys():
			if not ["display_name", "icon", "slot_priority", "summary", "enabled_primitives", "default_weights"].has(str(field)):
				errors.append("roles.%s 未知字段：%s" % [role_id, str(field)])
		for text_field: String in ["display_name", "icon", "summary"]:
			var text: Variant = role.get(text_field, null)
			if not (text is String) or str(text).strip_edges().is_empty():
				errors.append("roles.%s.%s 必须是非空字符串" % [role_id, text_field])
		if not Schema.is_int_like(role.get("slot_priority", null)) or int(role.get("slot_priority", 0)) < 0:
			errors.append("roles.%s.slot_priority 必须是 int >=0" % role_id)
		var base_role: Dictionary = role.duplicate(true)
		_validate_role_primitives(role_id, role.get("enabled_primitives", null))
		_validate_default_weights(role_id, role.get("default_weights", null))
		roles[role_id] = base_role


func _validate_role_primitives(role_id: String, raw: Variant) -> void:
	if not (raw is Array):
		errors.append("roles.%s.enabled_primitives 必须是数组" % role_id)
		return
	var arr: Array = raw as Array
	if arr.is_empty():
		errors.append("roles.%s.enabled_primitives 不能为空" % role_id)
		return
	var seen: Dictionary = {}
	for item: Variant in arr:
		var pid: String = str(item)
		if not (item is String) or not primitives.has(pid):
			errors.append("roles.%s.enabled_primitives 含未知原语：%s" % [role_id, pid])
			continue
		if seen.has(pid):
			errors.append("roles.%s.enabled_primitives 重复：%s" % [role_id, pid])
			continue
		seen[pid] = true


func _validate_default_weights(role_id: String, raw: Variant) -> void:
	if raw == null:
		return
	if not (raw is Dictionary):
		errors.append("roles.%s.default_weights 必须是对象" % role_id)
		return
	var data: Dictionary = raw as Dictionary
	for key: Variant in data.keys():
		var weight_key: String = str(key)
		if not Schema.SCALAR_BEHAVIOR_KEYS.has(weight_key):
			errors.append("roles.%s.default_weights 未知行为键：%s" % [role_id, weight_key])
			continue
		if not Schema.in_range(data[key], Schema.BEHAVIOR_MIN, Schema.BEHAVIOR_MAX):
			errors.append("roles.%s.default_weights.%s 超出范围 [%s,%s]" % [role_id, weight_key, str(Schema.BEHAVIOR_MIN), str(Schema.BEHAVIOR_MAX)])
