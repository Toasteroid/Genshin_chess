class_name AiDecisionExplainer
extends RefCounted
## P4.1：把 AiDecision 的内部数据翻译成玩家/日志可读的中文解释（纯静态、只读、不引用 ui）。
## 所有面向玩家的文本不使用点号与竖线；角色/指令中文名来自 data/ai 的 display_name。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const ROLES_PATH: String = "res://data/ai/roles.json"
const DIRECTIVES_PATH: String = "res://data/ai/directives.json"

## raw breakdown key -> 中文标签；顺序即同绝对值时的固定排序。
const SCORE_LABELS: Array[String] = [
	"伤害期望", "站位", "掩体与安全", "射程威胁", "开火奖励", "监视覆盖", "接敌",
	"队形间距", "掩护队友", "掩体共享", "交叉火力", "移动成本",
	"集火目标", "保护目标", "侧翼目标", "威胁目标", "目标承诺",
	"站位承诺", "计划承诺", "技能基础收益", "技能候选加分", "技能类型加分",
	"监视候选加分", "监视覆盖加分", "换弹保障", "接敌候选加分", "开门衔接", "撤离保障", "防守保障",
]
const SCORE_KEY_TO_LABEL: Dictionary = {
	"dpr": "伤害期望", "band": "站位", "guard": "掩体与安全", "approach": "接敌",
	"fire": "开火奖励", "overwatch": "监视覆盖", "spacing": "队形间距",
	"screen": "掩护队友", "cover_share": "掩体共享", "crossfire": "交叉火力",
	"travel": "移动成本", "target_focus": "集火目标", "target_protect": "保护目标",
	"target_flank": "侧翼目标", "target_threat": "威胁目标", "target_commit": "目标承诺",
	"commitment_position_bonus": "站位承诺", "commitment_plan_bonus": "计划承诺",
	"skill_base": "技能基础收益", "skill_candidate_bonus": "技能候选加分",
	"skill_kind_bonus": "技能类型加分", "overwatch_candidate_bonus": "监视候选加分",
	"overwatch_covered": "监视覆盖加分", "reload_candidate_bonus": "换弹保障",
	"approach_candidate_bonus": "接敌候选加分", "open_door_candidate_bonus": "开门衔接",
	"flee_candidate_bonus": "撤离保障", "crouch_candidate_bonus": "防守保障",
	"threat": "射程威胁",
}
const META_KEYS: Array[String] = ["role", "directive", "candidate_provider", "candidate_score", "hediff_id", "target_id", "provider", "covered"]
const REASON_TEXT: Dictionary = {
	"tactical_fire": "当前站位可以开火且综合收益最高",
	"tactical_move": "移动到评分更高的站位",
	"door_route": "沿可穿越门的最短路线接近目标",
	"door_in_the_way": "路径上的门挡路，先开门",
	"door_at_doorstep": "已到门前，先开门",
	"ghost_flee": "显形后向远离敌人的位置撤离",
	"hold_position": "没有更高价值的行动，原地监视",
	"empty_magazine": "弹匣已空，先换弹",
	"defensive_crouch": "没有更高价值的行动，蹲伏防守",
	"authority_era_cover": "权威时代额外回合，移动到有掩体的位置",
	"authority_era_no_slots": "权威时代额外回合，没有可移动的位置",
	"authority_era_no_cover": "权威时代额外回合，没有可用的掩体后阵位",
	"authority_era_blocked": "权威时代额外回合，路径被阻断",
	"no_ap": "行动点不足，结束回合",
	"no_candidates": "所有候选都不可行，结束回合",
	"invalid_context": "决策输入不合法，结束回合",
	"planner_error": "规划器异常，结束回合",
	"no_session": "缺少战斗会话，结束回合",
	"no_actor": "没有当前单位，结束回合",
	"inactive": "单位无法行动，结束回合",
	"combo_shot": "欠下的连击必须优先打掉",
	"fixed_cycle": "按固定行动循环执行",
}
const SKILL_REASONS: Array[String] = [
	"enemy_aim", "enemy_defense", "enemy_ignite", "enemy_burn", "enemy_summon",
	"fire_support", "heal_ally", "skill_attack", "skill_area", "skill_rocket",
	"skill_shield", "skill_control", "skill_storm", "skill_bash", "skill_melee_burst",
	"skill_ally_buff", "skill_summon", "skill_defense", "skill_burn", "skill_aim",
]

