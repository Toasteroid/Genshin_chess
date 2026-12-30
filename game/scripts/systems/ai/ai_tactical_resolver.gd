class_name AiTacticalResolver
extends RefCounted
## P1：tactical 三层+系统默认的字段级合并解析器（含来源追踪与受约束覆盖校验）。
## 优先级：entry_override > unit_json > profile_default > system_default。
## 规则详见 AI升级执行文档/P1_数据层与持久状态骨架_修改思路.md；不参与生产 AI 决策。

const Schema = preload("res://scripts/systems/ai/ai_tactical_schema.gd")


## 校验单层 tactical 数据；declared_unit_layer 非空时按「关卡覆盖层」规则校验声明子键约束。
static func validate_layer(layer: Variant, layer_label: String, role_registry: AiRoleRegistry,
		declared_unit_layer: Variant = null) -> Array[String]:
	var errors: Array[String] = []
	if layer == null:
		return errors
	if not (layer is Dictionary):
		errors.append("%s: tactical 必须是对象" % layer_label)
		return errors
	var data: Dictionary = layer as Dictionary
	for key: Variant in data.keys():
		if not Schema.TOP_FIELDS.has(str(key)):
			errors.append("%s: 未知 tactical 字段 %s（schema 不允许）" % [layer_label, str(key)])
	if data.has("tags"):
		_validate_tags(layer_label, data["tags"], role_registry, errors)
	if data.has("role_fit"):
		_validate_role_fit(layer_label, data["role_fit"], role_registry, errors)
	if data.has("behaviors"):
		_validate_behaviors(layer_label, data["behaviors"], errors)
	if data.has("threat_priority"):
		if not Schema.in_range(data["threat_priority"], Schema.THREAT_PRIORITY_MIN, Schema.THREAT_PRIORITY_MAX):
			errors.append("%s: threat_priority 必须在 [%s,%s]" % [
				layer_label, str(Schema.THREAT_PRIORITY_MIN), str(Schema.THREAT_PRIORITY_MAX)])
	if data.has("enabled_primitives"):
		_validate_enabled_primitives(layer_label, data["enabled_primitives"], role_registry, errors)
	if declared_unit_layer != null:
		_validate_override_declared(data, layer_label, declared_unit_layer, errors)
	return errors


static func resolve(unit_layer: Variant, profile_layer: Variant, entry_layer: Variant,
		role_registry: AiRoleRegistry) -> Dictionary:
	var errors: Array[String] = []
	var failed_values: Dictionary = Schema.system_defaults()
	var failed_sources: Dictionary = Schema.system_sources()
	if role_registry == null:
		errors.append("role_registry 为空")
		return {"ok": false, "values": failed_values, "sources": failed_sources, "errors": errors}
	if not role_registry.errors.is_empty():
		errors.append("role_registry 包含错误，无法解析 tactical")
		return {"ok": false, "values": failed_values, "sources": failed_sources, "errors": errors}
	if profile_layer != null:
		errors.append_array(validate_layer(profile_layer, Schema.SOURCE_PROFILE, role_registry))
	if unit_layer != null:
		errors.append_array(validate_layer(unit_layer, Schema.SOURCE_UNIT, role_registry))
	if entry_layer != null:
		var declared: Variant = unit_layer if unit_layer is Dictionary else {}
		errors.append_array(validate_layer(entry_layer, Schema.SOURCE_ENTRY, role_registry, declared))
	if not errors.is_empty():
		return {"ok": false, "values": failed_values, "sources": failed_sources, "errors": errors}

	var values: Dictionary = Schema.system_defaults()
	var sources: Dictionary = Schema.system_sources()
	_apply_layer(values, sources, profile_layer, Schema.SOURCE_PROFILE)
	_apply_layer(values, sources, unit_layer, Schema.SOURCE_UNIT)
	_apply_layer(values, sources, entry_layer, Schema.SOURCE_ENTRY)
	var merged_errors: Array[String] = _validate_merged(values, role_registry)
	if not merged_errors.is_empty():
		return {"ok": false, "values": failed_values, "sources": failed_sources, "errors": merged_errors}
	return {
		"ok": true,
		"values": _normalize_values(values),
		"sources": _sorted_dict(sources),
		"errors": [],
	}


