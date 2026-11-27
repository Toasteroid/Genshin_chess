extends SceneTree
## 属性聚合 + 确定性 RNG headless 自测。
## 运行：godot --headless --path game -s res://tests/test_attributes_and_rng.gd

const Attributes = preload("res://scripts/systems/combat/attribute_set.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess 属性聚合 / 随机流自测 ===")
	_test_three_levels()
	_test_aggregation_order()
	_test_source_lifecycle()
	_test_attribute_serialization()
	_test_rng_determinism()
	_test_rng_save_restore()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 三层属性

func _test_three_levels() -> void:
	var attrs: AttributeSet = Attributes.new()

	# 一级
	attrs.set_base(Attributes.HP, 100)
	attrs.set_base(Attributes.SPEED, 6)
	attrs.set_base(Attributes.MOTIVE, 120)

	# 二级
	attrs.set_base(Attributes.DEF, 20)
	attrs.set_base(Attributes.ARMOR, 4)

	# 三级：角色私有资源，走独立命名空间，不参与数值聚合
	attrs.set_resource("layla_shield_charges", 3)
	attrs.set_resource("is_enraged", true)

	_expect("一级 HP 基础 = 100", attrs.get_base(Attributes.HP), 100.0)
	_expect("二级 DEF 基础 = 20", attrs.get_base(Attributes.DEF), 20.0)

	_check("三级 资源 int 可存取", int(attrs.get_resource("layla_shield_charges")) == 3)
	_check("三级 资源 bool 可存取", bool(attrs.get_resource("is_enraged")) == true)
	_check("三级 资源 未定义返回默认值", attrs.get_resource("nope", -1) == -1)
	_check("三级 资源 存在性判定", attrs.has_resource("layla_shield_charges"))

	# 三级属性：数值型参与聚合，非数值型原样存、聚合值为 0
	attrs.set_base("layla_shield_charges", 99)
	_check("set_base 会覆盖三级槽位（Variant 原样存）",
		float(attrs.get_resource("layla_shield_charges")) == 99.0)
	_expect("数值型三级属性作为基础值参与聚合", attrs.get_base("layla_shield_charges"), 99.0)

	attrs.set_resource("is_enraged", true)
	_expect("非数值型三级属性聚合值为 0", attrs.get_final("is_enraged"), 0.0)


# ---------------------------------------------------------------- 聚合顺序

func _test_aggregation_order() -> void:
	var attrs: AttributeSet = Attributes.new()
	attrs.set_base(Attributes.DEF, 20)

	# 无修正
	_expect("基础 20 -> 20", attrs.get_final(Attributes.DEF), 20.0)

	# 固定加算
	attrs.set_modifier("armor_gear", {Attributes.DEF: 10.0}, {})
	_expect("20 + 固定10 -> 30", attrs.get_final(Attributes.DEF), 30.0)

	# 百分比与固定同时存在：固定不被乘法放大
	attrs.set_modifier("buff_pct", {}, {Attributes.DEF: 0.5})
	_expect("20 ×(1+50%) + 固定10 -> 40", attrs.get_final(Attributes.DEF), 40.0)

	# 多个来源的百分比彼此加算（不是连乘）
	attrs.set_modifier("buff_pct2", {}, {Attributes.DEF: 0.5})
	_expect("20 ×(1+50%+50%) + 10 -> 50", attrs.get_final(Attributes.DEF), 50.0)

	# 固定减算同样最后算
	attrs.set_modifier("debuff_flat", {Attributes.DEF: -5.0}, {})
	_expect("20 ×2.0 + (10-5) -> 45", attrs.get_final(Attributes.DEF), 45.0)

	# 整数属性向下取整
	var attrs2: AttributeSet = Attributes.new()
	attrs2.set_base(Attributes.HP, 100)
	attrs2.set_modifier("vitality", {Attributes.HP: 7.0}, {Attributes.HP: 0.15})
	# 100 × 1.15 + 7 = 122
	_expect("HP 100 ×1.15 + 7 -> 122", attrs2.get_final(Attributes.HP), 122.0)
	_check("HP int 取整 = 122", attrs2.get_final_int(Attributes.HP) == 122)

	var attrs3: AttributeSet = Attributes.new()
	attrs3.set_base(Attributes.HP, 33)
	attrs3.set_modifier("x", {}, {Attributes.HP: 0.5})
	# 33 × 1.5 = 49.5 -> floor 49
	_check("HP 49.5 向下取整 = 49", attrs3.get_final_int(Attributes.HP) == 49)

	# DMGMUL / DMGPLUS 与 damage.gd 的同一规则
	var attrs4: AttributeSet = Attributes.new()
	attrs4.set_base(Attributes.DMGPLUS, 3)
	attrs4.set_modifier("weapon", {}, {Attributes.DMGPLUS: 1.0})
	_expect("DMGPLUS 3 ×2 +0 -> 6", attrs4.get_final(Attributes.DMGPLUS), 6.0)

	# 调试用的分解值
	_expect("百分比之和 = 1.0", attrs.get_percent_sum(Attributes.DEF), 1.0)
	_expect("固定之和 = 5.0", attrs.get_flat_sum(Attributes.DEF), 5.0)


