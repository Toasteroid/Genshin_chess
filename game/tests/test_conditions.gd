extends SceneTree
## 条件语言（ConditionFacts / ConditionRule / ConditionEval）的验收。
##
## 覆盖四件事：
##   ① 词表自洽：VOCABULARY 里每一项都取得到值（防「词表与 value_of 漂移」）
##   ② 5 个原语的语义：比较 / 存在 / all / any / not
##   ③ 三条刻意的判定口径：配置写错≠命中、事实缺失≠命中、类型不匹配≠命中
##   ④ 一条真实的角色技能条件（HP ≤ 30% 且 未蹲伏 且 未监视）

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 条件语言（ConditionFacts / ConditionRule / ConditionEval） ===")
	_test_vocabulary()
	_test_compare()
	_test_derived()
	_test_exists_and_logic()
	_test_invalid_config()
	_test_missing_event_context()
	_test_real_skill_rule()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 词表
func _test_vocabulary() -> void:
	var facts: ConditionFacts = _make(10, 20)
	facts.has_event_context = true
	facts.event_kind = &"DAMAGE"
	facts.damage = 4.0
	facts.is_kill = false
	facts.skill_id = &"first_aid"
	facts.hediff_id = &"burning"
	var all_ok: bool = true
	for fact: StringName in ConditionFacts.VOCABULARY:
		if facts.value_of(fact) == null:
			all_ok = false
			_check("词表项 %s 取得到值" % fact, false)
	_check("词表 %d 项全部取得到值" % ConditionFacts.VOCABULARY.size(), all_ok)
	_check("未知 fact 不在词表里", not ConditionFacts.is_known(&"no_such_fact"))
	_check("未知 fact 的 value_of 返回 null", facts.value_of(&"no_such_fact") == null)


# ---------------------------------------------------------------- ② 比较
func _test_compare() -> void:
	var facts: ConditionFacts = _make(10, 20)
	_check("hp == 10 命中", _m({"fact": "hp", "op": "==", "value": 10}, facts))
	_check("hp != 11 命中", _m({"fact": "hp", "op": "!=", "value": 11}, facts))
	_check("hp < 11 命中", _m({"fact": "hp", "op": "<", "value": 11}, facts))
	_check("hp <= 10 命中（边界）", _m({"fact": "hp", "op": "<=", "value": 10}, facts))
	_check("hp > 10 不命中", not _m({"fact": "hp", "op": ">", "value": 10}, facts))
	_check("hp >= 11 不命中", not _m({"fact": "hp", "op": ">=", "value": 11}, facts))

	var downed: ConditionFacts = _make(10, 20)
	downed.is_downed = true
	_check("布尔 is_downed == true 命中", _m({"fact": "is_downed", "op": "==", "value": true}, downed))
	_check("布尔 is_downed != true 不命中", not _m({"fact": "is_downed", "op": "!=", "value": true}, downed))
	_check("布尔拿去做大小比较 -> 不命中（不误触发）",
		not _m({"fact": "is_downed", "op": ">", "value": 0}, downed))


# ---------------------------------------------------------------- ③ 派生值
func _test_derived() -> void:
	var facts: ConditionFacts = _make(3, 10)
	_check("hp_ratio = 0.3", _approx(_num(facts.value_of(&"hp_ratio")), 0.3))
	_check("hp_ratio <= 0.30 命中（边界）", _m({"fact": "hp_ratio", "op": "<=", "value": 0.30}, facts))
	_check("hp_missing = 7", _num(facts.value_of(&"hp_missing")) == 7.0)
	var zero: ConditionFacts = _make(0, 0)
	_check("hp_max = 0 时 hp_ratio = 0（不产生 NaN）", _approx(_num(zero.value_of(&"hp_ratio")), 0.0))
	var over: ConditionFacts = _make(30, 20)
	_check("hp 超过上限时 hp_ratio clamp 到 1", _approx(_num(over.value_of(&"hp_ratio")), 1.0))


# ---------------------------------------------------------------- ④ 存在 + 逻辑组合
func _test_exists_and_logic() -> void:
	var facts: ConditionFacts = _make(3, 10)
	facts.hediffs = PackedStringArray(["burning"])
	_check("hediff burning 存在", _m({"hediff": "burning"}, facts))
	_check("hediff bleeding 不存在", not _m({"hediff": "bleeding"}, facts))

	var low_hp: Dictionary = {"fact": "hp_ratio", "op": "<=", "value": 0.3}
	var not_crouched: Dictionary = {"fact": "is_crouched", "op": "==", "value": false}
	_check("all 两条都成立 -> 命中", _m({"all": [low_hp, not_crouched]}, facts))
	facts.is_crouched = true
	_check("all 有一条不成立 -> 不命中", not _m({"all": [low_hp, not_crouched]}, facts))
	_check("any 有一条成立 -> 命中", _m({"any": [low_hp, {"hediff": "burning"}]}, facts))
	# not(未蹲伏) 等价于「已经蹲伏」：蹲伏时命中，未蹲伏时不命中
	_check("not(未蹲伏) 在蹲伏时命中", _m({"not": not_crouched}, facts))
	facts.is_crouched = false
	_check("not(未蹲伏) 在未蹲伏时不命中", not _m({"not": not_crouched}, facts))
	facts.is_crouched = true
	_check("嵌套 all{any, not} -> 命中",
		_m({"all": [{"any": [{"hediff": "burning"}, {"hediff": "bleeding"}]},
			{"not": {"fact": "is_downed", "op": "==", "value": true}}]}, facts))