static func _validate_tags(label: String, raw: Variant, role_registry: AiRoleRegistry, errors: Array[String]) -> void:
	if not (raw is Array):
		errors.append("%s: tags 必须是字符串数组" % label)
		return
	var seen: Dictionary = {}
	for item: Variant in (raw as Array):
		if not (item is String) or str(item).strip_edges().is_empty():
			errors.append("%s: tags 含空/非字符串项" % label)
			continue
		var tag: String = str(item)
		if not role_registry.is_valid_tag(tag):
			errors.append("%s: tags 含未知标签 %s" % [label, tag])
			continue
		if seen.has(tag):
			errors.append("%s: tags 重复：%s" % [label, tag])
			continue
		seen[tag] = true


static func _validate_role_fit(label: String, raw: Variant, role_registry: AiRoleRegistry, errors: Array[String]) -> void:
	if not (raw is Dictionary):
		errors.append("%s: role_fit 必须是对象" % label)
		return
	for key: Variant in (raw as Dictionary).keys():
		var role_id: String = str(key)
		if not role_registry.has_role(role_id):
			errors.append("%s: role_fit 含未知角色 %s" % [label, role_id])
			continue
		if not Schema.in_range((raw as Dictionary)[key], Schema.ROLE_FIT_MIN, Schema.ROLE_FIT_MAX):
			errors.append("%s: role_fit.%s 必须在 [%s,%s]" % [label, role_id, str(Schema.ROLE_FIT_MIN), str(Schema.ROLE_FIT_MAX)])


static func _validate_behaviors(label: String, raw: Variant, errors: Array[String]) -> void:
	if not (raw is Dictionary):
		errors.append("%s: behaviors 必须是对象" % label)
		return
	for key: Variant in (raw as Dictionary).keys():
		var behavior_key: String = str(key)
		if not Schema.BEHAVIOR_KEYS.has(behavior_key):
			errors.append("%s: behaviors 未知键 %s" % [label, behavior_key])
			continue
		var value: Variant = (raw as Dictionary)[key]
		if behavior_key == "prefer_band":
			if not Schema.is_valid_prefer_band(value):
				errors.append("%s: behaviors.prefer_band 必须为空数组或 [low,high] 且 0<=low<high<=1" % label)
		elif not Schema.in_range(value, Schema.BEHAVIOR_MIN, Schema.BEHAVIOR_MAX):
			errors.append("%s: behaviors.%s 必须在 [%s,%s]" % [label, behavior_key, str(Schema.BEHAVIOR_MIN), str(Schema.BEHAVIOR_MAX)])


static func _validate_enabled_primitives(label: String, raw: Variant, role_registry: AiRoleRegistry, errors: Array[String]) -> void:
	if not (raw is Dictionary):
		errors.append("%s: enabled_primitives 必须是对象" % label)
		return
	for key: Variant in (raw as Dictionary).keys():
		var primitive_id: String = str(key)
		if not role_registry.has_primitive(primitive_id):
			errors.append("%s: enabled_primitives 含未知原语 %s" % [label, primitive_id])
			continue
		if not Schema.in_range((raw as Dictionary)[key], Schema.PRIMITIVE_WEIGHT_MIN, Schema.PRIMITIVE_WEIGHT_MAX):
			errors.append("%s: enabled_primitives.%s 必须在 [%s,%s]" % [
				label, primitive_id, str(Schema.PRIMITIVE_WEIGHT_MIN), str(Schema.PRIMITIVE_WEIGHT_MAX)])


static func _validate_override_declared(entry: Dictionary, label: String, declared_raw: Variant, errors: Array[String]) -> void:
	if not (declared_raw is Dictionary) or (declared_raw as Dictionary).is_empty():
		if not entry.is_empty():
			var field_names: Array[String] = []
			for key: Variant in entry.keys():
				field_names.append(str(key))
			field_names.sort()
			errors.append("%s: 单位 JSON 没有 tactical 块，禁止任何覆盖：%s" % [label, ", ".join(field_names)])
		return
	var declared: Dictionary = declared_raw as Dictionary
	for key: Variant in entry.keys():
		var field: String = str(key)
		if not Schema.TOP_FIELDS.has(field):
			continue
		if not declared.has(field):
			errors.append("%s: 字段 %s 未在 unit_json 声明，禁止覆盖" % [label, field])
			continue
		if field == "role_fit" or field == "behaviors" or field == "enabled_primitives":
			var sub_entry: Variant = entry[key]
			if not (sub_entry is Dictionary):
				continue
			var declared_sub: Variant = declared.get(field, null)
			for sub_key: Variant in (sub_entry as Dictionary).keys():
				if not (declared_sub is Dictionary) or not (declared_sub as Dictionary).has(str(sub_key)):
					errors.append("%s: %s.%s 未在 unit_json 声明，禁止覆盖" % [label, field, str(sub_key)])


