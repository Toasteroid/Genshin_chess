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
## P2.3：unit_id(int) -> {target, position, plan} 承诺槽（结构见 AiCommitmentTracker；旧数据缺字段=空）
var commitments: Dictionary = {}
const COMMITMENT_SLOTS: Array[String] = ["target", "position", "plan"]


func clear() -> void:
	schema_version = SCHEMA_VERSION
	round = 0
	squads.clear()
	units.clear()
	tactical_provenance.clear()
	commitments.clear()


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


func commitment_of(unit_id: int) -> Dictionary:
	var raw: Variant = commitments.get(unit_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func set_commitment(unit_id: int, data: Dictionary) -> bool:
	if unit_id < 0:
		push_error("AiTacticalState: 非法 unit_id %d（commitments）" % unit_id)
		return false
	var normalized: Variant = _normalize_commitment(data, "commitments[%d]" % unit_id)
	if normalized == null:
		return false
	if (normalized as Dictionary).is_empty():
		commitments.erase(unit_id)
	else:
		commitments[unit_id] = normalized
	return true


func clear_commitment(unit_id: int) -> void:
	commitments.erase(unit_id)


func clear_commitments() -> void:
	commitments.clear()


## 清理无效单位与过期承诺槽；返回移除的单位/槽计数（只删本所有者数据）。
func prune_commitments(valid_unit_ids: Array, current_round: int) -> int:
	var valid: Dictionary = {}
	for raw: Variant in valid_unit_ids:
		if _is_int_like(raw):
			valid[int(raw)] = true
	var removed: int = 0
	for key: Variant in commitments.keys():
		if not valid.has(int(key)):
			commitments.erase(key)
			removed += 1
			continue
		var raw_c: Variant = commitments[key]
		if not (raw_c is Dictionary):
			commitments.erase(key)
			removed += 1
			continue
		var entry: Dictionary = (raw_c as Dictionary).duplicate(true)
		for slot: String in COMMITMENT_SLOTS:
			if not entry.has(slot):
				continue
			var slot_data: Variant = entry[slot]
			if not (slot_data is Dictionary) or int((slot_data as Dictionary).get("expires_round", -1)) < current_round:
				entry.erase(slot)
				removed += 1
		if entry.is_empty():
			commitments.erase(key)
		else:
			commitments[key] = entry
	return removed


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


## 2026-12-31 反抖动：记录一个最近落点（存于 units[unit_id].recent_cells，随快照/存档/悔棋走）。
## 条目格式 [x, y, round]；同格去重并刷新回合；只保留最新 limit 个。非法入参显式报错不写状态。
func append_recent_cell(unit_id: int, cell: Vector2i, round_number: int, limit: int = 4) -> bool:
	if unit_id < 0 or cell.x < 0 or cell.y < 0 or round_number < 0 or limit <= 0:
		push_error("AiTacticalState.append_recent_cell: 非法参数 unit=%d cell=%s round=%d limit=%d" % [unit_id, str(cell), round_number, limit])
		return false
	var mem: Dictionary = unit_memory_of(unit_id)
	var raw: Variant = mem.get("recent_cells", [])
	if not (raw is Array):
		push_error("AiTacticalState.append_recent_cell: recent_cells 不是数组（unit=%d）" % unit_id)
		return false
	var list: Array = []
	for entry: Variant in (raw as Array):
		var parsed: Array = _parse_recent_entry(entry)
		if parsed.is_empty():
			continue
		if int(parsed[0]) == cell.x and int(parsed[1]) == cell.y:
			continue
		list.append(parsed)
	list.append([cell.x, cell.y, round_number])
	while list.size() > limit:
		list.pop_front()
	mem["recent_cells"] = list
	set_unit_memory(unit_id, mem)
	return true


## 读取窗口内的最近落点（去重，返回非当前格也包含）；无记忆返回空数组。
func recent_cells_of(unit_id: int, current_round: int, window_rounds: int = 3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mem: Dictionary = unit_memory_of(unit_id)
	var raw: Variant = mem.get("recent_cells", [])
	if not (raw is Array):
		return out
	var min_round: int = maxi(0, current_round - maxi(0, window_rounds))
	for entry: Variant in (raw as Array):
		var parsed: Array = _parse_recent_entry(entry)
		if parsed.is_empty():
			continue
		if int(parsed[2]) < min_round:
			continue
		var cell: Vector2i = Vector2i(int(parsed[0]), int(parsed[1]))
		if not out.has(cell):
			out.append(cell)
	return out


func _parse_recent_entry(raw: Variant) -> Array:
	if not (raw is Array):
		return []
	var arr: Array = raw as Array
	if arr.size() < 2 or arr.size() > 3:
		return []
	if not _is_int_like(arr[0]) or not _is_int_like(arr[1]):
		return []
	var x: int = int(arr[0])
	var y: int = int(arr[1])
	var r: int = int(arr[2]) if arr.size() == 3 and _is_int_like(arr[2]) else 0
	if x < 0 or y < 0 or r < 0:
		return []
	return [x, y, r]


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
	var commit_keys: Array = commitments.keys()
	for key: Variant in commit_keys:
		if not valid.has(int(key)):
			commitments.erase(key)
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
		"commitments": _sorted_int_key_dict(commitments),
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
	# P2.3：commitments 为可选新增字段；旧快照/读档缺该键 = 空承诺（向后兼容）
	var raw_commit: Variant = data.get("commitments", {})
	if not (raw_commit is Dictionary):
		push_error("AiTacticalState.load_from_dict: commitments 必须是对象")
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
	var new_commit: Dictionary = {}
	for key: Variant in (raw_commit as Dictionary).keys():
		var commit_key: int = _parse_int_key(key)
		if commit_key < 0:
			push_error("AiTacticalState.load_from_dict: commitments 含非法 unit_id 键：%s" % str(key))
			return false
		var norm_c: Variant = _normalize_commitment((raw_commit as Dictionary)[key], "commitments[%d]" % commit_key)
		if norm_c == null:
			return false
		if not (norm_c as Dictionary).is_empty():
			new_commit[commit_key] = norm_c
	# 校验通过后才提交，失败时保持原状态不变
	schema_version = SCHEMA_VERSION
	round = int(data["round"])
	squads = new_squads
	units = new_units
	tactical_provenance = new_prov
	commitments = new_commit
	return true


static func _normalize_commitment(raw: Variant, label: String) -> Variant:
	if not (raw is Dictionary):
		push_error("AiTacticalState: %s 必须是对象" % label)
		return null
	var data: Dictionary = raw as Dictionary
	var out: Dictionary = {}
	for key: Variant in data.keys():
		var slot: String = str(key)
		if not COMMITMENT_SLOTS.has(slot):
			push_error("AiTacticalState: %s 含未知承诺槽 %s" % [label, slot])
			return null
		var value: Variant = data[key]
		if not (value is Dictionary):
			push_error("AiTacticalState: %s.%s 必须是对象" % [label, slot])
			return null
		if (value as Dictionary).is_empty():
			continue
		var normalized_slot: Variant = null
		if slot == "target":
			normalized_slot = _normalize_target_commitment(value as Dictionary, label + ".target")
		elif slot == "position":
			normalized_slot = _normalize_position_commitment(value as Dictionary, label + ".position")
		else:
			normalized_slot = _normalize_plan_commitment(value as Dictionary, label + ".plan")
		if normalized_slot == null:
			return null
		out[slot] = normalized_slot
	return out


static func _cell_pair(value: Variant, label: String) -> Variant:
	if value is Vector2i:
		return [((value as Vector2i).x), ((value as Vector2i).y)]
	if value is Array and (value as Array).size() == 2 and _is_int_like((value as Array)[0]) and _is_int_like((value as Array)[1]):
		return [int((value as Array)[0]), int((value as Array)[1])]
	push_error("AiTacticalState: %s 必须是 [x,y] 整数组或 Vector2i" % label)
	return null


static func _commit_int(d: Dictionary, key: String, label: String) -> Variant:
	if not d.has(key) or not _is_int_like(d[key]):
		push_error("AiTacticalState: %s.%s 必须是整数" % [label, key])
		return null
	return int(d[key])


static func _commit_float(d: Dictionary, key: String, label: String) -> Variant:
	if not d.has(key) or not Schema.is_number(d[key]):
		push_error("AiTacticalState: %s.%s 必须是有限数值" % [label, key])
		return null
	return float(d[key])


static func _check_keys(d: Dictionary, allowed: Array[String], label: String) -> bool:
	for key: Variant in d.keys():
		if not allowed.has(str(key)):
			push_error("AiTacticalState: %s 含未知字段 %s" % [label, str(key)])
			return false
	return true


static func _normalize_target_commitment(d: Dictionary, label: String) -> Variant:
	if not _check_keys(d, ["target_id", "score", "round", "expires_round"], label):
		return null
	var tid: Variant = _commit_int(d, "target_id", label)
	var score: Variant = _commit_float(d, "score", label)
	var rnd: Variant = _commit_int(d, "round", label)
	var exp: Variant = _commit_int(d, "expires_round", label)
	if tid == null or score == null or rnd == null or exp == null:
		return null
	if int(tid) < 0 or int(rnd) < 0 or int(exp) < 0:
		push_error("AiTacticalState: %s 的 target_id/round/expires_round 不能为负" % label)
		return null
	return {"target_id": int(tid), "score": float(score), "round": int(rnd), "expires_round": int(exp)}


static func _normalize_position_commitment(d: Dictionary, label: String) -> Variant:
	if not _check_keys(d, ["cell", "score", "round", "expires_round"], label):
		return null
	var cell_v: Variant = _cell_pair(d.get("cell", null), label + ".cell")
	var score: Variant = _commit_float(d, "score", label)
	var rnd: Variant = _commit_int(d, "round", label)
	var exp: Variant = _commit_int(d, "expires_round", label)
	if cell_v == null or score == null or rnd == null or exp == null:
		return null
	if int((cell_v as Array)[0]) < 0 or int((cell_v as Array)[1]) < 0 or int(rnd) < 0 or int(exp) < 0:
		push_error("AiTacticalState: %s 的 cell/round/expires_round 非法" % label)
		return null
	return {"cell": [int((cell_v as Array)[0]), int((cell_v as Array)[1])], "score": float(score), "round": int(rnd), "expires_round": int(exp)}


static func _normalize_plan_commitment(d: Dictionary, label: String) -> Variant:
	var allowed: Array[String] = ["kind", "provider", "target_unit_id", "dest_cell", "skill_id", "skill_target_ids", "direction", "score", "round", "expires_round"]
	if not _check_keys(d, allowed, label):
		return null
	var kind_v: Variant = _commit_int(d, "kind", label)
	var target_v: Variant = _commit_int(d, "target_unit_id", label)
	var score_v: Variant = _commit_float(d, "score", label)
	var rnd_v: Variant = _commit_int(d, "round", label)
	var exp_v: Variant = _commit_int(d, "expires_round", label)
	var dest_v: Variant = _cell_pair(d.get("dest_cell", null), label + ".dest_cell")
	var dir_v: Variant = _cell_pair(d.get("direction", null), label + ".direction")
	if kind_v == null or target_v == null or score_v == null or rnd_v == null or exp_v == null or dest_v == null or dir_v == null:
		return null
	if not d.has("provider") or not (d["provider"] is String):
		push_error("AiTacticalState: %s.provider 必须是字符串" % label)
		return null
	if not d.has("skill_id") or not (d["skill_id"] is String or d["skill_id"] is StringName):
		push_error("AiTacticalState: %s.skill_id 必须是字符串" % label)
		return null
	var raw_ids: Variant = d.get("skill_target_ids", null)
	if not (raw_ids is Array):
		push_error("AiTacticalState: %s.skill_target_ids 必须是数组" % label)
		return null
	var ids: Array = []
	for raw: Variant in (raw_ids as Array):
		if not _is_int_like(raw):
			push_error("AiTacticalState: %s.skill_target_ids 只能包含整数" % label)
			return null
		ids.append(int(raw))
	return {
		"kind": int(kind_v),
		"provider": str(d["provider"]),
		"target_unit_id": int(target_v),
		"dest_cell": [int((dest_v as Array)[0]), int((dest_v as Array)[1])],
		"skill_id": str(d["skill_id"]),
		"skill_target_ids": ids,
		"direction": [int((dir_v as Array)[0]), int((dir_v as Array)[1])],
		"score": float(score_v),
		"round": int(rnd_v),
		"expires_round": int(exp_v),
	}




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
