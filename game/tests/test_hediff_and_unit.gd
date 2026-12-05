extends SceneTree
## 属性聚合(乘除/三级) + Hediff + 单位状态 headless 自测。
## 运行：godot --headless --path game -s res://tests/test_hediff_and_unit.gd

const Attributes = preload("res://scripts/systems/combat/attribute_set.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0
var _registry: HediffRegistry


func _initialize() -> void:
	print("=== Genshin_Chess 属性乘除 / Hediff / 单位状态自测 ===")
	_registry = HediffRegistry.new()
	_check("Hediff 定义表加载成功", _registry.load_all())
	_test_multiply_modifier()
	_test_level3_numeric()
	_test_unit_from_config()
	_test_hp_cap_drop()
	_test_damage_and_shield()
	_test_downed()
	_test_enemy_death()
	_test_burning_hediff()
	_test_crouch()
	_test_unit_serialization()
	_test_leave_battle_inactive()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 离场（剧本撤场 / 跳过波次撤场）必须是「不活跃」：
## 2026-12-05 真机事故 —— 心控 targets:"*" 把已经撤场的 13 个敌人也算进目标（16 个），
## 因为 is_active() 只看死亡/倒地/撤退，不看 _left_battle。
func _test_leave_battle_inactive() -> void:
	var unit: UnitState = _make_unit(7, UnitState.Side.ENEMY, {"HP": 10, "SPEED": 4})
	_check("刚建出来的单位是活跃的", unit.is_active())
	unit.leave_battle()
	_check("离场后不再是活跃单位", not unit.is_active())
	_check("离场后 is_gone() 为真", unit.is_gone())
	_check("离场不等于死亡（不留尸、不计击杀）", not unit.is_dead())


func _make_unit(p_unit_id: int, p_side: int, level1: Dictionary) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_unit_id, p_side, {"level1": level1})
	return unit


# ---------------------------------------------------------------- 乘除修饰

func _test_multiply_modifier() -> void:
	var a: AttributeSet = Attributes.new()
	a.set_base(Attributes.DEF, 10)

	_expect("基础 10 -> 10", a.get_final(Attributes.DEF), 10.0)

	a.set_modifier("x2", {}, {}, {Attributes.DEF: 2.0})
	_expect("10 ×2 -> 20", a.get_final(Attributes.DEF), 20.0)

	a.set_modifier("x3", {}, {}, {Attributes.DEF: 3.0})
	_expect("10 ×2 ×3 -> 60（连乘）", a.get_final(Attributes.DEF), 60.0)

	a.set_modifier("pct", {}, {Attributes.DEF: 0.5}, {})
	_expect("10 ×6 ×1.5 -> 90", a.get_final(Attributes.DEF), 90.0)

	a.set_modifier("flat", {Attributes.DEF: 5.0}, {}, {})
	_expect("固定 +5 最后加 -> 95（不被乘）", a.get_final(Attributes.DEF), 95.0)

	a.set_modifier("half", {}, {}, {Attributes.DEF: 0.5})
	# 10 ×(2×3×0.5) ×1.5 + 5 = 10×3×1.5+5 = 50，固定项依旧不被乘
	_expect("再 ×0.5 后固定仍不被乘 -> 50", a.get_final(Attributes.DEF), 50.0)

	_expect("连乘因子之积 = 3.0", a.get_multiply_factor(Attributes.DEF), 3.0)


# ---------------------------------------------------------------- 三级属性

func _test_level3_numeric() -> void:
	var a: AttributeSet = Attributes.new()
	a.set_resource("shield_charges", 3)

	_expect("三级数值型 基础 = 3", a.get_base("shield_charges"), 3.0)
	_expect("三级数值型 可聚合 -> 3", a.get_final("shield_charges"), 3.0)

	# 技能给自己叠层：×2
	a.set_modifier("skill_double", {}, {}, {"shield_charges": 2.0})
	_expect("三级 3 ×2 -> 6", a.get_final("shield_charges"), 6.0)

	# 其他角色给 +1 层、再 ÷2
	a.set_modifier("ally_buff", {"shield_charges": 1.0}, {}, {"shield_charges": 0.5})
	# 3 ×(2×0.5) + 1 = 4
	_expect("三级 3 ×1 + 固定1 -> 4", a.get_final("shield_charges"), 4.0)

	# 非数值型三级属性原样存，不参与聚合
	a.set_resource("is_awake", true)
	_check("三级 bool 原值可读", bool(a.get_resource("is_awake")) == true)
	_expect("三级 bool 聚合值为 0", a.get_final("is_awake"), 0.0)