static func _apply_layer(values: Dictionary, sources: Dictionary, layer: Variant, source_label: String) -> void:
	if not (layer is Dictionary):
		return
	var data: Dictionary = layer as Dictionary
	if data.has("tags"):
		values["tags"] = (data["tags"] as Array).duplicate(true)
		sources["tags"] = source_label
	if data.has("threat_priority"):
		values["threat_priority"] = float(data["threat_priority"])
		sources["threat_priority"] = source_label
	if data.has("role_fit") and data["role_fit"] is Dictionary:
		var role_fit: Dictionary = data["role_fit"] as Dictionary
		for key: Variant in role_fit.keys():
			var role_id: String = str(key)
			(values["role_fit"] as Dictionary)[role_id] = float(role_fit[key])
			sources["role_fit." + role_id] = source_label
	if data.has("behaviors") and data["behaviors"] is Dictionary:
		var behaviors: Dictionary = data["behaviors"] as Dictionary
		for key: Variant in behaviors.keys():
			var behavior_key: String = str(key)
			var path: String = "behaviors." + behavior_key
			if behavior_key == "prefer_band":
				(values["behaviors"] as Dictionary)[behavior_key] = (behaviors[key] as Array).duplicate(true)
			else:
				(values["behaviors"] as Dictionary)[behavior_key] = float(behaviors[key])
			sources[path] = source_label
	if data.has("enabled_primitives") and data["enabled_primitives"] is Dictionary:
		var primitives: Dictionary = data["enabled_primitives"] as Dictionary
		for key: Variant in primitives.keys():
			var primitive_id: String = str(key)
			(values["enabled_primitives"] as Dictionary)[primitive_id] = float(primitives[key])
			sources["enabled_primitives." + primitive_id] = source_label


static func _validate_merged(values: Dictionary, role_registry: AiRoleRegistry) -> Array[String]:
	var errors: Array[String] = validate_layer(values, "merged", role_registry)
	var enabled: Dictionary = values.get("enabled_primitives", {}) as Dictionary
	if enabled.is_empty():
		return errors
	var role_fit: Dictionary = values.get("role_fit", {}) as Dictionary
	if role_fit.is_empty():
		errors.append("merged: enabled_primitives 需要 role_fit 至少声明一个角色（原语集合以角色定义为准）")
		return errors
	var allowed: Dictionary = {}
	for role_key: Variant in role_fit.keys():
		if float(role_fit[role_key]) > 0.0:
			for primitive_id: String in role_registry.enabled_primitives_of(str(role_key)):
				allowed[primitive_id] = true
	for primitive_key: Variant in enabled.keys():
		var primitive_id: String = str(primitive_key)
		if not allowed.has(primitive_id):
			errors.append("merged: enabled_primitives.%s 不属于当前 role_fit 角色允许的原语集合" % primitive_id)
	return errors


static func _normalize_values(values: Dictionary) -> Dictionary:
	var behaviors_src: Dictionary = values.get("behaviors", {}) as Dictionary
	var behaviors: Dictionary = {}
	for key: String in Schema.BEHAVIOR_KEYS:
		if key == "prefer_band":
			behaviors[key] = (behaviors_src.get(key, []) as Array).duplicate(true)
		else:
			behaviors[key] = float(behaviors_src.get(key, 0.0))
	return {
		"tags": (values.get("tags", []) as Array).duplicate(true),
		"role_fit": _sorted_dict(values.get("role_fit", {}) as Dictionary),
		"behaviors": behaviors,
		"threat_priority": float(values.get("threat_priority", Schema.THREAT_PRIORITY_DEFAULT)),
		"enabled_primitives": _sorted_dict(values.get("enabled_primitives", {}) as Dictionary),
	}


static func _sorted_dict(raw: Dictionary) -> Dictionary:
	var keys: Array = raw.keys()
	keys.sort()
	var out: Dictionary = {}
	for key: Variant in keys:
		out[str(key)] = raw[key]
	return out
