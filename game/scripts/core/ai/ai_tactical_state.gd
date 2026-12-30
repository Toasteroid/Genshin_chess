class_name AiTacticalState
extends RefCounted
## P1：敌人 AI 持久状态骨架（承诺/角色/小队黑板/来源快照）。
## 唯一所有者：BattleScenario.ai_state；写入入口：BattleScenario 生命周期/快照/事务；
## P1 不参与任何生产 AI 决策，仅建立可序列化/可回滚/可剪枝状态容器。
## 规则见 AI升级执行文档/P1_数据层与持久状态骨架_修改思路.md。

const Schema = preload("res://scripts/systems/ai/ai_tactical_schema.gd")
const SCHEMA_VERSION: int = 1

var schema_version: int = SCHEMA_VERSION
var round: int = 0
## side(int) -> SquadPlan Dictionary（P1 只存/取/序列化，不生成内容）
var squads: Dictionary = {}
## unit_id(int) -> 单位 AI 记忆 Dictionary（P1 空骨架，P2/P3 使用）
var units: Dictionary = {}
## unit_id(int) -> {field_path: source_layer}
var tactical_provenance: Dictionary = {}


func clear() -> void:
	schema_version = SCHEMA_VERSION
	round = 0
	squads.clear()
	units.clear()
	tactical_provenance.clear()


func set_tactical_provenance(unit_id: int, sources: Dictionary) -> bool:
	if unit_id < 0:
		push_error("AiTacticalState: 非法 unit_id %d（tactical_provenance）" % unit_id)
		return false
	var normalized: Dictionary = _normalize_sources(sources)
	if normalized.is_empty() and not sources.is_empty():
		push_error("AiTacticalState: tactical_provenance 数据非法（unit=%d）" % unit_id)
		return false
	tactical_provenance[unit_id] = normalized
	return true