# ---------------------------------------------------------------- 单位初始化

func _test_unit_from_config() -> void:
	var config: Dictionary = ConfigLoader.read_json("res://data/units/layla.json")
	_check("单位配置可读", not config.is_empty())

	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.PLAYER, config)

	# 断言值全部**从配置读**：用户会持续调数值，写死就会天天假红
	var level1: Dictionary = config.get("level1", {})
	var level2: Dictionary = config.get("level2", {})
	_check("HP 上限 = 配置里的 %s" % str(level1.get("HP")),
		unit.get_max_hp() == int(level1.get("HP", -1)))
	_check("初始 HP 充满 = 上限", unit.get_hp() == unit.get_max_hp())
	_check("WILL 初始 = %s" % str(level1.get("WILL")),
		is_equal_approx(unit.get_will(), float(level1.get("WILL", -1.0))))
	_check("MOTIVE = %s" % str(level1.get("MOTIVE")),
		is_equal_approx(unit.attributes.get_final(Attributes.MOTIVE), float(level1.get("MOTIVE", -1.0))))
	_check("SHOOT = %s" % str(level1.get("SHOOT")),
		is_equal_approx(unit.attributes.get_final(Attributes.SHOOT), float(level1.get("SHOOT", -1.0))))
	_check("二级属性 DEF 从配置读入 = %s" % str(level2.get("DEF")),
		is_equal_approx(unit.attributes.get_final(Attributes.DEF), float(level2.get("DEF", -1.0))))
	_check("二级属性 SHIELD 从配置读入 = %s" % str(level2.get("SHIELD")),
		is_equal_approx(unit.attributes.get_final(Attributes.SHIELD), float(level2.get("SHIELD", -1.0))))
	_check("二级属性 DMGMUL 显式写 0", is_equal_approx(unit.attributes.get_final(Attributes.DMGMUL), 0.0))
	_check("二级属性 DMGPLUS 显式写 0", is_equal_approx(unit.attributes.get_final(Attributes.DMGPLUS), 0.0))
	_check("三级属性 shield_skill_cap 读入 = 45", is_equal_approx(unit.attributes.get_final("shield_skill_cap"), 45.0))
	_check("三级布尔资源 is_cryo_awake = false", bool(unit.attributes.get_resource("is_cryo_awake", true)) == false)
	_check("单位初始可行动", unit.is_active())

	_check("装备已从配置读入", unit.main_weapon_id() == "bow_01")
	_check("护具已从配置读入", unit.armor_id() == "armor_light_01")


# ---------------------------------------------------------------- HP 上限下降

func _test_hp_cap_drop() -> void:
	var unit: UnitState = _make_unit(2, UnitState.Side.PLAYER, {"HP": 100, "WILL": 40})
	unit.apply_damage(50.0)
	_check("受伤后 HP = 50", unit.get_hp() == 50)

	# 施加一个把 HP 上限压到 40 的 Hediff（-60 固定）
	var debuff: HediffDefinition = HediffDefinition.from_dict({
		"id": "test_weaken",
		"max_stacks": 1,
		"duration_turns": 3,
		"flat_per_stack": {"HP": -60},
	})
	unit.apply_hediff(debuff)

	_check("HP 上限降到 40", unit.get_max_hp() == 40)
	_check("当前 HP 同步压到 40（P0-2 = a）", unit.get_hp() == 40)


# ---------------------------------------------------------------- 伤害与护盾

func _test_damage_and_shield() -> void:
	var unit: UnitState = _make_unit(3, UnitState.Side.PLAYER, {"HP": 50, "WILL": 40})

	# 无盾
	var r1: UnitState.DamageOutcome = unit.apply_damage(4.0)
	_check("无盾 4 伤 -> HP 46", r1.hp_after == 46 and r1.hp_damage == 4)
	_check("无盾 护盾伤害 0", _eq(r1.shield_damage, 0.0))

	# 有盾
	unit.set_shield(10.0)
	var r2: UnitState.DamageOutcome = unit.apply_damage(4.0)
	_check("盾10 吃4 -> 盾6", _eq(r2.shield_after, 6.0))
	_check("盾10 吃4 -> HP 不变 46", r2.hp_after == 46 and r2.hp_damage == 0)

	# 盾被打穿
	unit.set_shield(3.0)
	var r3: UnitState.DamageOutcome = unit.apply_damage(8.0)
	_check("盾3 吃8 -> 盾破", _eq(r3.shield_after, 0.0))
	_check("盾3 吃8 -> HP 46-5=41", r3.hp_after == 41 and r3.hp_damage == 5)

	# 技能给盾：上限 45，给 60 -> 45
	unit.add_shield_skill_cap(45.0)
	unit.set_shield(0.0)
	_check("技能盾封顶 45", _eq(unit.apply_skill_shield(60.0), 45.0))


