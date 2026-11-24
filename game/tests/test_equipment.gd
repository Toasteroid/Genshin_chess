extends SceneTree
## T-109（装备与护具加成）+ T-108（绷带）的验收。
##
## 覆盖：
##   ① 装备表加载（护具 / 特殊装备两类）
##   ② 护具折算进 AttributeSet：以「来源」为单位登记（A-09），数值来自数据
##   ③ 特殊装备授予技能：场次次数记在 UnitState 上
##   ④ 技能栏条目与可用性：满血拒绝 / 用完变灰「技能已耗尽：不可用」
##   ⑤ HealAction：+2HP 夹上限、耗 1 AP 不结束回合、消耗次数、事件、拒绝不产生副作用
##   ⑥ 次数与装备进存档（to_dict / load_from_dict 往返）

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const HealAction = preload("res://scripts/core/heal_action.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== T-109 装备 + T-108 绷带 ===")
	_balance = CombatBalance.load_from()
	_test_registry()
	_test_armor_fold()
	_test_gear_grant()
	_test_skill_catalog()
	_test_heal_action()
	_test_every_unit_has_bandage()
	_test_serialization()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 装备表
func _test_registry() -> void:
	var registry: EquipmentRegistry = EquipmentRegistry.new()
	_check("装备表加载无错：%s" % str(registry.errors), registry.load_all())
	var armor: EquipmentDefinition = registry.definition("armor_light_01")
	_check("护具定义存在且 slot=armor", armor != null and armor.is_armor())
	_check("护具数值来自数据（DEF +10%）",
		armor != null and is_equal_approx(float(armor.percent.get("DEF", 0.0)), 0.10))
	var gear: EquipmentDefinition = registry.definition("bandage")
	_check("特殊装备定义存在且 slot=gear", gear != null and gear.is_gear())
	_check("绷带授予 bandage_aid",
		str(gear.grants.get("skill", "")) == "bandage_aid" and str(gear.grants.get("kind", "")) == "heal")
	_check("绷带 +2HP / 一场一次 / 1 AP / 不结束回合",
		int(gear.grants.get("amount", 0)) == 2 \
		and int(gear.grants.get("uses_per_battle", 0)) == 1 \
		and int(gear.grants.get("ap_cost", 9)) == 1 \
		and not bool(gear.grants.get("ends_turn", true)))
	_check("图标指向 bandage_aid.png",
		str(gear.grants.get("icon", "")).ends_with("bandage_aid.png"))
	_check("未定义装备返回空修正", registry.armor_modifiers("nope").is_empty())


# ---------------------------------------------------------------- ② 护具折算
func _test_armor_fold() -> void:
	var ctx: Dictionary = _scenario()
	var scenario: BattleScenario = ctx["scenario"] as BattleScenario
	_check("场景装配无错：%s" % str(scenario.errors), scenario.errors.is_empty())
	var layla: UnitState = _unit_by_config(scenario, "layla")
	_check("找到装备了轻甲与绷带的角色", layla != null)
	if layla == null:
		return
	var base_def: float = layla.attributes.get_base("DEF")
	var final_def: float = layla.attributes.get_final("DEF")
	_check("护具的 DEF +10% 折进最终值（%s -> %s）" % [str(base_def), str(final_def)],
		is_equal_approx(final_def, base_def * 1.10))
	_check("修正以「来源」为单位登记（equip:armor_light_01）",
		layla.attributes.has_modifier("equip:armor_light_01"))


# ---------------------------------------------------------------- ③ 授予技能
func _test_gear_grant() -> void:
	var ctx: Dictionary = _scenario()
	var scenario: BattleScenario = ctx["scenario"] as BattleScenario
	var layla: UnitState = _unit_by_config(scenario, "layla")
	if layla == null:
		_check("找到角色", false)
		return
	_check("单位身上有授予记录", layla.skill_grants().has(&"bandage_aid"))
	_check("一场一次（剩余 %d）" % layla.skill_uses_left(&"bandage_aid"),
		layla.skill_uses_left(&"bandage_aid") == 1)
	_check("没被授予的技能返回 -1（不限）", layla.skill_uses_left(&"nope") == -1)
	# 反例改成「没被授予的单位」：现在**所有角色都配了绷带**（用户 2026-11-24 要求），
	# 所以负例只能用没有授予记录的裸单位来验证。
	var bare: UnitState = _unit(99, UnitState.Side.PLAYER, 40)
	_check("没有授予记录的单位没有这个技能", not bare.skill_grants().has(&"bandage_aid"))