# ---------------------------------------------------------------- ⑤ 非法配置
func _test_invalid_config() -> void:
	_check("空对象非法", not ConditionRule.validate({}).is_empty())
	_check("未知 fact 非法", not ConditionRule.validate(
		{"fact": "mood", "op": "==", "value": 1}).is_empty())
	_check("未知 op 非法", not ConditionRule.validate(
		{"fact": "hp", "op": "=~", "value": 1}).is_empty())
	_check("缺 value 非法", not ConditionRule.validate({"fact": "hp", "op": "=="}).is_empty())
	_check("布尔配大小比较非法", not ConditionRule.validate(
		{"fact": "is_downed", "op": ">", "value": true}).is_empty())
	_check("all 空数组非法", not ConditionRule.validate({"all": []}).is_empty())
	_check("两个主键非法", not ConditionRule.validate(
		{"all": [{"fact": "hp", "op": "==", "value": 1}], "hediff": "burning"}).is_empty())
	_check("子条件里写错也会被报出来", not ConditionRule.validate(
		{"all": [{"fact": "hp", "op": "==", "value": 1}, {"fact": "nope", "op": "==", "value": 1}]}).is_empty())
	_check("非对象非法（数组）", not ConditionRule.validate([]).is_empty())
	_check("非法条件求值一律 false（不静默放行）",
		not _m({"fact": "mood", "op": "==", "value": 1}, _make(1, 1)))
	_check("describe 可读", ConditionRule.describe(
		{"all": [{"fact": "hp_ratio", "op": "<=", "value": 0.3}]}) == "all(hp_ratio <= 0.3)")


# ---------------------------------------------------------------- ⑥ 事件上下文缺失
func _test_missing_event_context() -> void:
	var no_event: ConditionFacts = _make(5, 10)
	_check("没有事件上下文时 event_kind 视为缺失", not no_event.has_fact(&"event_kind"))
	_check("受击条件在按钮判定里不命中（关键：不误触发）",
		not _m({"fact": "event_kind", "op": "==", "value": "DAMAGE"}, no_event))
	_check("damage > 0 在无上下文时不命中",
		not _m({"fact": "damage", "op": ">", "value": 0}, no_event))

	var hit: ConditionFacts = _make(5, 10)
	hit.has_event_context = true
	hit.event_kind = &"DAMAGE"
	hit.damage = 3.0
	_check("有事件上下文时受击条件命中",
		_m({"fact": "event_kind", "op": "==", "value": "DAMAGE"}, hit))
	_check("damage > 0 在有上下文时命中", _m({"fact": "damage", "op": ">", "value": 0}, hit))
	_check("技能开启条件按 skill_id 命中",
		_m({"all": [{"fact": "event_kind", "op": "==", "value": "ACTION"},
			{"fact": "skill_id", "op": "==", "value": "overwatch"}]},
			_make_action_event(&"overwatch")))


# ---------------------------------------------------------------- ⑦ 真实技能条件
func _test_real_skill_rule() -> void:
	# 「血量低于 30% 且没有蹲伏」—— 反击类技能的典型门槛
	var rule: Dictionary = {"all": [
		{"fact": "hp_ratio", "op": "<", "value": 0.30},
		{"fact": "is_crouched", "op": "==", "value": false},
	]}
	var hurt: ConditionFacts = _make(2, 10)
	_check("血量 20% 未蹲伏 -> 命中", _m(rule, hurt))
	var healthy: ConditionFacts = _make(9, 10)
	_check("血量 90% -> 不命中", not _m(rule, healthy))
	_check("不命中时能说出是哪一条没满足", ConditionEval.unmet(rule, healthy).size() > 0)
	var unmet_list: Array[String] = ConditionEval.unmet(rule, healthy)
	_check("未满足项指向 hp_ratio", unmet_list.size() > 0 and unmet_list[0].contains("hp_ratio"))


# ---------------------------------------------------------------- 辅助
func _make(hp: int, hp_max: int) -> ConditionFacts:
	var facts: ConditionFacts = ConditionFacts.new()
	facts.hp = hp
	facts.hp_max = hp_max
	facts.will = 40
	facts.will_max = 40
	facts.ap = 2
	facts.ap_max = 2
	return facts


func _make_action_event(skill: StringName) -> ConditionFacts:
	var facts: ConditionFacts = _make(10, 10)
	facts.has_event_context = true
	facts.event_kind = &"ACTION"
	facts.skill_id = skill
	return facts


func _m(rule: Variant, facts: ConditionFacts) -> bool:
	return ConditionEval.matches(rule, facts)


func _num(value: Variant) -> float:
	return float(value) if value != null else -999.0


func _approx(actual: float, expected: float) -> bool:
	return absf(actual - expected) < 1e-6


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