# ---------------------------------------------------------------- 倒地

func _test_downed() -> void:
	var unit: UnitState = _make_unit(4, UnitState.Side.PLAYER, {"HP": 10, "WILL": 40})

	var r: UnitState.DamageOutcome = unit.apply_damage(10.0)
	_check("HP 归零 触发倒地", r.became_downed)
	_check("倒地的不是我方死亡", not r.died)
	_check("倒下后 HP = 0", unit.get_hp() == 0)
	_check("倒下后不再 active", not unit.is_active())

	unit.enter_downed(5)
	_check("倒地倒计时 = 5", unit.get_downed_turns_left() == 5)
	_check("倒地者不可被选中（无敌）", not unit.can_be_targeted())

	# 倒地期间完全无敌
	var blocked: UnitState.DamageOutcome = unit.apply_damage(999.0)
	_check("倒地者免疫伤害", blocked.hp_damage == 0 and unit.get_hp() == 0)
	_check("倒地者仍非死亡", not unit.is_dead())

	# 倒计时：4 次未死，第 5 次死亡
	for i: int in 4:
		_check("倒地第 %d 回合未死" % (i + 1), not unit.advance_downed_turn())
	_check("第 5 回合死亡", unit.advance_downed_turn())
	_check("死亡状态正确", unit.is_dead())

	# 协助撤退：离场但不算永久死亡
	var other: UnitState = _make_unit(5, UnitState.Side.PLAYER, {"HP": 10, "WILL": 40})
	other.apply_damage(10.0)
	other.enter_downed(6)
	other.evacuate()
	_check("撤离后不是死亡", not other.is_dead())
	_check("撤离后处于撤离状态", other.is_retreating())
	_check("撤离后不可行动", not other.is_active())


# ---------------------------------------------------------------- 敌人死亡

func _test_enemy_death() -> void:
	var enemy: UnitState = _make_unit(6, UnitState.Side.ENEMY, {"HP": 20, "WILL": 0})

	var r: UnitState.DamageOutcome = enemy.apply_damage(20.0)
	_check("敌人 HP 归零立刻死亡", r.died)
	_check("敌人不会倒地", not r.became_downed)
	_check("敌人 is_dead", enemy.is_dead())


# ---------------------------------------------------------------- 燃烧

func _test_burning_hediff() -> void:
	var burn: HediffDefinition = _registry.get_definition("burning")
	_check("燃烧定义存在", burn != null)
	_check("燃烧 duration = 2", burn.duration_turns == 2)
	_check("燃烧 tick = 2", burn.tick_damage == 2)
	_check("燃烧不可叠层", burn.max_stacks == 1)
	_check("燃烧可被蹲伏清除", burn.cleared_by_crouch)

	var unit: UnitState = _make_unit(7, UnitState.Side.PLAYER, {"HP": 50, "WILL": 40})
	unit.apply_hediff(burn)
	_check("已挂上燃烧", unit.has_hediff("burning"))

	# 第 1 回合：扣 2，剩余 1
	var d1: int = unit.advance_hediff_turns_by_one()
	_check("燃烧第1回合扣 2", d1 == 2)
	_check("燃烧第1回合后 HP 48", unit.get_hp() == 48)
	_check("燃烧仍在", unit.has_hediff("burning"))
	_check("剩余回合 = 1", unit.get_hediff("burning").remaining_turns == 1)

	# 第 2 回合：扣 2，移除
	var d2: int = unit.advance_hediff_turns_by_one()
	_check("燃烧第2回合扣 2", d2 == 2)
	_check("燃烧第2回合后 HP 46", unit.get_hp() == 46)
	_check("燃烧已消失", not unit.has_hediff("burning"))

	# 重复施加只刷新持续时间，不叠层
	unit.apply_hediff(burn)
	var instance: HediffInstance = unit.apply_hediff(burn)
	_check("重复施加不涨层", instance.stacks == 1)
	_check("重复施加刷新持续时间", instance.remaining_turns == 2)

	# 无视护甲与减伤（直接扣血，绕过护盾）
	var tank: UnitState = _make_unit(8, UnitState.Side.PLAYER, {"HP": 50, "WILL": 40, "ARMOR": 100, "SHOOT_DIM": 0.9})
	tank.set_shield(20.0)
	tank.apply_hediff(burn)
	var burned: int = tank.advance_hediff_turns_by_one()
	_check("燃烧无视护甲/减伤/护盾，仍扣 2", burned == 2 and tank.get_hp() == 48)
	_check("燃烧不消耗护盾", _eq(tank.get_shield(), 20.0))

	# 燃烧可以把人烧到倒地
	var frail: UnitState = _make_unit(9, UnitState.Side.PLAYER, {"HP": 2, "WILL": 40})
	frail.apply_hediff(burn)
	frail.advance_hediff_turns_by_one()
	_check("燃烧可致 HP 归零", frail.get_hp() == 0)