# ---------------------------------------------------------------- ④ 技能栏
func _test_skill_catalog() -> void:
	var ctx: Dictionary = _scenario()
	var scenario: BattleScenario = ctx["scenario"] as BattleScenario
	var layla: UnitState = _unit_by_config(scenario, "layla")
	if layla == null:
		_check("找到角色", false)
		return
	var registry: EquipmentRegistry = scenario.equipment_registry()
	_check("场景暴露了装备注册表", registry != null)
	var entries: Array[SkillCatalog.Entry] = SkillCatalog.granted_entries(layla, registry)
	_check("技能栏多出一条授予技能（实际 %d）" % entries.size(), entries.size() == 1)
	if entries.is_empty():
		return
	var entry: SkillCatalog.Entry = entries[0]
	_check("条目 id = bandage_aid", entry.id == &"bandage_aid")
	_check("条目名字是「使用绷带」（%s）" % entry.label, entry.label == "使用绷带")
	_check("条目次数 1/1", entry.uses_max == 1 and entry.uses_left == 1)
	
	layla.begin_turn(2)   # 模拟它的回合开始（技能栏的可用性会检查 AP）
	var full: Dictionary = SkillCatalog.availability_of(entry, layla, null, null)
	_check("满血时不可用", not bool(full.enabled))
	_check("满血时说明原因（%s）" % full.reason, String(full.reason).contains("血量已满"))
	layla.apply_damage(3.0)
	var hurt: Dictionary = SkillCatalog.availability_of(entry, layla, null, null)
	_check("掉血后可用", bool(hurt.enabled))
	layla.consume_skill_use(&"bandage_aid")
	var used: Dictionary = SkillCatalog.availability_of(entry, layla, null, null)
	_check("用完后不可用", not bool(used.enabled))
	_check("用完的文案是「技能已耗尽：不可用」（%s）" % used.reason,
		String(used.reason) == "技能已耗尽：不可用")


# ---------------------------------------------------------------- ⑤ 治疗行动
func _test_heal_action() -> void:
	var unit: UnitState = _unit(51, UnitState.Side.PLAYER, 40)
	var grant: Dictionary = {"amount": 2, "uses_per_battle": 1, "ap_cost": 1, "ends_turn": false}
	unit.grant_skill(&"bandage_aid", grant)
	unit.apply_damage(5.0)
	var hp_before: int = unit.get_hp()
	var events: Array = []
	var action: HealAction = HealAction.new(
		unit, unit, 2, &"bandage_aid", ApEconomy.fixed_cost(1, false), events)
	_check("治疗前没有拒绝原因", action.reject_reason().is_empty())
	action.step()
	_check("回了 2 点血（%d -> %d）" % [hp_before, unit.get_hp()], unit.get_hp() == hp_before + 2)
	_check("消耗了 1 AP（剩 %d）" % unit.get_ap(), unit.get_ap() == 1)
	_check("不结束回合（cost.ends_turn = false）", not action.cost.ends_turn)
	_check("次数用掉了（剩 %d）" % unit.skill_uses_left(&"bandage_aid"),
		unit.skill_uses_left(&"bandage_aid") == 0)
	_check("发了治疗事件", _has_event(events, BattleEvent.Kind.HEALED))
	
	# 用完再点：拒绝，且**不产生副作用**
	var hp_after: int = unit.get_hp()
	var events2: Array = []
	var again: HealAction = HealAction.new(
		unit, unit, 2, &"bandage_aid", ApEconomy.fixed_cost(1, false), events2)
	_check("用完后的拒绝原因是 no_uses_left（%s）" % again.reject_reason(),
		again.reject_reason() == "no_uses_left")
	again.step()
	_check("被拒绝时血量不变", unit.get_hp() == hp_after)
	_check("被拒绝时不扣 AP", unit.get_ap() == 1)
	_check("被拒绝时也发了 rejected 事件", _has_event_text(events2, "rejected:no_uses_left"))
	
	# 满血 -> 拒绝
	var full_unit: UnitState = _unit(52, UnitState.Side.PLAYER, 40)
	full_unit.grant_skill(&"bandage_aid", grant)
	var full_action: HealAction = HealAction.new(
		full_unit, full_unit, 2, &"bandage_aid", ApEconomy.fixed_cost(1, false), [])
	_check("满血时拒绝", full_action.reject_reason() == "target_full_hp")
	
	# 倒地队友不能被治疗（R-15：倒地只能撤）
	var downed: UnitState = _unit(53, UnitState.Side.PLAYER, 40)
	downed.enter_downed(3)
	var downed_action: HealAction = HealAction.new(
		unit, downed, 2, &"bandage_aid", ApEconomy.fixed_cost(1, false), [])
	_check("倒地目标被拒绝（%s）" % downed_action.reject_reason(),
		downed_action.reject_reason() == "target_inactive")
	
	# 治疗量不会超过上限
	var near_full: UnitState = _unit(54, UnitState.Side.PLAYER, 40)
	near_full.grant_skill(&"bandage_aid", grant)
	near_full.apply_damage(1.0)
	var clamp_action: HealAction = HealAction.new(
		near_full, near_full, 5, &"bandage_aid", ApEconomy.fixed_cost(1, false), [])
	clamp_action.step()
	_check("治疗被夹在 HP 上限（%d/%d）" % [near_full.get_hp(), near_full.get_max_hp()],
		near_full.get_hp() == near_full.get_max_hp())