# ---------------------------------------------------------------- 修正来源生命周期

func _test_source_lifecycle() -> void:
	var attrs: AttributeSet = Attributes.new()
	attrs.set_base(Attributes.ARMOR, 10)

	attrs.set_modifier("hediff_crouch", {Attributes.ARMOR: 40.0}, {})
	_expect("蹲伏 +40 固定 -> 50", attrs.get_final(Attributes.ARMOR), 50.0)
	_check("来源已登记", attrs.has_modifier("hediff_crouch"))

	# 同 ID 覆盖（Hediff 刷新持续时间、不叠层）
	attrs.set_modifier("hediff_crouch", {Attributes.ARMOR: 40.0}, {})
	_expect("同 ID 覆盖不叠加 -> 50", attrs.get_final(Attributes.ARMOR), 50.0)

	# 过期整份移除并重算
	attrs.remove_modifier("hediff_crouch")
	_expect("移除后回落到 10", attrs.get_final(Attributes.ARMOR), 10.0)
	_check("来源已移除", not attrs.has_modifier("hediff_crouch"))

	# 多来源独立
	attrs.set_modifier("a", {Attributes.ARMOR: 5.0}, {})
	attrs.set_modifier("b", {}, {Attributes.ARMOR: 0.2})
	# 10 × 1.2 + 5 = 17
	_expect("a+b 同时生效 -> 17", attrs.get_final(Attributes.ARMOR), 17.0)
	attrs.clear_modifiers()
	_expect("全部清空 -> 10", attrs.get_final(Attributes.ARMOR), 10.0)


# ---------------------------------------------------------------- 属性序列化

func _test_attribute_serialization() -> void:
	var attrs: AttributeSet = Attributes.new()
	attrs.set_base(Attributes.HP, 95)
	attrs.set_base(Attributes.DEF, 12)
	attrs.set_base(Attributes.MOTIVE, 140)
	attrs.set_resource("charges", 3)
	attrs.set_resource("flag", true)
	attrs.set_modifier("gear", {Attributes.DEF: 8.0}, {Attributes.HP: 0.1})

	var text: String = JSON.stringify(attrs.to_dict())
	var parsed: Dictionary = JSON.parse_string(text) as Dictionary

	var loaded: AttributeSet = Attributes.new()
	_check("属性存档可载入", loaded.load_from_dict(parsed))
	_expect("HP 基础一致", loaded.get_base(Attributes.HP), 95.0)
	_expect("DEF 基础一致", loaded.get_base(Attributes.DEF), 12.0)
	_expect("MOTIVE 基础一致", loaded.get_base(Attributes.MOTIVE), 140.0)
	_check("三级 int 一致", int(loaded.get_resource("charges")) == 3)
	_check("三级 bool 一致", bool(loaded.get_resource("flag")) == true)
	_check("来源一致", loaded.has_modifier("gear"))
	# 95 × 1.1 = 104.5；DEF 12 + 8 = 20
	_expect("载入后 HP 聚合一致", loaded.get_final(Attributes.HP), 104.5)
	_expect("载入后 DEF 聚合一致", loaded.get_final(Attributes.DEF), 20.0)