func tactical_provenance_of(unit_id: int) -> Dictionary:
	var raw: Variant = tactical_provenance.get(unit_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func set_squad_plan(side: int, plan: Dictionary) -> void:
	squads[side] = plan.duplicate(true)


func squad_plan_of(side: int) -> Dictionary:
	var raw: Variant = squads.get(side, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func set_unit_memory(unit_id: int, data: Dictionary) -> void:
	units[unit_id] = data.duplicate(true)


func unit_memory_of(unit_id: int) -> Dictionary:
	var raw: Variant = units.get(unit_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


## 剪掉不在 valid_unit_ids 的单位及已知引用字段；未知字段保留（P2/P3 扩展字段不丢）。
func prune(valid_unit_ids: Array) -> void:
	var valid: Dictionary = {}
	for raw: Variant in valid_unit_ids:
		if _is_int_like(raw):
			valid[int(raw)] = true
	var unit_keys: Array = units.keys()
	for key: Variant in unit_keys:
		if not valid.has(int(key)):
			units.erase(key)
	var prov_keys: Array = tactical_provenance.keys()
	for key: Variant in prov_keys:
		if not valid.has(int(key)):
			tactical_provenance.erase(key)
	for side_key: Variant in squads.keys():
		var plan: Variant = squads[side_key]
		if plan is Dictionary:
			squads[side_key] = _prune_squad_plan(plan as Dictionary, valid)


func _prune_squad_plan(plan: Dictionary, valid: Dictionary) -> Dictionary:
	var out: Dictionary = plan.duplicate(true)
	if out.has("roles") and out["roles"] is Dictionary:
		var roles: Dictionary = (out["roles"] as Dictionary).duplicate(true)
		for key: Variant in roles.keys():
			var id: int = _to_int_or_negative(key)
			if id < 0 or not valid.has(id):
				roles.erase(key)
		out["roles"] = roles
	if out.has("anchor_cells") and out["anchor_cells"] is Dictionary:
		var anchors: Dictionary = (out["anchor_cells"] as Dictionary).duplicate(true)
		for key: Variant in anchors.keys():
			var id: int = _to_int_or_negative(key)
			if id < 0 or not valid.has(id):
				anchors.erase(key)
		out["anchor_cells"] = anchors
	if out.has("focus_target_id"):
		var focus_id: int = _to_int_or_negative(out["focus_target_id"])
		if focus_id < 0 or not valid.has(focus_id):
			out["focus_target_id"] = -1
	if out.has("protect_target_ids") and out["protect_target_ids"] is Array:
		var kept: Array = []
		for raw: Variant in (out["protect_target_ids"] as Array):
			var id: int = _to_int_or_negative(raw)
			if id >= 0 and valid.has(id):
				kept.append(id)
		out["protect_target_ids"] = kept
	return out


func to_dict() -> Dictionary:
	return {
		"schema_version": schema_version,
		"round": round,
		"squads": _sorted_int_key_dict(squads),
		"units": _sorted_int_key_dict(units),
		"tactical_provenance": _sorted_int_key_dict(tactical_provenance),
	}


func load_from_dict(raw: Variant) -> bool:
	if not (raw is Dictionary):
		push_error("AiTacticalState.load_from_dict: 数据必须是对象")
		return false
	var data: Dictionary = raw as Dictionary
	if not Schema.is_int_like(data.get("schema_version", null)) or int(data.get("schema_version", -1)) != SCHEMA_VERSION:
		push_error("AiTacticalState.load_from_dict: schema_version 非法（需要 %d）" % SCHEMA_VERSION)
		return false
	if not Schema.is_int_like(data.get("round", null)) or int(data.get("round", -1)) < 0:
		push_error("AiTacticalState.load_from_dict: round 必须是 int >=0")
		return false
	var raw_squads: Variant = data.get("squads", null)
	var raw_units: Variant = data.get("units", null)
	var raw_prov: Variant = data.get("tactical_provenance", null)
	if not (raw_squads is Dictionary) or not (raw_units is Dictionary) or not (raw_prov is Dictionary):
		push_error("AiTacticalState.load_from_dict: squads/units/tactical_provenance 必须是对象")
		return false
	var new_squads: Dictionary = {}
	for key: Variant in (raw_squads as Dictionary).keys():
		var side_id: int = _parse_int_key(key)
		if side_id < 0:
			push_error("AiTacticalState.load_from_dict: squads 含非法 side 键：%s" % str(key))
			return false
		var plan: Variant = (raw_squads as Dictionary)[key]
		if not (plan is Dictionary):
			push_error("AiTacticalState.load_from_dict: squads[%s] 必须是对象" % str(key))
			return false
		new_squads[side_id] = (plan as Dictionary).duplicate(true)
	var new_units: Dictionary = {}
	for key: Variant in (raw_units as Dictionary).keys():
		var unit_key: int = _parse_int_key(key)
		if unit_key < 0:
			push_error("AiTacticalState.load_from_dict: units 含非法 unit_id 键：%s" % str(key))
			return false
		var memory: Variant = (raw_units as Dictionary)[key]
		if not (memory is Dictionary):
			push_error("AiTacticalState.load_from_dict: units[%s] 必须是对象" % str(key))
			return false
		new_units[unit_key] = (memory as Dictionary).duplicate(true)
	var new_prov: Dictionary = {}
	for key: Variant in (raw_prov as Dictionary).keys():
		var prov_key: int = _parse_int_key(key)
		if prov_key < 0:
			push_error("AiTacticalState.load_from_dict: tactical_provenance 含非法 unit_id 键：%s" % str(key))
			return false
		var raw_sources: Variant = (raw_prov as Dictionary)[key]
		if not (raw_sources is Dictionary):
			push_error("AiTacticalState.load_from_dict: tactical_provenance[%s] 必须是对象" % str(key))
			return false
		var sources: Dictionary = _normalize_sources(raw_sources as Dictionary)
		if sources.size() != (raw_sources as Dictionary).size():
			push_error("AiTacticalState.load_from_dict: tactical_provenance[%s] 含非法来源标签" % str(key))
			return false
		new_prov[prov_key] = sources
	# 校验通过后才提交，失败时保持原状态不变
	schema_version = SCHEMA_VERSION
	round = int(data["round"])
	squads = new_squads
	units = new_units
	tactical_provenance = new_prov
	return true


## 确定性缓存签名：与输入数组顺序无关（内部排序去重）。
static func build_sync_signature(round_number: int, side: int, alive_unit_ids: Array, fragile_unit_ids: Array) -> String:
	var alive: Array[String] = _sorted_id_strings(alive_unit_ids)
	var fragile: Array[String] = _sorted_id_strings(fragile_unit_ids)
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("round=%d|side=%d|units=%s|fragile=%s" % [round_number, side, ",".join(alive), ",".join(fragile)]).to_utf8_buffer())
	return ctx.finish().hex_encode()


static func _sorted_id_strings(raw_ids: Array) -> Array[String]:
	var seen: Dictionary = {}
	for raw: Variant in raw_ids:
		if _is_int_like(raw):
			seen[int(raw)] = true
	var ints: Array[int] = []
	for key: Variant in seen.keys():
		ints.append(int(key))
	ints.sort()
	var out: Array[String] = []
	for value: int in ints:
		out.append(str(value))
	return out


static func _normalize_sources(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = raw.keys()
	keys.sort()
	for key: Variant in keys:
		var path: String = str(key)
		var value: Variant = raw[key]
		if path.is_empty() or not (value is String) or not Schema.SOURCE_LABELS.has(str(value)):
			continue
		out[path] = str(value)
	return out


static func _sorted_int_key_dict(raw: Dictionary) -> Dictionary:
	var keys: Array = raw.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) < int(b))
	var out: Dictionary = {}
	for key: Variant in keys:
		var value: Variant = raw[key]
		if value is Dictionary:
			out[str(int(key))] = _string_keys_sorted_deep(value as Dictionary)
		else:
			out[str(int(key))] = _deep_copy(value)
	return out


static func _string_keys_sorted_deep(raw: Dictionary) -> Dictionary:
	var keys: Array = raw.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	var out: Dictionary = {}
	for key: Variant in keys:
		var value: Variant = raw[key]
		if value is Dictionary:
			out[str(key)] = _string_keys_sorted_deep(value as Dictionary)
		elif value is Array:
			out[str(key)] = _deep_copy_array(value as Array)
		else:
			out[str(key)] = value
	return out


static func _deep_copy(value: Variant) -> Variant:
	if value is Dictionary:
		return _string_keys_sorted_deep(value as Dictionary)
	if value is Array:
		return _deep_copy_array(value as Array)
	return value


static func _deep_copy_array(raw: Array) -> Array:
	var out: Array = []
	for item: Variant in raw:
		out.append(_deep_copy(item))
	return out


static func _is_int_like(value: Variant) -> bool:
	if not Schema.is_int_like(value):
		return false
	return true


static func _parse_int_key(value: Variant) -> int:
	if _is_int_like(value):
		return int(value)
	if value is String and (value as String).is_valid_int():
		var parsed: int = int(value)
		if parsed >= 0:
			return parsed
	return -1


static func _to_int_or_negative(value: Variant) -> int:
	if _is_int_like(value):
		return int(value)
	if value is String and (value as String).is_valid_int():
		return int(value)
	return -1
