class_name AiDecisionLog
extends RefCounted
## P4.1：AI 决策环形缓冲（诊断日志；所有者 = BattleScenario.ai_decision_log；唯一写入入口 = AiDriver）。
## 固定上限、seq 单调递增、深拷贝、确定性序列化；不依赖 ui；不进入快照/悔棋/存档。

const DEFAULT_CAPACITY: int = 64
const MIN_CAPACITY: int = 1
const MAX_CAPACITY: int = 512
const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")

var _capacity: int = DEFAULT_CAPACITY
var _entries: Array = []
var _next_seq: int = 1


func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	_capacity = _normalize_capacity(p_capacity)
	_entries = []
	_next_seq = 1


static func _normalize_capacity(value: int) -> int:
	if value < MIN_CAPACITY:
		push_warning("AiDecisionLog: capacity=%d 非法，回落默认 %d" % [value, DEFAULT_CAPACITY])
		return DEFAULT_CAPACITY
	if value > MAX_CAPACITY:
		push_warning("AiDecisionLog: capacity=%d 超上限，回落默认 %d" % [value, DEFAULT_CAPACITY])
		return DEFAULT_CAPACITY
	return value


func capacity() -> int:
	return _capacity


func size() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


func clear() -> void:
	_entries.clear()
	_next_seq = 1


func next_seq() -> int:
	return _next_seq


func record(entry: Dictionary) -> Dictionary:
	if entry.is_empty():
		push_error("AiDecisionLog.record: 条目为空，拒绝写入")
		return {}
	var round_v: Variant = entry.get("round", null)
	var unit_v: Variant = entry.get("unit_id", null)
	if not _is_num(round_v) or not _is_num(unit_v) or int(round_v) < 0 or int(unit_v) < 0:
		push_error("AiDecisionLog.record: round/unit_id 非法，拒绝写入")
		return {}
	var action_v: Variant = entry.get("action", null)
	if not (action_v is String) or (action_v as String).is_empty():
		push_error("AiDecisionLog.record: action 缺失或为空，拒绝写入")
		return {}
	var dest_raw: Variant = entry.get("dest_cell", Vector2i(-1, -1))
	var dest: Vector2i = Vector2i(-1, -1)
	if dest_raw is Vector2i:
		dest = dest_raw as Vector2i
	elif dest_raw is Array and (dest_raw as Array).size() == 2 and _is_num((dest_raw as Array)[0]) and _is_num((dest_raw as Array)[1]):
		dest = Vector2i(int((dest_raw as Array)[0]), int((dest_raw as Array)[1]))
	else:
		push_error("AiDecisionLog.record: dest_cell 非法，拒绝写入")
		return {}
	var score_v: Variant = entry.get("score", 0.0)
	if not _is_num(score_v):
		push_error("AiDecisionLog.record: score 非法，拒绝写入")
		return {}
	var items_raw: Variant = entry.get("score_items", [])
	if not (items_raw is Array):
		push_error("AiDecisionLog.record: score_items 必须是数组，拒绝写入")
		return {}
	var commit_raw: Variant = entry.get("commitment_kept", {})
	if not (commit_raw is Dictionary):
		push_error("AiDecisionLog.record: commitment_kept 必须是对象，拒绝写入")
		return {}
	var clean_items: Array = []
	for raw_item: Variant in (items_raw as Array):
		if not (raw_item is Dictionary):
			push_error("AiDecisionLog.record: score_items 含非对象条目，拒绝写入")
			return {}
		clean_items.append((raw_item as Dictionary).duplicate(true))
	var commit: Dictionary = {
		"target": bool((commit_raw as Dictionary).get("target", false)),
		"position": bool((commit_raw as Dictionary).get("position", false)),
		"plan": bool((commit_raw as Dictionary).get("plan", false)),
	}
	# 2026-12-31 全屏 AI 日志：新增可选只读字段（旧写入方缺省 = 空；旧格式兼容）
	var actor_cell: Vector2i = _parse_cell(entry.get("actor_cell", Vector2i(-1, -1)))
	var path_cells: Array = []
	var raw_path: Variant = entry.get("path", [])
	if raw_path is Array:
		for raw_cell: Variant in (raw_path as Array):
			var c: Vector2i = _parse_cell(raw_cell)
			if c.x >= 0 and c.y >= 0:
				path_cells.append(c)
	var candidates: Array = []
	var raw_candidates: Variant = entry.get("candidates", [])
	if not (raw_candidates is Array):
		push_error("AiDecisionLog.record: candidates 必须是数组，拒绝写入")
		return {}
	for raw_cand: Variant in (raw_candidates as Array):
		if raw_cand is Dictionary:
			candidates.append((raw_cand as Dictionary).duplicate(true))
	var skill_label_text: String = str(entry.get("skill_label", "")) if entry.get("skill_label", null) != null else ""
	var planned_v: Variant = entry.get("planned", false)
	var submitted_v: Variant = entry.get("submitted", false)
	if typeof(planned_v) != TYPE_BOOL or typeof(submitted_v) != TYPE_BOOL:
		push_error("AiDecisionLog.record: planned/submitted 必须是布尔，拒绝写入")
		return {}
	var stored: Dictionary = {
		"seq": 0,
		"round": int(round_v),
		"unit_id": int(unit_v),
		"role_id": str(entry.get("role_id", "")),
		"directive_id": str(entry.get("directive_id", "")),
		"action": str(action_v),
		"reason_code": str(entry.get("reason_code", "")),
		"reason": str(entry.get("reason", "")),
		"target_unit_id": int(entry.get("target_unit_id", -1)),
		"dest_cell": dest,
		"skill_id": str(entry.get("skill_id", "")),
		"score": float(score_v),
		"score_items": clean_items,
		"commitment_kept": commit,
		"planned": bool(planned_v),
		"submitted": bool(submitted_v),
		"actor_cell": actor_cell,
		"path": path_cells,
		"candidates": candidates,
		"skill_label": skill_label_text,
		"label": "",
	}
	stored["seq"] = _next_seq
	_next_seq += 1
	var label_v: Variant = entry.get("label", "")
	if label_v is String and not (label_v as String).is_empty():
		stored["label"] = str(label_v)
	else:
		stored["label"] = Explainer.console_line(stored)
	_entries.append(stored)
	while _entries.size() > _capacity:
		_entries.pop_front()
	return stored.duplicate(true)