static var _role_names: Dictionary = {}
static var _directive_names: Dictionary = {}
static var _tables_loaded: bool = false
static var _warned: Dictionary = {}


static func _ensure_tables() -> void:
	if _tables_loaded:
		return
	_tables_loaded = true
	_role_names.clear()
	_directive_names.clear()
	var roles_raw: Variant = ConfigLoader.read_json(ROLES_PATH)
	if roles_raw is Dictionary:
		var roles_map: Variant = (roles_raw as Dictionary).get("roles", {})
		if roles_map is Dictionary:
			for key: Variant in (roles_map as Dictionary).keys():
				var entry: Variant = (roles_map as Dictionary)[key]
				if entry is Dictionary:
					_role_names[str(key)] = str((entry as Dictionary).get("display_name", str(key)))
	var dir_raw: Variant = ConfigLoader.read_json(DIRECTIVES_PATH)
	if dir_raw is Dictionary:
		var dir_map: Variant = (dir_raw as Dictionary).get("directives", {})
		if dir_map is Dictionary:
			for key2: Variant in (dir_map as Dictionary).keys():
				var entry2: Variant = (dir_map as Dictionary)[key2]
				if entry2 is Dictionary:
					_directive_names[str(key2)] = str((entry2 as Dictionary).get("display_name", str(key2)))


