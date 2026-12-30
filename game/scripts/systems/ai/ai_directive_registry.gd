class_name AiDirectiveRegistry
extends RefCounted
## P1：小队指令/槽位/规则注册表（data/ai/directives.json 的唯一读取入口；只读、不做规则求值）。

const Schema = preload("res://scripts/systems/ai/ai_tactical_schema.gd")
const DEFAULT_PATH: String = "res://data/ai/directives.json"
const REQUIRED_DIRECTIVE_IDS: Array[String] = ["PUSH", "HOLD", "FOCUS", "FLANK", "ESCORT", "RETREAT", "BOSS_PHASE"]

var errors: Array[String] = []
var directives: Dictionary = {}


func load_default(role_registry: AiRoleRegistry = null) -> bool:
	return load_from(DEFAULT_PATH, role_registry)


func load_from(path: String, role_registry: AiRoleRegistry = null) -> bool:
	errors.clear()
	directives.clear()
	if role_registry == null:
		role_registry = AiRoleRegistry.new()
		if not role_registry.load_default():
			errors.append("无法加载 roles.json，指令角色引用无法校验")
			push_error("AiDirectiveRegistry: 无法加载 roles.json")
			return false
	elif not role_registry.errors.is_empty():
		errors.append("角色注册表包含错误，指令无法校验")
		push_error("AiDirectiveRegistry: 角色注册表包含错误")
		return false
	if not FileAccess.file_exists(path):
		errors.append("directives 文件不存在：%s" % path)
		push_error("AiDirectiveRegistry: directives 文件不存在：%s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("directives 无法解析为对象：%s" % path)
		push_error("AiDirectiveRegistry: directives 无法解析为对象：%s" % path)
		return false
	var data: Dictionary = parsed as Dictionary
	for key: Variant in data.keys():
		if not ["schema_version", "directives"].has(str(key)):
			errors.append("directives 未知顶层字段：%s" % str(key))
	if not Schema.is_int_like(data.get("schema_version", 0)) or int(data.get("schema_version", 0)) < 1:
		errors.append("directives 缺合法 schema_version")
	var raw_directives: Variant = data.get("directives", null)
	if not (raw_directives is Dictionary):
		errors.append("directives.directives 必须是对象")
		push_error("AiDirectiveRegistry: directives.directives 必须是对象")
		return false
	var entries: Dictionary = raw_directives as Dictionary
	for required: String in REQUIRED_DIRECTIVE_IDS:
		if not entries.has(required):
			errors.append("directives 缺少初始指令：%s" % required)
	var keys: Array = entries.keys()
	keys.sort()
	for key: Variant in keys:
		var did: String = str(key)
		var raw_entry: Variant = entries[key]
		if not (raw_entry is Dictionary):
			errors.append("directives.%s 必须是对象" % did)
			continue
		_validate_directive(did, raw_entry as Dictionary, role_registry)
	if not errors.is_empty():
		push_error("AiDirectiveRegistry: %d 项错误（%s）" % [errors.size(), path])
		return false
	return true


func has_directive(directive_id: String) -> bool:
	return directives.has(directive_id)


func directive_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in directives.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func directive(directive_id: String) -> Dictionary:
	var raw: Variant = directives.get(directive_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func _validate_directive(did: String, entry: Dictionary, role_registry: AiRoleRegistry) -> void:
	for field: Variant in entry.keys():
		if not ["display_name", "slot_demands", "weight_mul", "rules"].has(str(field)):
			errors.append("directives.%s 未知字段：%s" % [did, str(field)])
	var display_name: Variant = entry.get("display_name", null)
	if not (display_name is String) or str(display_name).strip_edges().is_empty():
		errors.append("directives.%s.display_name 必须是非空字符串" % did)
	_validate_slot_demands(did, entry.get("slot_demands", null), role_registry)
	_validate_weight_mul(did, entry.get("weight_mul", null))
	_validate_rules(did, entry.get("rules", null))
	var clean: Dictionary = {
		"display_name": str(display_name) if display_name is String else "",
		"slot_demands": _clean_int_dict(entry.get("slot_demands", null)),
		"weight_mul": _clean_float_dict(entry.get("weight_mul", null)),
		"rules": entry.get("rules", []),
	}
	directives[did] = clean


func _clean_int_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			out[str(key)] = int((raw as Dictionary)[key])
	return out


func _clean_float_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			out[str(key)] = float((raw as Dictionary)[key])
	return out


func _validate_slot_demands(did: String, raw: Variant, role_registry: AiRoleRegistry) -> void:
	if not (raw is Dictionary):
		errors.append("directives.%s.slot_demands 必须是对象" % did)
		return
	if (raw as Dictionary).is_empty():
		errors.append("directives.%s.slot_demands 不能为空" % did)
		return
	for key: Variant in (raw as Dictionary).keys():
		var role_id: String = str(key)
		if not role_registry.has_role(role_id):
			errors.append("directives.%s.slot_demands 未知角色：%s" % [did, role_id])
		if not Schema.is_int_like((raw as Dictionary)[key]) or int((raw as Dictionary)[key]) < 0:
			errors.append("directives.%s.slot_demands.%s 必须是 int >=0" % [did, role_id])


func _validate_weight_mul(did: String, raw: Variant) -> void:
	if not (raw is Dictionary):
		errors.append("directives.%s.weight_mul 必须是对象" % did)
		return
	for key: Variant in (raw as Dictionary).keys():
		var weight_key: String = str(key)
		if not Schema.DIRECTIVE_WEIGHT_KEYS.has(weight_key):
			errors.append("directives.%s.weight_mul 未知权重键：%s" % [did, weight_key])
			continue
		var value: Variant = (raw as Dictionary)[key]
		if not Schema.is_number(value) or float(value) < 0.0:
			errors.append("directives.%s.weight_mul.%s 必须是有限非负数字" % [did, weight_key])


func _validate_rules(did: String, raw: Variant) -> void:
	if not (raw is Array):
		errors.append("directives.%s.rules 必须是数组" % did)
		return
	var rules: Array = raw as Array
	if rules.is_empty():
		errors.append("directives.%s.rules 不能为空" % did)
		return
	for index: int in rules.size():
		var rule: Variant = rules[index]
		if not (rule is Dictionary):
			errors.append("directives.%s.rules[%d] 必须是对象" % [did, index])
			continue
		var rule_dict: Dictionary = rule as Dictionary
		for field: Variant in rule_dict.keys():
			if not ["priority", "when"].has(str(field)):
				errors.append("directives.%s.rules[%d] 未知字段：%s" % [did, index, str(field)])
		if not Schema.is_int_like(rule_dict.get("priority", null)):
			errors.append("directives.%s.rules[%d].priority 必须是 int" % [did, index])
		var when: Variant = rule_dict.get("when", null)
		if not (when is Dictionary):
			errors.append("directives.%s.rules[%d].when 必须是对象" % [did, index])
			continue
		_validate_when(did, index, when as Dictionary)


func _validate_when(did: String, index: int, when: Dictionary) -> void:
	for key: Variant in when.keys():
		var cond_key: String = str(key)
		var value: Variant = when[key]
		if not Schema.DIRECTIVE_CONDITION_KEYS.has(cond_key):
			errors.append("directives.%s.rules[%d].when 未知条件：%s" % [did, index, cond_key])
			continue
		match cond_key:
			"enemies_visible_min", "squad_flankers_min", "squad_supports_min":
				if not Schema.is_int_like(value) or int(value) < 0:
					errors.append("directives.%s.rules[%d].when.%s 必须是 int >=0" % [did, index, cond_key])
			"outnumbered", "has_fragile_high_value":
				if typeof(value) != TYPE_BOOL:
					errors.append("directives.%s.rules[%d].when.%s 必须是 bool" % [did, index, cond_key])
			"hp_ratio_below":
				if not Schema.is_number(value) or float(value) <= 0.0 or float(value) > 1.0:
					errors.append("directives.%s.rules[%d].when.hp_ratio_below 必须在 (0,1]" % [did, index])
			"mission_tags_any":
				if not (value is Array) or (value as Array).is_empty():
					errors.append("directives.%s.rules[%d].when.mission_tags_any 必须是非空字符串数组" % [did, index])
				elif value is Array:
					for tag: Variant in (value as Array):
						if not (tag is String) or str(tag).strip_edges().is_empty():
							errors.append("directives.%s.rules[%d].when.mission_tags_any 含空/非字符串项" % [did, index])
