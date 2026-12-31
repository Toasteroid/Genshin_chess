class_name AiDecision
extends RefCounted
## 逻辑层：AI 的一次「决定」——纯值对象，不含任何行为。
##
## 为什么要单独一个类：
##   决策与执行分开，测试可以直接断言「AI 想干什么」，不必真的把行动压进战堆。
##   AiDriver 只负责把本对象翻译成 BattleAction。

## OPEN_DOOR（v2 新增，追加在末尾以免打乱既有取值）：
##   路径上的闭合门必须先单独开（0 AP、不结束回合），再继续走 —— 门是通道不是障碍。
enum Kind { END_TURN, ATTACK, COMBO, MOVE, OVERWATCH, RELOAD, HEAL, SKILL_AIM, SKILL_DEFENSE, SKILL_BURN, OPEN_DOOR, SKILL_AREA, SKILL_BASH, SKILL_ROCKET, SKILL_SHIELD, SKILL_CONTROL, SKILL_STORM, SKILL_MELEE_BURST, SKILL_ALLY_BUFF, SKILL_SUMMON, CROUCH }

var kind: int = Kind.END_TURN
## ATTACK 时的目标
var target_unit_id: int = -1
## MOVE 时的落点与路径（路径不含起点）
var dest_cell: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
## 决策依据的分数（便于战报与调参）
var score: float = 0.0
## 人类可读的原因，进战报用
var reason: String = ""
## 敌方技能决策：技能 id、目标单位、正面方向（纵火狂用）
var skill_id: StringName = &""
## 技能的中文名（意图公示用；空则公示层退回「技能」两字，不显示内部 id）
var skill_label: String = ""
var skill_target_ids: Array[int] = []
var direction: Vector2i = Vector2i.ZERO
## P3：评分项分解（角色/指令/原语/协同；用于解释与测试）
var breakdown: Dictionary = {}
## P2.2/P2.3：本次决策需要跨 AP 保持的后续计划（移动→下一手攻击等）；空字典=无
var planned_action: Dictionary = {}
## P4.1：可读解释字段（不破坏既有 kind/reason/breakdown/planned_action）
var role_id: String = ""
var directive_id: String = ""
var reason_code: String = ""
## 主要得分项：[{key,label,value,value_text}]
var score_breakdown: Array[Dictionary] = []
## 承诺保持：{target,position,plan}
var commitment_kept: Dictionary = {"target": false, "position": false, "plan": false}

## P5+ 看板遥测：只读决策诊断（不参与评分/执行/存档/快照；默认空）。
var explain_weights: Dictionary = {}
var explain_directive_mul: Dictionary = {}
var explain_plan: Dictionary = {}
var explain_tactical: Dictionary = {}
var explain_candidates: Array[Dictionary] = []
var explain_source: String = ""
var explain_gap: float = 0.0


static func make(p_kind: int, p_reason: String = "") -> AiDecision:
	var decision: AiDecision = AiDecision.new()
	decision.kind = p_kind
	decision.reason = p_reason
	return decision


static func kind_name(p_kind: int) -> String:
	match p_kind:
		Kind.END_TURN: return "END_TURN"
		Kind.ATTACK: return "ATTACK"
		Kind.COMBO: return "COMBO"
		Kind.HEAL: return "HEAL"
		Kind.MOVE: return "MOVE"
		Kind.OVERWATCH: return "OVERWATCH"
		Kind.RELOAD: return "RELOAD"
		Kind.SKILL_AIM: return "SKILL_AIM"
		Kind.SKILL_DEFENSE: return "SKILL_DEFENSE"
		Kind.SKILL_BURN: return "SKILL_BURN"
		Kind.OPEN_DOOR: return "OPEN_DOOR"
		Kind.SKILL_AREA: return "SKILL_AREA"
		Kind.SKILL_BASH: return "SKILL_BASH"
		Kind.SKILL_ROCKET: return "SKILL_ROCKET"
		Kind.SKILL_SHIELD: return "SKILL_SHIELD"
		Kind.SKILL_CONTROL: return "SKILL_CONTROL"
		Kind.SKILL_STORM: return "SKILL_STORM"
		Kind.SKILL_MELEE_BURST: return "SKILL_MELEE_BURST"
		Kind.SKILL_SUMMON: return "SKILL_SUMMON"
		Kind.SKILL_ALLY_BUFF: return "SKILL_ALLY_BUFF"
		Kind.CROUCH: return "CROUCH"
	return "UNKNOWN"


func label() -> String:
	var text: String = kind_name(kind)
	if target_unit_id >= 0:
		text += "(->u%d, score=%.1f)" % [target_unit_id, score]
	elif dest_cell.x >= 0:
		text += "(to=%s, %d 步, score=%.1f)" % [str(dest_cell), path.size(), score]
	elif not reason.is_empty():
		text += "(%s)" % reason
	return text