# ---------------------------------------------------------------- RNG 确定性

func _test_rng_determinism() -> void:
	var a: DeterministicRng = Rng.new(12345)
	var b: DeterministicRng = Rng.new(12345)
	var c: DeterministicRng = Rng.new(99999)

	var seq_a: Array[float] = []
	var seq_b: Array[float] = []
	var seq_c: Array[float] = []
	for i: int in 10:
		seq_a.append(a.roll_float())
		seq_b.append(b.roll_float())
		seq_c.append(c.roll_float())

	_check("同种子产生完全相同的序列", seq_a == seq_b)
	_check("不同种子产生不同的序列", seq_a != seq_c)

	# 重设种子可以复现
	a.set_seed(12345)
	var seq_again: Array[float] = []
	for i: int in 10:
		seq_again.append(a.roll_float())
	_check("重设种子后序列可复现", seq_again == seq_a)

	# 必中 / 必不中不消耗随机数（避免后续序列错位）
	var r: DeterministicRng = Rng.new(777)
	var first: float = r.roll_float()
	r.set_seed(777)
	_check("必中判定返回 true", r.roll_chance(1.5))
	_check("必不中判定返回 false", not r.roll_chance(-0.1))
	var after_trivial: float = r.roll_float()
	_expect("必中/必不中不推进序列", after_trivial, first)

	# 概率判定的统计合理性（1000 次 30%）
	var p: DeterministicRng = Rng.new(2024)
	var hits: int = 0
	for i: int in 1000:
		if p.roll_chance(0.3):
			hits += 1
	_check("30%% 概率下 1000 次命中数在 240~360 之间（实测 %d）" % hits, hits >= 240 and hits <= 360)

	# 整数区间闭区间
	var q: DeterministicRng = Rng.new(88)
	var in_range: bool = true
	for i: int in 200:
		var v: int = q.roll_int(4, 8)
		if v < 4 or v > 8:
			in_range = false
	_check("roll_int(4,8) 始终落在闭区间", in_range)


# ---------------------------------------------------------------- RNG 存档

func _test_rng_save_restore() -> void:
	var rng_a: DeterministicRng = Rng.new(31337)
	for i: int in 5:
		rng_a.roll_float()

	# 存档点
	var snapshot: Dictionary = rng_a.to_dict()
	var next_expected: float = rng_a.roll_float()

	# 读档回到同一点
	var rng_b: DeterministicRng = Rng.new(0)
	_check("RNG 存档可载入", rng_b.load_from_dict(snapshot))
	var next_actual: float = rng_b.roll_float()
	_expect("读档后下一次投骰完全相同（不能裸 SL）", next_actual, next_expected)

	# 读档后先做别的动作 -> 序列被推进 -> 结果不同（允许这种 SL）
	var rng_c: DeterministicRng = Rng.new(0)
	rng_c.load_from_dict(snapshot)
	rng_c.roll_float()
	rng_c.roll_float()
	var shifted: float = rng_c.roll_float()
	_check("先做别的动作会让结果改变（战术性 SL 成立）", absf(shifted - next_expected) > EPS)

	# 过 JSON 往返仍然一致
	var text: String = JSON.stringify(snapshot)
	var parsed: Dictionary = JSON.parse_string(text) as Dictionary
	var rng_d: DeterministicRng = Rng.new(0)
	rng_d.load_from_dict(parsed)
	_expect("JSON 往返后仍可复现", rng_d.roll_float(), next_expected)


# ---------------------------------------------------------------- 断言工具

func _eq(actual: float, expected: float) -> bool:
	return absf(actual - expected) < EPS


func _expect(label: String, actual: float, expected: float) -> void:
	_checks += 1
	if _eq(actual, expected):
		print("  OK   %-46s = %.4f" % [label, actual])
	else:
		_failures += 1
		print("  FAIL %-46s = %.4f  (期望 %.4f)" % [label, actual, expected])


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
