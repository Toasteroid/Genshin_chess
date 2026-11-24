class_name ConditionRule
extends RefCounted
## 逻辑层 · 条件语言：**语法与校验**（闭集 5 原语 + 一个可选的 target 列）。
##
## 依据：A-04（技能写配置）/ A-12（shared ← systems/* ← core）。
## 语法（JSON，唯一真相见 doc/20261123_2158/ARCHITECTURE.md §10）：
##   比较   { "fact": "hp_ratio", "op": "<=", "value": 0.3 }              默认看 self
##   跨单位 { "fact": "hp_ratio", "target": "target", "op": "<=", "value": 0.3 }
##   存在   { "hediff": "burning" }
##   与/或/非 { "all": [...] } / { "any": [...] } / { "not": {...} }
##
## target 是**词表的一列**，不是新原语：self / source / target 三个槽位，
## 缺省 = self。事件类 fact（event_kind / damage / is_kill / skill_id / hediff_id）
## 描述的是事件本身，**不接受** target —— 写了会在校验期报错，而不是行为不明。
##
## 为什么必须是闭集：条件只回答「是不是」，副作用永远由调用方产出
## （BattleAction / Hediff / 事件）。没有循环、没有赋值、不能调用函数。
##
## 不做什么：不求值（ConditionEval 的事）、不读文件、不认识 UnitState。

const KEY_COMPARE: String = "fact"
const KEY_HEDIFF: String = "hediff"
const KEY_ALL: String = "all"
const KEY_ANY: String = "any"
const KEY_NOT: String = "not"
const KEY_OP: String = "op"
const KEY_VALUE: String = "value"
const KEY_TARGET: String = "target"

const PRIMARY_KEYS: Array[String] = [KEY_COMPARE, KEY_HEDIFF, KEY_ALL, KEY_ANY, KEY_NOT]
## 只有 == / != 能用于非数值；四个大小比较只对数值有意义。
const OPS_ORDERED: Array[String] = ["<", "<=", ">", ">="]
const OPS_EQUALITY: Array[String] = ["==", "!="]
const OPS: Array[String] = ["<", "<=", ">", ">=", "==", "!="]


## 校验一条规则。合法返回空串，否则返回**可读的中文原因**
## （配置写错必须当场报出来，而不是静默地永不触发 —— 与 A-27 同一条口径）。
static func validate(rule: Variant) -> String:
	if typeof(rule) != TYPE_DICTIONARY:
		return "条件必须是 JSON 对象，实际是 %s" % type_string(typeof(rule))
	var dict: Dictionary = rule as Dictionary
	if dict.is_empty():
		return "条件是空对象"

	var primary: String = ""
	for key: String in dict.keys():
		if PRIMARY_KEYS.has(key):
			if not primary.is_empty():
				return "一条条件里只能有一个主键，同时出现 %s 与 %s" % [primary, key]
			primary = key
		elif key != KEY_OP and key != KEY_VALUE and key != KEY_TARGET:
			return "未知的条件键 %s" % key
	if primary.is_empty():
		return "条件缺少主键（fact / hediff / all / any / not 之一）"

	match primary:
		KEY_COMPARE:
			return _validate_compare(dict)
		KEY_HEDIFF:
			var id: Variant = dict.get(KEY_HEDIFF)
			if typeof(id) != TYPE_STRING or str(id).is_empty():
				return "hediff 条件需要非空字符串 id"
			if dict.has(KEY_TARGET):
				return "hediff 条件不接受 target（它查的是「这个单位身上有没有」，槽位由外层决定）"
			return ""
		KEY_ALL, KEY_ANY:
			var children: Variant = dict.get(primary)
			if typeof(children) != TYPE_ARRAY:
				return "%s 条件需要一个规则数组" % primary
			var list: Array = children as Array
			if list.is_empty():
				return "%s 条件的数组不能为空" % primary
			for child: Variant in list:
				var child_error: String = validate(child)
				if not child_error.is_empty():
					return "%s 里有一条非法条件：%s" % [primary, child_error]
			return ""
		KEY_NOT:
			var inner_error: String = validate(dict.get(KEY_NOT))
			if not inner_error.is_empty():
				return "not 里有一条非法条件：%s" % inner_error
			return ""
	return "未知的条件主键 %s" % primary


static func _validate_compare(dict: Dictionary) -> String:
	var fact: Variant = dict.get(KEY_COMPARE)
	if typeof(fact) != TYPE_STRING:
		return "fact 需要一个字符串"
	var fact_name: StringName = StringName(fact)
	if not ConditionContext.is_known_fact(fact_name):
		return "未知的 fact %s（词表见 ConditionFacts.VOCABULARY / ConditionContext.EVENT_VOCABULARY）" % fact
	var target_error: String = _validate_target(dict, fact_name)
	if not target_error.is_empty():
		return target_error
	var op: Variant = dict.get(KEY_OP)
	if typeof(op) != TYPE_STRING or not OPS.has(op):
		return "op 必须是 %s 之一，实际是 %s" % [str(OPS), str(op)]
	if not dict.has(KEY_VALUE):
		return "比较条件缺少 value"
	var value: Variant = dict.get(KEY_VALUE)
	var value_type: int = typeof(value)
	var value_ok: bool = value_type == TYPE_INT or value_type == TYPE_FLOAT \
		or value_type == TYPE_BOOL or value_type == TYPE_STRING
	if not value_ok:
		return "value 只能是数字 / 布尔 / 字符串，实际是 %s" % type_string(value_type)
	if OPS_ORDERED.has(op) and value_type == TYPE_BOOL:
		return "op %s 只用于数值比较，value 却是布尔" % op
	return ""


static func _validate_target(dict: Dictionary, fact: StringName) -> String:
	if not dict.has(KEY_TARGET):
		return ""
	var target: Variant = dict.get(KEY_TARGET)
	if typeof(target) != TYPE_STRING:
		return "target 需要一个字符串（self / source / target）"
	if not ConditionContext.is_known_target(StringName(target)):
		return "未知的 target %s（只允许 self / source / target）" % target
	if ConditionContext.is_event_fact(fact):
		return "事件类 fact %s 不接受 target（它描述事件本身，不是某个单位的状态）" % fact
	return ""


## 把规则摊成一行，用于日志与「为什么这个技能点不了」的说明。
static func describe(rule: Variant) -> String:
	if typeof(rule) != TYPE_DICTIONARY:
		return "<非法条件>"
	var dict: Dictionary = rule as Dictionary
	if dict.has(KEY_ALL):
		return "all(%s)" % _join_rules(dict[KEY_ALL])
	if dict.has(KEY_ANY):
		return "any(%s)" % _join_rules(dict[KEY_ANY])
	if dict.has(KEY_NOT):
		return "not(%s)" % describe(dict[KEY_NOT])
	if dict.has(KEY_HEDIFF):
		return "hediff==%s" % str(dict[KEY_HEDIFF])
	if dict.has(KEY_COMPARE):
		var target: String = ""
		if dict.has(KEY_TARGET):
			target = "[%s]." % str(dict[KEY_TARGET])
		return "%s%s %s %s" % [
			target, str(dict.get(KEY_COMPARE)), str(dict.get(KEY_OP)), str(dict.get(KEY_VALUE)),
		]
	return "<空条件>"


static func _join_rules(children: Variant) -> String:
	if typeof(children) != TYPE_ARRAY:
		return "?"
	var parts: Array[String] = []
	for child: Variant in children as Array:
		parts.append(describe(child))
	return ", ".join(parts)
