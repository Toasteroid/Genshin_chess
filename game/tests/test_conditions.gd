extends SceneTree
## 条件语言（ConditionFacts / ConditionContext / ConditionRule / ConditionEval）的验收。
##
## 覆盖五件事：
##   ① 词表自洽：单位事实 21 项 + 事件事实 5 项，每一项都取得到值
##   ② 5 个原语：比较 / 存在 / all / any / not
##   ③ 四条判定口径：配置写错≠命中、槽位缺失≠命中、事实缺失≠命中、类型不匹配≠命中
##   ④ **跨单位**：target 指向 source / target（「某角色技能开启时」「敌人的血量低于 X」）
##   ⑤ 一条真实技能条件（HP ≤ 30% 且未蹲伏）及其「哪一条没满足」的文案

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 条件语言（facts / context / rule / eval） ===")
	_test_vocabulary()
	_test_compare()
	_test_derived()
	_test_exists_and_logic()
	_test_invalid_config()
	_test_event_context()
	_test_cross_unit()
	_test_real_skill_rule()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 词表
func _test_vocabulary() -> void:
	var context: ConditionContext = _ctx(_unit(10, 20), null, null)
	var unit_ok: bool = true
	for fact: StringName in ConditionFacts.VOCABULARY:
		if context.self_facts.value_of(fact) == null:
			unit_ok = false
			_check("单位事实 %s 取得到值" % fact, false)
	_check("单位事实 %d 项全部取得到值" % ConditionFacts.VOCABULARY.size(), unit_ok)
	_check("单位事实里没有事件类 fact（分层不串味）",
		not ConditionFacts.VOCABULARY.has(&"event_kind"))

	var event_context: ConditionContext = _ctx(_unit(5, 10), null, null)
	event_context.has_event_context = true
	event_context.event_kind = &"DAMAGE"
	event_context.damage = 4.0
	event_context.skill_id = &"bandage_aid"
	var event_ok: bool = true
	for fact: StringName in ConditionContext.EVENT_VOCABULARY:
		if event_context.event_value_of(fact) == null:
			event_ok = false
			_check("事件事实 %s 取得到值" % fact, false)
	_check("事件事实 %d 项全部取得到值" % ConditionContext.EVENT_VOCABULARY.size(), event_ok)
	_check("未知 fact 不在任一词表里", not ConditionContext.is_known_fact(&"mood"))
	_check("target 只有 self/source/target 三个槽位", ConditionContext.TARGETS.size() == 3)


# ---------------------------------------------------------------- ② 比较
func _test_compare() -> void:
	var context: ConditionContext = _ctx(_unit(10, 20), null, null)
	_check("hp == 10 命中", _m({"fact": "hp", "op": "==", "value": 10}, context))
	_check("hp != 11 命中", _m({"fact": "hp", "op": "!=", "value": 11}, context))
	_check("hp < 11 命中", _m({"fact": "hp", "op": "<", "value": 11}, context))
	_check("hp <= 10 命中（边界）", _m({"fact": "hp", "op": "<=", "value": 10}, context))
	_check("hp > 10 不命中", not _m({"fact": "hp", "op": ">", "value": 10}, context))
	_check("hp >= 11 不命中", not _m({"fact": "hp", "op": ">=", "value": 11}, context))

	var downed: ConditionFacts = _unit(10, 20)
	downed.is_downed = true
	var downed_context: ConditionContext = _ctx(downed, null, null)
	_check("布尔 is_downed == true 命中",
		_m({"fact": "is_downed", "op": "==", "value": true}, downed_context))
	_check("布尔 is_downed != true 不命中",
		not _m({"fact": "is_downed", "op": "!=", "value": true}, downed_context))
	_check("布尔拿去做大小比较 -> 不命中（不误触发）",
		not _m({"fact": "is_downed", "op": ">", "value": 0}, downed_context))