static func _warn_once(key: String, msg: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("[AI解释] " + msg)


static func role_display_name(role_id: String) -> String:
	if role_id.is_empty():
		return ""
	_ensure_tables()
	if _role_names.has(role_id):
		return sanitize_for_ui(str(_role_names[role_id]))
	_warn_once("role:" + role_id, "未知角色 id：%s，回落显示 id" % role_id)
	return role_id


static func directive_display_name(directive_id: String) -> String:
	if directive_id.is_empty():
		return ""
	_ensure_tables()
	if _directive_names.has(directive_id):
		return sanitize_for_ui(str(_directive_names[directive_id]))
	_warn_once("directive:" + directive_id, "未知指令 id：%s，回落显示 id" % directive_id)
	return directive_id


static func is_skill_kind(kind: int) -> bool:
	match kind:
		AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE, AiDecision.Kind.SKILL_BURN, \
		AiDecision.Kind.SKILL_AREA, AiDecision.Kind.SKILL_BASH, AiDecision.Kind.SKILL_ROCKET, \
		AiDecision.Kind.SKILL_SHIELD, AiDecision.Kind.SKILL_CONTROL, AiDecision.Kind.SKILL_STORM, \
		AiDecision.Kind.SKILL_MELEE_BURST, AiDecision.Kind.SKILL_ALLY_BUFF, AiDecision.Kind.SKILL_SUMMON:
			return true
	return false


## 面向玩家/新 UI 的文本净化：数据里的点号与竖线替换为中文标点/空格，避免出现在新界面文案中。
static func sanitize_for_ui(text: String) -> String:
	return text.replace("·", " ").replace("|", "，")


static func signed_text(value: float, decimals: int = 1) -> String:
	var fmt: String = "%." + str(decimals) + "f"
	var text: String = fmt % value
	if value >= 0.0:
		return "+" + text
	return text


static func action_text(decision: AiDecision) -> String:
	if decision == null:
		return "无决策"
	match decision.kind:
		AiDecision.Kind.ATTACK:
			return "开火攻击"
		AiDecision.Kind.COMBO:
			return "连击射击"
		AiDecision.Kind.MOVE:
			if decision.dest_cell.x >= 0:
				return "移动到 (%d,%d)" % [decision.dest_cell.x, decision.dest_cell.y]
			return "移动"
		AiDecision.Kind.OPEN_DOOR:
			if decision.dest_cell.x >= 0:
				return "打开门 (%d,%d)" % [decision.dest_cell.x, decision.dest_cell.y]
			return "开门"
		AiDecision.Kind.OVERWATCH:
			return "监视"
		AiDecision.Kind.RELOAD:
			return "换弹"
		AiDecision.Kind.HEAL:
			return "治疗"
		AiDecision.Kind.CROUCH:
			return "蹲伏防守"
		AiDecision.Kind.END_TURN:
			return "结束回合"
		_:
			if is_skill_kind(decision.kind):
				var label: String = decision.skill_label
				if label.is_empty():
					label = "技能"
				return "施放技能：" + sanitize_for_ui(label)
	return "执行行动"


static func reason_text(decision: AiDecision) -> String:
	if decision == null:
		return ""
	var code: String = decision.reason_code
	if code.is_empty():
		code = decision.reason
	if not code.is_empty():
		if REASON_TEXT.has(code):
			return str(REASON_TEXT[code])
		if SKILL_REASONS.has(code):
			return "技能收益高于其它候选"
		if code.begins_with("skill:"):
			return "技能收益高于其它候选"
	if is_skill_kind(decision.kind):
		return "技能收益高于其它候选"
	if decision.kind == AiDecision.Kind.ATTACK or decision.kind == AiDecision.Kind.COMBO:
		return "当前目标与站位综合收益最高"
	if decision.kind == AiDecision.Kind.MOVE:
		return "移动到评分更高的站位"
	if decision.kind == AiDecision.Kind.OPEN_DOOR:
		return "路径上的门需要先打开"
	if decision.kind == AiDecision.Kind.END_TURN:
		return "没有可执行的候选行动"
	if not decision.reason.is_empty():
		return sanitize_for_ui(decision.reason)
	return action_text(decision)


static func score_items(decision: AiDecision, limit: int = 6) -> Array[Dictionary]:
	if decision == null:
		return []
	return score_items_from_breakdown(decision.breakdown, limit)


## 把任意 raw breakdown 字典转换成中文评分项（候选解释与选中动作共用同一映射/排序）。
static func score_items_from_breakdown(raw: Dictionary, limit: int = 6) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key_v: Variant in raw.keys():
		var key: String = str(key_v)
		if META_KEYS.has(key):
			continue
		var value: Variant = raw[key_v]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			continue
		var f: float = float(value)
		if is_nan(f) or is_inf(f) or absf(f) < 0.0001:
			continue
		if not SCORE_KEY_TO_LABEL.has(key):
			continue
		out.append({
			"key": key,
			"label": str(SCORE_KEY_TO_LABEL[key]),
			"value": f,
			"value_text": signed_text(f, 1),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av: float = absf(float(a.get("value", 0.0)))
		var bv: float = absf(float(b.get("value", 0.0)))
		if not is_equal_approx(av, bv):
			return av > bv
		var ak: String = str(a.get("key", ""))
		var bk: String = str(b.get("key", ""))
		var ai: int = SCORE_LABELS.find(str(a.get("label", "")))
		var bi: int = SCORE_LABELS.find(str(b.get("label", "")))
		if ai != bi:
			return ai < bi
		return ak < bk)
	if limit >= 0 and out.size() > limit:
		return out.slice(0, limit)
	return out


static func _cell_arr(cell: Vector2i) -> Variant:
	if cell.x < 0 or cell.y < 0:
		return null
	return [cell.x, cell.y]


static func _int_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array):
			out.append(int(item))
	return out


## 转成 JSON 安全值：Vector2i/Vector2 -> [x,y]，StringName -> String，字典键转字符串，NaN/Inf -> 0。
static func to_json_safe(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2I:
			var c: Vector2i = value as Vector2i
			return [c.x, c.y]
		TYPE_VECTOR2:
			var v: Vector2 = value as Vector2
			return [v.x, v.y]
		TYPE_STRING_NAME:
			return str(value)
		TYPE_FLOAT:
			var f: float = float(value)
			return 0.0 if (is_nan(f) or is_inf(f)) else f
		TYPE_ARRAY:
			var arr: Array = []
			for item: Variant in (value as Array):
				arr.append(to_json_safe(item))
			return arr
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k: Variant in (value as Dictionary).keys():
				d[str(k)] = to_json_safe((value as Dictionary)[k])
			return d
		_:
			return value


static func _numeric_terms(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key_v: Variant in raw.keys():
		var key: String = str(key_v)
		if META_KEYS.has(key):
			continue
		var value: Variant = raw[key_v]
		if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
			var f: float = float(value)
			if not is_nan(f) and not is_inf(f):
				out[key] = f
	return out


## 把只读诊断写入 AiDecision（权重/指令倍率/计划/战术/候选排名/来源/分差）；不改变任何决策结果或状态。
static func attach_diagnostics(decision: AiDecision, actor: Variant, scenario: Variant, plan: Variant,
		weights: Variant, intent_mult: Variant, source: String = "", candidates: Array = [],
		force_source: bool = false) -> void:
	if decision == null:
		return
	if decision.explain_weights.is_empty() and weights != null and weights.has_method("to_dict"):
		var wd: Variant = weights.to_dict()
		if wd is Dictionary:
			decision.explain_weights = to_json_safe((wd as Dictionary).duplicate(true))
	if decision.explain_directive_mul.is_empty() and intent_mult is Dictionary:
		decision.explain_directive_mul = to_json_safe((intent_mult as Dictionary).duplicate(true))
	if decision.explain_plan.is_empty():
		var p: Dictionary = plan if plan is Dictionary else {}
		var role_id: String = decision.role_id
		var roles_raw: Variant = p.get("roles", {})
		if roles_raw is Dictionary and actor != null:
			var roles: Dictionary = roles_raw as Dictionary
			var uid_v: Variant = actor.get("unit_id") if actor is Object else null
			if uid_v != null:
				if roles.has(uid_v):
					role_id = str(roles[uid_v])
				elif roles.has(str(uid_v)):
					role_id = str(roles[str(uid_v)])
		var directive_id: String = str(p.get("directive", decision.directive_id))
		var prim: Variant = {}
		if actor != null and p.get("primitives", null) is Dictionary:
			var pm: Dictionary = p["primitives"]
			var uid_v2: Variant = actor.get("unit_id") if actor is Object else null
			if uid_v2 != null:
				if pm.has(uid_v2):
					prim = pm[uid_v2]
				elif pm.has(str(uid_v2)):
					prim = pm[str(uid_v2)]
		var reason_text_value: String = ""
		if actor != null and p.get("reasons", null) is Dictionary:
			var rm: Dictionary = p["reasons"]
			var uid_v3: Variant = actor.get("unit_id") if actor is Object else null
			if uid_v3 != null:
				if rm.has(uid_v3):
					reason_text_value = str(rm[uid_v3])
				elif rm.has(str(uid_v3)):
					reason_text_value = str(rm[str(uid_v3)])
		decision.explain_plan = {
			"directive_id": directive_id,
			"directive_display": directive_display_name(directive_id),
			"role_id": role_id,
			"role_display": role_display_name(role_id),
			"focus_target_id": int(p.get("focus_target_id", -1)),
			"protect_target_ids": _int_list(p.get("protect_target_ids", [])),
			"flank_target_id": int(p.get("flank_target_id", -1)),
			"slot_demands": to_json_safe(p.get("slot_demands", {})),
			"primitives": to_json_safe(prim),
			"reason_text": sanitize_for_ui(reason_text_value),
		}
		if decision.role_id.is_empty() and not role_id.is_empty():
			decision.role_id = role_id
		if decision.directive_id.is_empty() and not directive_id.is_empty():
			decision.directive_id = directive_id
	if decision.explain_tactical.is_empty() and scenario != null and scenario.has_method("tactical_of") and actor != null:
		var tv: Dictionary = {}
		var raw_t: Variant = scenario.tactical_of(int(actor.get("unit_id")))
		if raw_t is Dictionary:
			var vals: Variant = (raw_t as Dictionary).get("values", {})
			if vals is Dictionary:
				var vdict: Dictionary = vals as Dictionary
				for key: String in ["tags", "role_fit", "behaviors", "threat_priority", "enabled_primitives"]:
					if vdict.has(key):
						tv[key] = to_json_safe(vdict[key])
		decision.explain_tactical = tv
	if not source.is_empty() and (force_source or decision.explain_source.is_empty()):
		decision.explain_source = source
	if not candidates.is_empty():
		var out: Array[Dictionary] = []
		var limit: int = mini(6, candidates.size())
		for i: int in range(limit):
			var c: Variant = candidates[i]
			if c == null:
				continue
			var raw_bd: Variant = c.get("breakdown") if c is Object else null
			var c_bd: Dictionary = raw_bd if raw_bd is Dictionary else {}
			var cd_raw: Variant = c.get("decision") if c is Object else null
			var c_dec: AiDecision = cd_raw as AiDecision if cd_raw is AiDecision else null
			var dest_raw: Variant = c.get("dest_cell") if c is Object else null
			var dest_val: Variant = _cell_arr(dest_raw as Vector2i) if dest_raw is Vector2i else null
			var path_raw: Variant = c.get("path") if c is Object else null
			var path_len: int = (path_raw as Array).size() if path_raw is Array else 0
			var entry: Dictionary = {
				"provider": str(c.get("provider") if c is Object else ""),
				"kind": int(c.get("kind") if c is Object else 0),
				"kind_name": AiDecision.kind_name(int(c.get("kind") if c is Object else 0)),
				"action_text": sanitize_for_ui(action_text(c_dec)) if c_dec != null else str(c.get("provider") if c is Object else ""),
				"target_unit_id": int(c.get("target_unit_id") if c is Object else -1),
				"dest_cell": dest_val,
				"path_len": path_len,
				"skill_id": str(c.get("skill_id") if c is Object else ""),
				"skill_label": sanitize_for_ui(str(c.get("skill_label") if c is Object else "")),
				"score": float(c.get("score") if c is Object else 0.0),
				"reason": sanitize_for_ui(str(c.get("reason") if c is Object else "")),
				"selected": i == 0,
				"score_items": score_items_from_breakdown(c_bd, 8),
				"formula_terms": _numeric_terms(c_bd),
			}
			if c_dec != null and i == 0:
				entry["planned_action"] = to_json_safe(c_dec.planned_action)
			out.append(entry)
		decision.explain_candidates = out
		decision.explain_gap = maxf(0.0, float(candidates[0].get("score")) - float(candidates[1].get("score"))) if candidates.size() > 1 else 0.0


static func fill_missing_diagnostics(decision: AiDecision, actor: Variant, scenario: Variant, plan: Variant,
		weights: Variant, intent_mult: Variant, source: String = "", force_source: bool = false) -> void:
	attach_diagnostics(decision, actor, scenario, plan, weights, intent_mult, source, [], force_source)


## P5+ 看板遥测：导出只读决策解释数据（自然语言字段 + 权重/公式/候选/计划等程序语言数据）。
static func telemetry_decision(decision: AiDecision, _actor: Variant = null, _scenario: Variant = null) -> Dictionary:
	if decision == null:
		return {}
	var role_id: String = decision.role_id
	var directive_id: String = decision.directive_id
	var fixed_cycle: Dictionary = {}
	if decision.explain_plan.has("action_cycle"):
		fixed_cycle = {
			"action_cycle": to_json_safe(decision.explain_plan.get("action_cycle", [])),
			"cursor": int(decision.explain_plan.get("action_cycle_cursor", 0)),
		}
	return {
		"kind": decision.kind,
		"kind_name": AiDecision.kind_name(decision.kind),
		"action_text": action_text(decision),
		"reason_code": decision.reason_code,
		"reason_text": reason_text(decision),
		"reason": sanitize_for_ui(decision.reason),
		"target_unit_id": decision.target_unit_id,
		"dest_cell": _cell_arr(decision.dest_cell),
		"path": to_json_safe(decision.path),
		"skill_id": str(decision.skill_id),
		"skill_label": sanitize_for_ui(decision.skill_label),
		"skill_target_ids": _int_list(decision.skill_target_ids),
		"direction": [decision.direction.x, decision.direction.y],
		"score": decision.score,
		"role_id": role_id,
		"role_display": role_display_name(role_id),
		"directive_id": directive_id,
		"directive_display": directive_display_name(directive_id),
		"score_items": score_items(decision, 8),
		"commitment_kept": to_json_safe(decision.commitment_kept),
		"planned_action": to_json_safe(decision.planned_action),
		"weights": to_json_safe(decision.explain_weights),
		"directive_mul": to_json_safe(decision.explain_directive_mul),
		"plan": to_json_safe(decision.explain_plan),
		"tactical": to_json_safe(decision.explain_tactical),
		"candidates": to_json_safe(decision.explain_candidates),
		"gap": decision.explain_gap,
		"source": decision.explain_source,
		"fixed_cycle": fixed_cycle,
	}


static func enrich(decision: AiDecision, p_role_id: String = "", p_directive_id: String = "") -> void:
	if decision == null:
		return
	if decision.role_id.is_empty() and not p_role_id.is_empty():
		decision.role_id = p_role_id
	if decision.directive_id.is_empty() and not p_directive_id.is_empty():
		decision.directive_id = p_directive_id
	if decision.reason_code.is_empty():
		decision.reason_code = decision.reason if not decision.reason.is_empty() else AiDecision.kind_name(decision.kind).to_lower()
	if decision.commitment_kept.is_empty():
		decision.commitment_kept = {"target": false, "position": false, "plan": false}
	else:
		for key: String in ["target", "position", "plan"]:
			if not decision.commitment_kept.has(key):
				decision.commitment_kept[key] = false
	if decision.score_breakdown.is_empty():
		decision.score_breakdown = score_items(decision, 6)


static func console_line(entry: Dictionary) -> String:
	if entry.is_empty():
		return "[AI] 无记录"
	var role_id: String = str(entry.get("role_id", ""))
	var directive_id: String = str(entry.get("directive_id", ""))
	var role_disp: String = role_display_name(role_id)
	var dir_disp: String = directive_display_name(directive_id)
	var role_part: String = role_id + ("(" + role_disp + ")" if not role_disp.is_empty() else "")
	var dir_part: String = directive_id + ("(" + dir_disp + ")" if not dir_disp.is_empty() else "")
	var target_id: int = int(entry.get("target_unit_id", -1))
	var dest: Variant = entry.get("dest_cell", Vector2i(-1, -1))
	var dest_text: String = str(dest)
	if dest is Vector2i:
		dest_text = "(%d,%d)" % [(dest as Vector2i).x, (dest as Vector2i).y]
	var committed: Dictionary = entry.get("commitment_kept", {}) as Dictionary
	var commit_text: String = "target=%d,position=%d,plan=%d" % [
		1 if bool(committed.get("target", false)) else 0,
		1 if bool(committed.get("position", false)) else 0,
		1 if bool(committed.get("plan", false)) else 0,
	]
	return "[AI] r%d u%d role=%s directive=%s %s target=%d dest=%s skill=%s score=%.1f code=%s reason=%s committed=%s planned=%s submitted=%s" % [
		int(entry.get("round", 0)), int(entry.get("unit_id", -1)),
		role_part, dir_part, str(entry.get("action", "")), target_id,
		dest_text, str(entry.get("skill_id", "")), float(entry.get("score", 0.0)),
		str(entry.get("reason_code", "")),
		reason_text_from_code(str(entry.get("reason_code", "")), str(entry.get("reason", ""))),
		commit_text, "1" if bool(entry.get("planned", false)) else "0",
		"1" if bool(entry.get("submitted", false)) else "0",
	]


static func reason_text_from_code(code: String, fallback: String = "") -> String:
	if REASON_TEXT.has(code):
		return str(REASON_TEXT[code])
	if SKILL_REASONS.has(code) or code.begins_with("skill:"):
		return "技能收益高于其它候选"
	if not fallback.is_empty():
		return sanitize_for_ui(fallback)
	return sanitize_for_ui(code)


## UI 详情可用基础行（不含单位显示名；UI 可自行补充名称与折叠评分项）。
static func intent_lines(preview: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	if preview.is_empty():
		lines.append("暂无意图预告")
		return lines
	var role_disp: String = str(preview.get("role_display", ""))
	var dir_disp: String = str(preview.get("directive_display", ""))
	if not role_disp.is_empty() or not dir_disp.is_empty():
		lines.append("角色：%s  指令：%s" % [role_disp if not role_disp.is_empty() else "未知", dir_disp if not dir_disp.is_empty() else "无"])
	lines.append("下一步：" + str(preview.get("action_text", "")))
	var target_id: int = int(preview.get("target_unit_id", -1))
	if target_id >= 0:
		lines.append("目标单位：u%d" % target_id)
	var dest_cell: Variant = preview.get("dest_cell", Vector2i(-1, -1))
	if dest_cell is Vector2i and (dest_cell as Vector2i).x >= 0:
		lines.append("落点：(%d,%d)" % [(dest_cell as Vector2i).x, (dest_cell as Vector2i).y])
	var protect_ids: Array = preview.get("protect_target_ids", []) as Array
	if not protect_ids.is_empty():
		if bool(preview.get("is_protector", false)):
			lines.append("保护目标：%d 个高价值单位" % protect_ids.size())
		elif bool(preview.get("is_protected_hvt", false)):
			lines.append("状态：正被护卫")
	var focus_id: int = int(preview.get("focus_target_id", -1))
	if focus_id >= 0:
		lines.append("集火目标：u%d" % focus_id)
	return lines
