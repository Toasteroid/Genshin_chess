class_name AiCommitmentTracker
extends RefCounted
## P2.3：目标 / 站位 / 计划承诺与滞后（纯逻辑；状态唯一存放在 AiTacticalState.commitments）。
##
## 不变量：
##   · bonus 查询只读，不修改任何状态；
##   · 写入口只有 record_target / record_position / set_plan / clear_* / prune，
##     全部经由 AiTacticalState 的 set_commitment / prune_commitments 写入；
##   · 所有承诺带 round 与 expires_round（TTL 内有效：current_round <= expires_round）；
##   · 同一输入确定性；不依赖单位 id/关卡字面量、不引用 ui。
## 权重键（缺省时用内置默认值；主代理会把它们写入 AiWeights/weights.json）：
##   target_commit_bonus 6.0 / target_switch_threshold 4.0 /
##   position_commit_bonus 3.0 / position_switch_threshold 2.0 /
##   plan_commit_bonus 3.0 / commitment_ttl_rounds 3

const DEFAULT_PARAMS: Dictionary = {
	"target_commit_bonus": 6.0,
	"target_switch_threshold": 4.0,
	"position_commit_bonus": 3.0,
	"position_switch_threshold": 2.0,
	"plan_commit_bonus": 3.0,
	"commitment_ttl_rounds": 3,
}


static func params_from_weights(weights: AiWeights) -> Dictionary:
	var out: Dictionary = DEFAULT_PARAMS.duplicate(true)
	if weights == null:
		return out
	for key: String in DEFAULT_PARAMS.keys():
		var raw: Variant = weights.get(key)
		if raw == null:
			continue
		if key == "commitment_ttl_rounds":
			if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
				out[key] = maxi(0, int(raw))
		elif typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			out[key] = float(raw)
	return out


static func _param(params: Dictionary, key: String) -> float:
	if params != null and params.has(key):
		var raw: Variant = params[key]
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			return float(raw)
	return float(DEFAULT_PARAMS[key])


static func _ttl(params: Dictionary) -> int:
	if params != null and params.has("commitment_ttl_rounds"):
		var raw: Variant = params["commitment_ttl_rounds"]
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			return maxi(0, int(raw))
	return int(DEFAULT_PARAMS["commitment_ttl_rounds"])


