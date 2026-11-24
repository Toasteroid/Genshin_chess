class_name ConditionEval
extends RefCounted
## 逻辑层 · 条件语言：**求值**（纯函数，无状态、无副作用）。
##
## 输入：一条规则（JSON 解析后的 Variant）+ 一份条件快照（ConditionFacts）。
## 输出：true / false。就这么多。
##
## 三条刻意的判定口径：
##   1. **配置写错不等于命中**：规则非法时返回 false 并 push_error（不静默通过）；
##   2. **缺失的事实不等于命中**：事件类 fact 在没有事件上下文时缺失 → false。
##      这条保证「受击时触发」的技能不会在「按钮能不能点」的判定里误触发；
##   3. **类型不匹配不等于命中**：布尔拿去做大小比较 → false。
##
## 依赖方向：只依赖 shared/ConditionFacts，不认识 core、不认识 UnitState（A-12）。


## 求值。规则非法 / 事实缺失 / 类型不匹配一律 false。
static func matches(rule: Variant, facts: ConditionFacts) -> bool:
	if facts == null:
		push_error("ConditionEval: facts 为 null")
		return false
	var error: String = ConditionRule.validate(rule)
	if not error.is_empty():
		push_error("ConditionEval: 非法条件「%s」" % error)
		return false
	return _eval(rule as Dictionary, facts)


## 返回**不满足**的叶子条件（全部为空 = 命中）。用于把「为什么点不了」写清楚。
static func unmet(rule: Variant, facts: ConditionFacts) -> Array[String]:
	var out: Array[String] = []
	if facts == null:
		return out
	var error: String = ConditionRule.validate(rule)
	if not error.is_empty():
		out.append("非法条件：%s" % error)
		return out
	_collect_unmet(rule as Dictionary, facts, out)
	return out


# ---------------------------------------------------------------- 内部

static func _eval(dict: Dictionary, facts: ConditionFacts) -> bool:
	if dict.has(ConditionRule.KEY_ALL):
		for child: Variant in dict[ConditionRule.KEY_ALL] as Array:
			if not _eval(child as Dictionary, facts):
				return false
		return true
	if dict.has(ConditionRule.KEY_ANY):
		for child: Variant in dict[ConditionRule.KEY_ANY] as Array:
			if _eval(child as Dictionary, facts):
				return true
		return false
	if dict.has(ConditionRule.KEY_NOT):
		return not _eval(dict[ConditionRule.KEY_NOT] as Dictionary, facts)
	if dict.has(ConditionRule.KEY_HEDIFF):
		return facts.has_hediff(StringName(dict[ConditionRule.KEY_HEDIFF]))
	if dict.has(ConditionRule.KEY_COMPARE):
		return _compare(dict, facts)
	return false


static func _compare(dict: Dictionary, facts: ConditionFacts) -> bool:
	var fact: StringName = StringName(dict[ConditionRule.KEY_COMPARE])
	if not facts.has_fact(fact):
		return false
	var left: Variant = facts.value_of(fact)
	if left == null:
		return false
	var op: String = str(dict[ConditionRule.KEY_OP])
	var right: Variant = dict[ConditionRule.KEY_VALUE]

	var left_type: int = typeof(left)
	var right_type: int = typeof(right)
	var left_numeric: bool = left_type == TYPE_INT or left_type == TYPE_FLOAT
	var right_numeric: bool = right_type == TYPE_INT or right_type == TYPE_FLOAT

	if left_numeric and right_numeric:
		var a: float = float(left)
		var b: float = float(right)
		match op:
			"<": return a < b
			"<=": return a <= b
			">": return a > b
			">=": return a >= b
			"==": return is_equal_approx(a, b)
			"!=": return not is_equal_approx(a, b)
		return false

	# 非数值只允许全等比较（布尔 / 字符串）
	if not ConditionRule.OPS_EQUALITY.has(op):
		return false
	var same: bool = _values_equal(left, right)
	return same if op == "==" else not same


static func _values_equal(left: Variant, right: Variant) -> bool:
	if typeof(left) == TYPE_BOOL and typeof(right) == TYPE_BOOL:
		return bool(left) == bool(right)
	return str(left) == str(right)


static func _collect_unmet(dict: Dictionary, facts: ConditionFacts, out: Array[String]) -> void:
	if dict.has(ConditionRule.KEY_NOT):
		var inner: Dictionary = dict[ConditionRule.KEY_NOT] as Dictionary
		if _eval(inner, facts):
			out.append("not(%s) 不成立" % ConditionRule.describe(inner))
		return
	if dict.has(ConditionRule.KEY_ANY) or dict.has(ConditionRule.KEY_ALL):
		if _eval(dict, facts):
			return
		var key: String = ConditionRule.KEY_ALL if dict.has(ConditionRule.KEY_ALL) else ConditionRule.KEY_ANY
		for child: Variant in dict[key] as Array:
			_collect_unmet(child as Dictionary, facts, out)
		return
	if not _eval(dict, facts):
		out.append(ConditionRule.describe(dict))
