class_name ConditionEval
extends RefCounted
## 逻辑层 · 条件语言：**求值**（纯函数，无状态、无副作用）。
##
## 输入：一条规则 + 一份 ConditionContext（self / source / target 三个槽位 + 事件上下文）。
## 输出：true / false。就这么多。
##
## 四条刻意的判定口径：
##   1. **配置写错 ≠ 命中**：规则非法 → push_error + false（不静默通过）；
##   2. **槽位缺失 ≠ 命中**：规则指向的 target 槽位为 null → false
##      （「敌人的血量低于 30%」在只有自己的上下文里不会误触发）；
##   3. **事实缺失 ≠ 命中**：事件类 fact 在没有事件上下文时缺失 → false
##      （「受击时触发」的技能不会在「按钮能不能点」的判定里误触发）；
##   4. **类型不匹配 ≠ 命中**：布尔拿去做大小比较 → false。
##
## 依赖方向：只依赖 shared/{ConditionFacts, ConditionContext}，不认识 core（A-12）。


## 求值。非法规则 / 槽位缺失 / 事实缺失 / 类型不匹配一律 false。
static func matches(rule: Variant, context: ConditionContext) -> bool:
	if context == null:
		push_error("ConditionEval: context 为 null")
		return false
	var error: String = ConditionRule.validate(rule)
	if not error.is_empty():
		push_error("ConditionEval: 非法条件「%s」" % error)
		return false
	return _eval(rule as Dictionary, context)


## 返回**不满足**的叶子条件（空数组 = 命中）。用于把「为什么点不了」说清楚。
static func unmet(rule: Variant, context: ConditionContext) -> Array[String]:
	var out: Array[String] = []
	if context == null:
		return out
	var error: String = ConditionRule.validate(rule)
	if not error.is_empty():
		out.append("非法条件：%s" % error)
		return out
	_collect_unmet(rule as Dictionary, context, out)
	return out


# ---------------------------------------------------------------- 内部

static func _eval(dict: Dictionary, context: ConditionContext) -> bool:
	if dict.has(ConditionRule.KEY_ALL):
		for child: Variant in dict[ConditionRule.KEY_ALL] as Array:
			if not _eval(child as Dictionary, context):
				return false
		return true
	if dict.has(ConditionRule.KEY_ANY):
		for child: Variant in dict[ConditionRule.KEY_ANY] as Array:
			if _eval(child as Dictionary, context):
				return true
		return false
	if dict.has(ConditionRule.KEY_NOT):
		return not _eval(dict[ConditionRule.KEY_NOT] as Dictionary, context)
	if dict.has(ConditionRule.KEY_HEDIFF):
		var facts: ConditionFacts = context.facts_for(_target_of(dict))
		if facts == null:
			return false
		return facts.has_hediff(StringName(dict[ConditionRule.KEY_HEDIFF]))
	if dict.has(ConditionRule.KEY_COMPARE):
		return _compare(dict, context)
	return false


static func _target_of(dict: Dictionary) -> StringName:
	if dict.has(ConditionRule.KEY_TARGET):
		return StringName(dict[ConditionRule.KEY_TARGET])
	return ConditionContext.DEFAULT_TARGET


## 取左值：事件类 fact 走上下文，单位类 fact 走 target 指定的槽位。取不到返回 null。
static func _left_value(dict: Dictionary, context: ConditionContext) -> Variant:
	var fact: StringName = StringName(dict[ConditionRule.KEY_COMPARE])
	if ConditionContext.is_event_fact(fact):
		if dict.has(ConditionRule.KEY_TARGET):
			# 校验期已经挡住；这里再防一次，避免有人绕过校验直接调用
			return null
		return context.event_value_of(fact)
	var facts: ConditionFacts = context.facts_for(_target_of(dict))
	if facts == null or not facts.has_fact(fact):
		return null
	return facts.value_of(fact)


static func _compare(dict: Dictionary, context: ConditionContext) -> bool:
	var left: Variant = _left_value(dict, context)
	if left == null:
		return false
	var op: String = str(dict.get(ConditionRule.KEY_OP))
	var right: Variant = dict[ConditionRule.KEY_VALUE]

	var left_type: int = typeof(left)
	var right_type: int = typeof(right)
	var left_numeric: bool = left_type == TYPE_INT or left_type == TYPE_FLOAT
	var right_numeric: bool = right_type == TYPE_INT or right_type == TYPE_FLOAT

	if left_numeric and right_numeric:
		var a: float = float(left)
		var b: float = float(right)
		match op:
			"<":
				return a < b
			"<=":
				return a <= b
			">":
				return a > b
			">=":
				return a >= b
			"==":
				return is_equal_approx(a, b)
			"!=":
				return not is_equal_approx(a, b)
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


static func _collect_unmet(dict: Dictionary, context: ConditionContext, out: Array[String]) -> void:
	if dict.has(ConditionRule.KEY_NOT):
		var inner: Dictionary = dict[ConditionRule.KEY_NOT] as Dictionary
		if _eval(inner, context):
			out.append("not(%s) 不成立" % ConditionRule.describe(inner))
		return
	if dict.has(ConditionRule.KEY_ANY) or dict.has(ConditionRule.KEY_ALL):
		if _eval(dict, context):
			return
		var key: String = ConditionRule.KEY_ALL if dict.has(ConditionRule.KEY_ALL) else ConditionRule.KEY_ANY
		for child: Variant in dict[key] as Array:
			_collect_unmet(child as Dictionary, context, out)
		return
	if not _eval(dict, context):
		out.append(ConditionRule.describe(dict))