static func _valid_set(valid_ids: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw: Variant in valid_ids:
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			out[int(raw)] = true
	return out


static func _slot_valid(slot: Dictionary, current_round: int) -> bool:
	if slot.is_empty():
		return false
	return int(slot.get("expires_round", -1)) >= current_round


static func _cell_of(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw as Vector2i
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- 目标承诺


## 候选目标仍匹配已承诺目标且未过期/有效时返回 target_commit_bonus，否则 0。
static func target_bonus(state: AiTacticalState, actor_id: int, target_id: int, current_round: int,
		valid_target_ids: Array, params: Dictionary = {}) -> float:
	if state == null or actor_id < 0 or target_id < 0:
		return 0.0
	var entry: Dictionary = state.commitment_of(actor_id)
	var slot: Variant = entry.get("target", null)
	if not (slot is Dictionary) or not _slot_valid(slot as Dictionary, current_round):
		return 0.0
	var committed: Dictionary = slot as Dictionary
	if int(committed.get("target_id", -1)) != target_id:
		return 0.0
	if not _valid_set(valid_target_ids).has(target_id):
		return 0.0
	return maxf(0.0, _param(params, "target_commit_bonus"))


## 新选项相对当前承诺目标的原始分差是否已越过切换阈值（明显更好才切换）。
static func should_switch_target(committed_score: float, candidate_score: float, params: Dictionary = {}) -> bool:
	return candidate_score > committed_score + _param(params, "target_switch_threshold")


## 记录本回合选定目标（同目标刷新 TTL/分数；目标无效则不写入并释放旧承诺）。
static func record_target(state: AiTacticalState, actor_id: int, target_id: int, raw_score: float,
		current_round: int, valid_target_ids: Array, params: Dictionary = {}) -> bool:
	if state == null or actor_id < 0:
		push_error("AiCommitmentTracker.record_target: 非法 state/actor")
		return false
	if target_id < 0 or not _valid_set(valid_target_ids).has(target_id):
		clear_target(state, actor_id)
		return false
	var entry: Dictionary = state.commitment_of(actor_id)
	entry["target"] = {
		"target_id": target_id,
		"score": raw_score,
		"round": current_round,
		"expires_round": current_round + _ttl(params),
	}
	return state.set_commitment(actor_id, entry)


static func clear_target(state: AiTacticalState, actor_id: int) -> void:
	if state == null or actor_id < 0:
		return
	var entry: Dictionary = state.commitment_of(actor_id)
	if not entry.has("target"):
		return
	entry.erase("target")
	state.set_commitment(actor_id, entry)


# ---------------------------------------------------------------- 站位 / 锚点承诺


static func position_bonus(state: AiTacticalState, actor_id: int, cell: Vector2i, current_round: int,
		params: Dictionary = {}) -> float:
	if state == null or actor_id < 0 or cell.x < 0:
		return 0.0
	var entry: Dictionary = state.commitment_of(actor_id)
	var slot: Variant = entry.get("position", null)
	if not (slot is Dictionary) or not _slot_valid(slot as Dictionary, current_round):
		return 0.0
	if _cell_of((slot as Dictionary).get("cell", null)) != cell:
		return 0.0
	return maxf(0.0, _param(params, "position_commit_bonus"))


static func should_switch_position(committed_score: float, candidate_score: float, params: Dictionary = {}) -> bool:
	return candidate_score > committed_score + _param(params, "position_switch_threshold")


static func record_position(state: AiTacticalState, actor_id: int, cell: Vector2i, raw_score: float,
		current_round: int, params: Dictionary = {}) -> bool:
	if state == null or actor_id < 0:
		push_error("AiCommitmentTracker.record_position: 非法 state/actor")
		return false
	if cell.x < 0 or cell.y < 0:
		clear_position(state, actor_id)
		return false
	var entry: Dictionary = state.commitment_of(actor_id)
	entry["position"] = {
		"cell": [cell.x, cell.y],
		"score": raw_score,
		"round": current_round,
		"expires_round": current_round + _ttl(params),
	}
	return state.set_commitment(actor_id, entry)


static func clear_position(state: AiTacticalState, actor_id: int) -> void:
	if state == null or actor_id < 0:
		return
	var entry: Dictionary = state.commitment_of(actor_id)
	if not entry.has("position"):
		return
	entry.erase("position")
	state.set_commitment(actor_id, entry)


# ---------------------------------------------------------------- 跨 AP 计划承诺


## 返回未过期的计划槽（深拷贝）；没有/已过期返回 {}。
static func get_plan(state: AiTacticalState, actor_id: int, current_round: int) -> Dictionary:
	if state == null or actor_id < 0:
		return {}
	var entry: Dictionary = state.commitment_of(actor_id)
	var slot: Variant = entry.get("plan", null)
	if not (slot is Dictionary) or not _slot_valid(slot as Dictionary, current_round):
		return {}
	return (slot as Dictionary).duplicate(true)


## 写入下一 AP / 后续回合保持的计划；缺省字段补默认值；TTL 从 current_round 起算。
static func set_plan(state: AiTacticalState, actor_id: int, plan: Dictionary, current_round: int,
		params: Dictionary = {}) -> bool:
	if state == null or actor_id < 0:
		push_error("AiCommitmentTracker.set_plan: 非法 state/actor")
		return false
	var entry: Dictionary = state.commitment_of(actor_id)
	var dest: Vector2i = _cell_of(plan.get("dest_cell", Vector2i(-1, -1)))
	var direction: Vector2i = _cell_of(plan.get("direction", Vector2i.ZERO))
	var target_ids_in: Variant = plan.get("skill_target_ids", [])
	var target_ids: Array = []
	if target_ids_in is Array:
		for raw: Variant in (target_ids_in as Array):
			target_ids.append(int(raw))
	var raw_kind: Variant = plan.get("kind", AiDecision.Kind.END_TURN)
	var raw_score: Variant = plan.get("score", 0.0)
	entry["plan"] = {
		"kind": int(raw_kind),
		"provider": str(plan.get("provider", "")),
		"target_unit_id": int(plan.get("target_unit_id", -1)),
		"dest_cell": [dest.x, dest.y],
		"skill_id": str(plan.get("skill_id", "")),
		"skill_target_ids": target_ids,
		"direction": [direction.x, direction.y],
		"score": float(raw_score),
		"round": current_round,
		"expires_round": current_round + _ttl(params),
	}
	return state.set_commitment(actor_id, entry)


static func clear_plan(state: AiTacticalState, actor_id: int) -> void:
	if state == null or actor_id < 0:
		return
	var entry: Dictionary = state.commitment_of(actor_id)
	if not entry.has("plan"):
		return
	entry.erase("plan")
	state.set_commitment(actor_id, entry)


# ---------------------------------------------------------------- 清理 / 剪枝


static func prune(state: AiTacticalState, valid_unit_ids: Array, current_round: int) -> int:
	if state == null:
		return 0
	return state.prune_commitments(valid_unit_ids, current_round)


## 释放目标的无效承诺（目标死亡/不可选中/离场等）；返回是否清除了旧承诺。
static func release_invalid_target(state: AiTacticalState, actor_id: int, current_round: int,
		valid_target_ids: Array) -> bool:
	if state == null or actor_id < 0:
		return false
	var entry: Dictionary = state.commitment_of(actor_id)
	var slot: Variant = entry.get("target", null)
	if not (slot is Dictionary) or (slot as Dictionary).is_empty():
		return false
	var committed: Dictionary = slot as Dictionary
	var valid: bool = _slot_valid(committed, current_round) and _valid_set(valid_target_ids).has(int(committed.get("target_id", -1)))
	if valid:
		return false
	entry.erase("target")
	state.set_commitment(actor_id, entry)
	return true
