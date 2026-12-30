class_name AiActionCandidate
extends RefCounted
## P2.2：统一动作候选（纯值对象，不写任何状态）。
## AiActionPlanner 产出、排序并择优；AiDriver 只消费最终的 AiDecision。

var provider: String = ""
var kind: int = AiDecision.Kind.END_TURN
var target_unit_id: int = -1
var dest_cell: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
var skill_id: StringName = &""
var skill_label: String = ""
var skill_target_ids: Array[int] = []
var direction: Vector2i = Vector2i.ZERO
var score: float = 0.0
var cost_ap: int = 0
var ends_turn: bool = false
var reason: String = ""
var breakdown: Dictionary = {}
var decision: AiDecision = null
## 需要跨 AP 保持的后续计划（移动 + 下一手攻击）：空字典 = 无计划。
var planned_action: Dictionary = {}


static func from_decision(p_provider: String, p_decision: AiDecision, p_score: float,
		p_reason: String = "") -> AiActionCandidate:
	var c: AiActionCandidate = AiActionCandidate.new()
	c.provider = p_provider
	c.decision = p_decision
	c.score = p_score
	if p_decision != null:
		c.kind = p_decision.kind
		c.target_unit_id = p_decision.target_unit_id
		c.dest_cell = p_decision.dest_cell
		c.path = p_decision.path.duplicate()
		c.skill_id = p_decision.skill_id
		c.skill_label = p_decision.skill_label
		c.skill_target_ids = p_decision.skill_target_ids.duplicate()
		c.direction = p_decision.direction
		c.breakdown = p_decision.breakdown.duplicate(true)
		c.reason = p_reason if not p_reason.is_empty() else p_decision.reason
	return c


func to_decision() -> AiDecision:
	if decision == null:
		var d: AiDecision = AiDecision.make(kind, reason if not reason.is_empty() else provider)
		d.target_unit_id = target_unit_id
		d.dest_cell = dest_cell
		d.path = path.duplicate()
		d.skill_id = skill_id
		d.skill_label = skill_label
		d.skill_target_ids = skill_target_ids.duplicate()
		d.direction = direction
		d.score = score
		d.breakdown = breakdown.duplicate(true)
		return d
	decision.score = score
	var merged: Dictionary = decision.breakdown.duplicate(true)
	for key: Variant in breakdown.keys():
		if not merged.has(key):
			merged[key] = breakdown[key]
	# 保留候选自身的 key（candidate_provider/candidate_score），其余 provider 细节不覆盖已有 breakdown
	merged["candidate_provider"] = provider
	merged["candidate_score"] = score
	decision.breakdown = merged
	return decision


func summary() -> Dictionary:
	return {
		"provider": provider,
		"kind": kind,
		"target_unit_id": target_unit_id,
		"dest_cell": dest_cell,
		"skill_id": String(skill_id),
		"score": score,
		"reason": reason,
		"breakdown": breakdown,
	}