# ---------------------------------------------------------------- ③ 派生值
func _test_derived() -> void:
	var context: ConditionContext = _ctx(_unit(3, 10), null, null)
	_check("hp_ratio = 0.3", _approx(_num(context.self_facts.value_of(&"hp_ratio")), 0.3))
	_check("hp_ratio <= 0.30 命中（边界）",
		_m({"fact": "hp_ratio", "op": "<=", "value": 0.30}, context))
	_check("hp_missing = 7", _num(context.self_facts.value_of(&"hp_missing")) == 7.0)
	var zero: ConditionContext = _ctx(_unit(0, 0), null, null)
	_check("hp_max = 0 时 hp_ratio = 0（不产生 NaN）",
		_approx(_num(zero.self_facts.value_of(&"hp_ratio")), 0.0))
	var over: ConditionContext = _ctx(_unit(30, 20), null, null)
	_check("hp 超过上限时 hp_ratio clamp 到 1",
		_approx(_num(over.self_facts.value_of(&"hp_ratio")), 1.0))


# ---------------------------------------------------------------- ④ 存在 + 逻辑组合
func _test_exists_and_logic() -> void:
	var facts: ConditionFacts = _unit(3, 10)
	facts.hediffs = PackedStringArray(["burning"])
	var context: ConditionContext = _ctx(facts, null, null)
	_check("hediff burning 存在", _m({"hediff": "burning"}, context))
	_check("hediff bleeding 不存在", not _m({"hediff": "bleeding"}, context))

	var low_hp: Dictionary = {"fact": "hp_ratio", "op": "<=", "value": 0.3}
	var not_crouched: Dictionary = {"fact": "is_crouched", "op": "==", "value": false}
	_check("all 两条都成立 -> 命中", _m({"all": [low_hp, not_crouched]}, context))
	facts.is_crouched = true
	_check("all 有一条不成立 -> 不命中", not _m({"all": [low_hp, not_crouched]}, context))
	_check("any 有一条成立 -> 命中", _m({"any": [low_hp, {"hediff": "burning"}]}, context))
	_check("not(未蹲伏) 在蹲伏时命中", _m({"not": not_crouched}, context))
	facts.is_crouched = false
	_check("not(未蹲伏) 在未蹲伏时不命中", not _m({"not": not_crouched}, context))
	_check("嵌套 all{any, not} -> 命中",
		_m({"all": [{"any": [{"hediff": "burning"}, {"hediff": "bleeding"}]},
			{"not": {"fact": "is_downed", "op": "==", "value": true}}]}, context))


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
	_check("未知 target 非法", not ConditionRule.validate(
		{"fact": "hp", "target": "enemy", "op": "==", "value": 1}).is_empty())
	_check("事件类 fact 不接受 target（校验期报错，不是行为不明）", not ConditionRule.validate(
		{"fact": "event_kind", "target": "source", "op": "==", "value": "ACTION"}).is_empty())
	_check("hediff 条件不接受 target", not ConditionRule.validate(
		{"hediff": "burning", "target": "target"}).is_empty())
	_check("非法条件求值一律 false（不静默放行）",
		not _m({"fact": "mood", "op": "==", "value": 1}, _ctx(_unit(1, 1), null, null)))
	_check("describe 可读", ConditionRule.describe(
		{"all": [{"fact": "hp_ratio", "op": "<=", "value": 0.3}]}) == "all(hp_ratio <= 0.3)")
	_check("describe 会标出 target", ConditionRule.describe(
		{"fact": "hp_ratio", "target": "target", "op": "<=", "value": 0.3}) == "[target].hp_ratio <= 0.3")


# ---------------------------------------------------------------- ⑥ 事件上下文
func _test_event_context() -> void:
	var no_event: ConditionContext = _ctx(_unit(5, 10), null, null)
	_check("没有事件上下文时 event_kind 取不到值", no_event.event_value_of(&"event_kind") == null)
	_check("受击条件在按钮判定里不命中（关键：不误触发）",
		not _m({"fact": "event_kind", "op": "==", "value": "DAMAGE"}, no_event))
	_check("damage > 0 在无上下文时不命中",
		not _m({"fact": "damage", "op": ">", "value": 0}, no_event))

	var hit: ConditionContext = _ctx(_unit(5, 10), null, null)
	hit.has_event_context = true
	hit.event_kind = &"DAMAGE"
	hit.damage = 3.0
	_check("有事件上下文时受击条件命中",
		_m({"fact": "event_kind", "op": "==", "value": "DAMAGE"}, hit))
	_check("damage > 0 在有上下文时命中", _m({"fact": "damage", "op": ">", "value": 0}, hit))