# ---------------------------------------------------------------- 蹲伏

func _test_crouch() -> void:
	var crouch: HediffDefinition = _registry.get_definition("crouch_shield")
	_check("蹲伏(持盾)定义存在", crouch != null)

	var unit: UnitState = _make_unit(10, UnitState.Side.PLAYER, {"HP": 50, "WILL": 40, "DEF": 5})
	_check("蹲伏前 DEF = 5", _eq(unit.attributes.get_final(Attributes.DEF), 5.0))

	unit.apply_hediff(crouch)
	_check("蹲伏后 DEF = 45", _eq(unit.attributes.get_final(Attributes.DEF), 45.0))
	_check("is_crouched 由 Hediff 推导", unit.is_crouched())

	# 蹲伏立刻扑灭燃烧
	var burn: HediffDefinition = _registry.get_definition("burning")
	unit.apply_hediff(burn)
	_check("蹲伏前身上有燃烧", unit.has_hediff("burning"))
	var extinguished: Array[String] = unit.clear_hediffs_by_crouch()
	_check("蹲伏扑灭燃烧", extinguished.has("burning") and not unit.has_hediff("burning"))

	# 下一回合开始自动解除
	unit.advance_hediff_turns_by_one()
	_check("蹲伏到期自动解除", not unit.is_crouched())
	_check("解除后 DEF 回落 5", _eq(unit.attributes.get_final(Attributes.DEF), 5.0))

	# 非盾牌蹲伏只有 +10
	var other: HediffDefinition = _registry.get_definition("crouch_other")
	unit.apply_hediff(other)
	_check("普通蹲伏 DEF = 15", _eq(unit.attributes.get_final(Attributes.DEF), 15.0))


# ---------------------------------------------------------------- 单位序列化

func _test_unit_serialization() -> void:
	var unit: UnitState = _make_unit(11, UnitState.Side.PLAYER, {"HP": 80, "WILL": 35, "DEF": 4, "MOTIVE": 125})
	unit.apply_damage(30.0)
	unit.set_shield(12.0)
	unit.add_shield_skill_cap(45.0)
	unit.apply_hediff(_registry.get_definition("burning"))
	unit.set_on_overwatch(true)
	unit.set_ap(1)

	var text: String = JSON.stringify(unit.to_dict())
	var parsed: Dictionary = JSON.parse_string(text) as Dictionary

	var loaded: UnitState = UnitState.new()
	var lookup: Callable = func(id: String) -> HediffDefinition: return _registry.get_definition(id)
	_check("单位存档可载入", loaded.load_from_dict(parsed, lookup))
	_check("HP 一致", loaded.get_hp() == unit.get_hp())
	_check("护盾一致", _eq(loaded.get_shield(), 12.0))
	_check("AP 一致", loaded.get_ap() == 1)
	_check("WILL 一致", _eq(loaded.get_will(), 35.0))
	_check("监视状态一致", loaded.is_on_overwatch())
	_check("Hediff 一致", loaded.has_hediff("burning"))
	_check("Hediff 剩余回合一致",
		loaded.get_hediff("burning").remaining_turns == unit.get_hediff("burning").remaining_turns)
	_check("Hediff 修饰已恢复",
		_eq(loaded.attributes.get_final(Attributes.DEF), 4.0))
	_check("技能盾上限已恢复", _eq(loaded.apply_skill_shield(60.0), 45.0))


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