# ---------------------------------------------------------------- ⑥ 存档
func _test_serialization() -> void:
	var unit: UnitState = _unit(61, UnitState.Side.PLAYER, 40)
	unit.assign_equipment("bow_01", "", "armor_light_01", "bandage")
	unit.grant_skill(&"bandage_aid", {"amount": 2, "uses_per_battle": 1, "ap_cost": 1})
	unit.consume_skill_use(&"bandage_aid")
	var data: Dictionary = unit.to_dict()
	_check("gear 写进存档", str(data.get("gear", "")) == "bandage")
	var restored: UnitState = _unit(61, UnitState.Side.PLAYER, 40)
	var ok: bool = restored.load_from_dict(data, func(_id: String) -> HediffDefinition: return null)
	_check("存档读回成功", ok)
	_check("读回后次数仍是 0（已用完）", restored.skill_uses_left(&"bandage_aid") == 0)


# ---------------------------------------------------------------- 辅助
func _scenario() -> Dictionary:
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(
		"res://data/battles/skirmish_3v3.json", _balance, weapons)
	return {"scenario": scenario}


func _unit_by_config(scenario: BattleScenario, config_name: String) -> UnitState:
	for unit: UnitState in scenario.units:
		if scenario.name_of(unit.unit_id).to_lower() == config_name:
			return unit
	return null


func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.9, "STRIKE": 0.5, "SPEED": 4},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _has_event(events: Array, kind: int) -> bool:
	for event: BattleEvent in events:
		if event.kind == kind:
			return true
	return false


func _has_event_text(events: Array, text: String) -> bool:
	for event: BattleEvent in events:
		if event.text == text:
			return true
	return false


## 用户 2026-11-24 要求：**给每个人都加上绷带**。
## 查的是装配结果（不是配置文本）：所有参战单位都必须真的拿到 bandage_aid。
func _test_every_unit_has_bandage() -> void:
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(
		"res://data/battles/skirmish_3v3_arena.json", _balance, weapons)
	_check("场景装配无错：%s" % str(scenario.errors), scenario.errors.is_empty())
	var missing: Array = []
	var no_gear: Array = []
	for unit: UnitState in scenario.units:
		if not unit.skill_grants().has(&"bandage_aid"):
			missing.append("u%d" % unit.unit_id)
		if not unit.has_gear("bandage"):
			no_gear.append("u%d" % unit.unit_id)
	_check("每个参战单位都带绷带（缺 %s）" % str(missing), missing.is_empty())
	_check("每个参战单位的装备栏都登记了 bandage（缺 %s）" % str(no_gear), no_gear.is_empty())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