# ---------------------------------------------------------------- ⑦ 跨单位
func _test_cross_unit() -> void:
	# self = 拥有技能的人；target = 被瞄准的敌人
	var me: ConditionFacts = _unit(10, 10)
	var enemy: ConditionFacts = _unit(2, 10)
	var context: ConditionContext = _ctx(me, null, enemy)

	_check("默认槽位是 self（不写 target 看自己）",
		_m({"fact": "hp_ratio", "op": ">", "value": 0.9}, context))
	_check("同样的规则指向 target 就看不命中", not _m(
		{"fact": "hp_ratio", "target": "target", "op": ">", "value": 0.9}, context))
	_check("敌人的血量低于 30% -> 命中（跨单位）",
		_m({"fact": "hp_ratio", "target": "target", "op": "<=", "value": 0.3}, context))

	# 「某角色技能开启时」：施动者 = source
	var caster: ConditionFacts = _unit(8, 8)
	caster.on_overwatch = true
	var skill_context: ConditionContext = _ctx(me, caster, enemy)
	skill_context.has_event_context = true
	skill_context.event_kind = &"ACTION"
	skill_context.skill_id = &"overwatch"
	var skill_rule: Dictionary = {"all": [
		{"fact": "event_kind", "op": "==", "value": "ACTION"},
		{"fact": "skill_id", "op": "==", "value": "overwatch"},
		{"fact": "on_overwatch", "target": "source", "op": "==", "value": true},
	]}
	_check("拥有技能的人开了监视 -> 命中", _m(skill_rule, skill_context))

	var other_context: ConditionContext = _ctx(me, _unit(8, 8), enemy)
	other_context.has_event_context = true
	other_context.event_kind = &"ACTION"
	other_context.skill_id = &"overwatch"
	_check("同一个事件但施动者没在监视 -> 不命中", not _m(skill_rule, other_context))

	_check("槽位缺失 != 命中（没有 source 就判 false）",
		not _m({"fact": "is_active", "target": "source", "op": "==", "value": true}, context))
	_check("is_ally 是相对 self 的标记", _m(
		{"fact": "is_ally", "target": "target", "op": "==", "value": false},
		_ctx(me, null, _unit(1, 1))))

	var only_self: ConditionContext = ConditionContext.single(me)
	_check("single() 只有 self 槽位", only_self.has_target(&"self") and not only_self.has_target(&"target"))
	_check("single() 上引用 target 槽位 -> 不命中",
		not _m({"fact": "hp_ratio", "target": "target", "op": "<", "value": 1.0}, only_self))
	_check("describe 能看出三个槽位",
		ConditionContext.single(me).describe().contains("source=<缺失>"))


# ---------------------------------------------------------------- ⑧ 真实技能条件
func _test_real_skill_rule() -> void:
	# 「血量低于 30% 且没有蹲伏」—— 反击类技能的典型门槛
	var rule: Dictionary = {"all": [
		{"fact": "hp_ratio", "op": "<", "value": 0.30},
		{"fact": "is_crouched", "op": "==", "value": false},
	]}
	var hurt: ConditionContext = _ctx(_unit(2, 10), null, null)
	_check("血量 20% 未蹲伏 -> 命中", _m(rule, hurt))
	var healthy: ConditionContext = _ctx(_unit(9, 10), null, null)
	_check("血量 90% -> 不命中", not _m(rule, healthy))
	var unmet_list: Array[String] = ConditionEval.unmet(rule, healthy)
	_check("不命中时能说出是哪一条没满足", unmet_list.size() > 0)
	_check("未满足项指向 hp_ratio", unmet_list.size() > 0 and unmet_list[0].contains("hp_ratio"))


# ---------------------------------------------------------------- 辅助
func _unit(hp: int, hp_max: int) -> ConditionFacts:
	var facts: ConditionFacts = ConditionFacts.new()
	facts.hp = hp
	facts.hp_max = hp_max
	facts.will = 40
	facts.will_max = 40
	facts.ap = 2
	facts.ap_max = 2
	return facts


func _ctx(self_f: ConditionFacts, source_f: ConditionFacts, target_f: ConditionFacts) -> ConditionContext:
	var context: ConditionContext = ConditionContext.new()
	context.self_facts = self_f
	context.source_facts = source_f
	context.target_facts = target_f
	return context


func _m(rule: Variant, context: ConditionContext) -> bool:
	return ConditionEval.matches(rule, context)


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
