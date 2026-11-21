extends SceneTree
## 战斗公式 headless 自测。
## 运行：godot --headless --path game -s res://tests/test_combat_formulas.gd
##
## 每个断言都写成「输入 -> 期望输出」，期望值全部来自 doc/战棋战斗机制.md 的原文数字。

const Evasion = preload("res://scripts/systems/combat/evasion.gd")
const HitChance = preload("res://scripts/systems/combat/hit_chance.gd")
const Damage = preload("res://scripts/systems/combat/damage.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0
var _balance: Dictionary = {}


func _initialize() -> void:
	_balance = ConfigLoader.read_json("res://data/combat/balance.json")
	if _balance.is_empty():
		push_error("balance.json 读取失败，无法继续")
		quit(2)
		return

	print("=== Genshin_Chess 战斗公式自测 ===")
	_test_evasion()
	_test_hit_chance()
	_test_damage()
	_test_armor_pierce()
	_test_shield_split()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 闪避

func _test_evasion() -> void:
	var ev: Dictionary = _balance["evasion"]
	var softness: float = float(ev["defense_softness"])
	var lo: float = float(ev["min"])
	var hi: float = float(ev["max"])

	# 文档原文：DEF 10/20/30/40 -> 20%/33%/43%/50%
	_expect("DEF 10 -> 20%", Evasion.defense_evasion(10.0, softness), 0.20)
	_expect("DEF 20 -> 33.3%", Evasion.defense_evasion(20.0, softness), 0.3333)
	_expect("DEF 30 -> 42.9%", Evasion.defense_evasion(30.0, softness), 0.4286)
	_expect("DEF 40 -> 50%", Evasion.defense_evasion(40.0, softness), 0.50)

	# 文档原文：40 DEF + 20% 穿透 -> 实际惩罚 30%
	_expect("DEF 40 - 20%穿透 -> 30%", Evasion.total_evasion(40.0, 0.0, 0.20, softness, lo, hi), 0.30)

	# 掩体：加算在 DEF 闪避之上
	_expect("DEF 40 + 全身掩体40% -> 90%", Evasion.total_evasion(40.0, 0.40, 0.0, softness, lo, hi), 0.90)

	# 穿透吃满总闪避 -> 截止到 0，不产生负闪避
	_expect("穿透吃满 -> 0%", Evasion.total_evasion(10.0, 0.0, 0.60, softness, lo, hi), 0.0)

	# 上限：DEF 极大 + 掩体，不超过 1.0
	_expect("闪避不超过 100%", Evasion.total_evasion(5000.0, 0.40, 0.0, softness, lo, hi), 1.0)

	# DEF 为 0 / 负数
	_expect("DEF 0 -> 0%", Evasion.total_evasion(0.0, 0.0, 0.0, softness, lo, hi), 0.0)
	_expect("DEF -5 -> 0%", Evasion.total_evasion(-5.0, 0.0, 0.0, softness, lo, hi), 0.0)

	# 掩体查表
	_expect("不可通过掩体", Evasion.cover_bonus_for("full", 0.40, 0.20), 0.40)
	_expect("可通过掩体", Evasion.cover_bonus_for("half", 0.40, 0.20), 0.20)
	_expect("无掩体", Evasion.cover_bonus_for("none", 0.40, 0.20), 0.0)


# ---------------------------------------------------------------- 命中

func _test_hit_chance() -> void:
	var rng_cfg: Dictionary = _balance["range"]
	var free_range: int = int(rng_cfg["free_range"])

	# 格子距离 = 欧氏距离 floor
	_check("(0,0)->(0,0) = 0 格", HitChance.tiles_between(Vector2i(0, 0), Vector2i(0, 0)) == 0)
	_check("(0,0)->(3,0) = 3 格", HitChance.tiles_between(Vector2i(0, 0), Vector2i(3, 0)) == 3)
	_check("(0,0)->(3,3) = 4 格 [4.243 floor]", HitChance.tiles_between(Vector2i(0, 0), Vector2i(3, 3)) == 4)
	_check("(0,0)->(4,4) = 5 格 [5.657 floor]", HitChance.tiles_between(Vector2i(0, 0), Vector2i(4, 4)) == 5)

	# 文档原文：SHOOT 0.98，第 5 格 = 0.98，第 6 格 = 0.98^2，第 28 格 = 0.98^24
	_expect("SHOOT .98 距离 4 -> 100%", HitChance.range_multiplier(0.98, 4, free_range), 1.0)
	_expect("SHOOT .98 距离 5 -> 0.98", HitChance.range_multiplier(0.98, 5, free_range), 0.98)
	_expect("SHOOT .98 距离 6 -> 0.98^2", HitChance.range_multiplier(0.98, 6, free_range), pow(0.98, 2))
	_expect("SHOOT .98 距离 28 -> 0.98^24", HitChance.range_multiplier(0.98, 28, free_range), pow(0.98, 24))

	# 距离 3（<4）必定命中
	_expect("SHOOT .60 距离 3 -> 100%", HitChance.range_multiplier(0.60, 3, free_range), 1.0)

	# 远程最终命中率 = 距离系数 × (1 - 闪避)
	_expect("距离5 命中 .98，目标闪避 50% -> 0.49",
		HitChance.ranged_hit_chance(0.98, 5, free_range, 0.5), 0.49)

	# 穿透吃满闪避 -> 命中侧系数原样
	_expect("距离5 命中 .98，目标闪避 0% -> 0.98",
		HitChance.ranged_hit_chance(0.98, 5, free_range, 1.0), 0.98)

	# 近战：STRIKE 固定百分比
	_expect("近战 STRIKE 63%，无闪避 -> 63%", HitChance.melee_hit_chance(0.63, 1.0), 0.63)
	_expect("近战 STRIKE 63%，闪避 50% -> 31.5%", HitChance.melee_hit_chance(0.63, 0.5), 0.315)

	# 武器自定义曲线（F 组，狙击枪近距离惩罚）
	var sniper_profile: Array = [
		{"max_distance": 1, "multiplier": 0.55},
		{"max_distance": 2, "multiplier": 0.70},
		{"max_distance": 3, "multiplier": 0.85},
		{"max_distance": 4, "multiplier": 1.00},
	]
	_expect("狙击枪距离1 -> 55%", HitChance.range_multiplier_with_profile(sniper_profile, 0.98, 1, free_range), 0.55)
	_expect("狙击枪距离4 -> 100%", HitChance.range_multiplier_with_profile(sniper_profile, 0.98, 4, free_range), 1.00)
	_expect("狙击枪距离6 -> 回退 0.98^2",
		HitChance.range_multiplier_with_profile(sniper_profile, 0.98, 6, free_range), pow(0.98, 2))


# ---------------------------------------------------------------- 伤害

func _test_damage() -> void:
	var floor_v: float = float(_balance["damage"]["floor"])

	# 文档原文：8 点近战、近战减伤 25%、4 点护甲 -> 8×(1-25%)-4 = 2
	_expect("8 伤害 / 25% 减伤 / 4 甲 -> 2", Damage.final_damage(8.0, 0.0, 0.0, 0.25, 4.0, floor_v), 2.0)

	# 输出端增益：ATTACK×(1+DMGMUL)+DMGPLUS
	_expect("10 基础 +50% +3 -> 18", Damage.output(10.0, 0.5, 3.0), 18.0)

	# 护甲吃满 -> 0，不允许负数
	_expect("8 伤害 / 4 甲 -> 0（不为负）", Damage.final_damage(8.0, 0.0, 0.0, 0.0, 20.0, floor_v), 0.0)

	# 减伤 100% -> 0
	_expect("100% 减伤 -> 0", Damage.final_damage(8.0, 0.0, 0.0, 1.0, 0.0, floor_v), 0.0)

	# 护甲为 0 时原样吃满
	_expect("8 伤害 / 无防御 -> 8", Damage.final_damage(8.0, 0.0, 0.0, 0.0, 0.0, floor_v), 8.0)


# ---------------------------------------------------------------- 碎甲

func _test_armor_pierce() -> void:
	_expect("20 甲 - 8 碎甲 -> 12", Damage.apply_armor_pierce(20.0, 8.0), 12.0)
	_expect("4 甲 - 8 碎甲 -> 0（不为负）", Damage.apply_armor_pierce(4.0, 8.0), 0.0)


# ---------------------------------------------------------------- 护盾

func _test_shield_split() -> void:
	# 盾 10，伤害 4 -> 盾 6，HP 不动
	var r1: Array[float] = Damage.apply_to_shield_and_hp(10.0, 50.0, 4.0)
	_check("盾10 吃4 -> 盾6 HP50", _eq(r1[0], 6.0) and _eq(r1[1], 50.0) and _eq(r1[2], 0.0))

	# 盾 0，伤害 4 -> 全打 HP
	var r2: Array[float] = Damage.apply_to_shield_and_hp(0.0, 50.0, 4.0)
	_check("盾0 吃4 -> 盾0 HP46", _eq(r2[0], 0.0) and _eq(r2[1], 46.0) and _eq(r2[2], 4.0))

	# 盾 3，伤害 8 -> 盾破，溢出 5 打 HP
	var r3: Array[float] = Damage.apply_to_shield_and_hp(3.0, 50.0, 8.0)
	_check("盾3 吃8 -> 盾0 HP45 溢出5", _eq(r3[0], 0.0) and _eq(r3[1], 45.0) and _eq(r3[2], 5.0))


# ---------------------------------------------------------------- 断言工具

func _eq(actual: float, expected: float) -> bool:
	return absf(actual - expected) < EPS


func _expect(label: String, actual: float, expected: float) -> void:
	_checks += 1
	if _eq(actual, expected):
		print("  OK   %-42s = %.4f" % [label, actual])
	else:
		_failures += 1
		print("  FAIL %-42s = %.4f  (期望 %.4f)" % [label, actual, expected])


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