func append_decision(decision: AiDecision, round_number: int, actor_id: int, submitted: bool,
		actor_cell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if decision == null:
		push_error("AiDecisionLog.append_decision: decision 为空，拒绝写入")
		return {}
	var items: Array = decision.score_breakdown.duplicate(true)
	if items.is_empty():
		items = Explainer.score_items(decision, 6)
	var entry: Dictionary = {
		"round": maxi(0, round_number),
		"unit_id": maxi(0, actor_id),
		"role_id": decision.role_id,
		"directive_id": decision.directive_id,
		"action": AiDecision.kind_name(decision.kind),
		"reason_code": decision.reason_code,
		"reason": decision.reason,
		"target_unit_id": decision.target_unit_id,
		"dest_cell": decision.dest_cell,
		"skill_id": String(decision.skill_id),
		"score": decision.score,
		"score_items": items,
		"commitment_kept": decision.commitment_kept.duplicate(true),
		"planned": not decision.planned_action.is_empty(),
		"submitted": submitted,
		"actor_cell": actor_cell,
		"path": decision.path.duplicate(),
		"candidates": decision.explain_candidates.duplicate(true),
		"skill_label": decision.skill_label,
	}
	return record(entry)


func entries() -> Array:
	var out: Array = []
	for raw: Variant in _entries:
		out.append((raw as Dictionary).duplicate(true))
	return out


func latest() -> Dictionary:
	if _entries.is_empty():
		return {}
	return (_entries[_entries.size() - 1] as Dictionary).duplicate(true)


func find_by_unit(unit_id: int) -> Array:
	return _filter("unit_id", unit_id)


func find_by_round(round_number: int) -> Array:
	return _filter("round", round_number)


func _filter(key: String, value: int) -> Array:
	var out: Array = []
	for raw: Variant in _entries:
		var item: Dictionary = raw as Dictionary
		if int(item.get(key, -1)) == value:
			out.append(item.duplicate(true))
	return out


func _parse_cell(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw as Vector2i
	if raw is Array and (raw as Array).size() == 2 and _is_num((raw as Array)[0]) and _is_num((raw as Array)[1]):
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


func to_dict() -> Dictionary:
	return {
		"schema_version": 1,
		"capacity": _capacity,
		"next_seq": _next_seq,
		"entries": entries(),
	}


static func _is_num(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = float(value)
		return not is_nan(f) and not is_inf(f)
	return false
