extends SceneTree
## 战斗规则层（意志 / 护盾 / 回合顺序）headless 自测。
## 运行：godot --headless --path game -s res://tests/test_combat_rules.gd

const Will = preload("res://scripts/systems/combat/will_events.gd")
const Shield = preload("res://scripts/systems/combat/shield.gd")
const TurnOrder = preload("res://scripts/core/turn_order.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0
var _balance: Dictionary = {}


func _initialize() -> void:
	_balance = ConfigLoader.read_json("res://data/combat/balance.json")
	if _balance.is_empty():
		push_error("balance.json 读取失败")
		quit(2)
		return

	print("=== Genshin_Chess 战斗规则自测 ===")
	_test_retreat_chance()
	_test_will_losses()
	_test_shield()
	_test_turn_order()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 撤退概率

func _test_retreat_chance() -> void:
	var w: Dictionary = _balance["will"]
	var base: float = float(w["retreat_base"])
	var per: float = float(w["retreat_per_point"])
	var lo: float = float(w["retreat_min"])

	# 文档：WILL 30~45 是常见区间；上限越高撤退概率越低
	_expect("WILL上限 30 -> 40%", Will.retreat_chance(30.0, base, per, lo), 0.40)
	_expect("WILL上限 45 -> 25%", Will.retreat_chance(45.0, base, per, lo), 0.25)
	# 单调性：上限提高，概率下降
	_expect("WILL上限 35 -> 35%", Will.retreat_chance(35.0, base, per, lo), 0.35)
	# 封底：WILL 上限 60 时恰好触底 10%
	_expect("WILL上限 60 -> 10%", Will.retreat_chance(60.0, base, per, lo), 0.10)
	# 超过 60 也不会低于 10%
	_expect("WILL上限 200 -> 10% (封底)", Will.retreat_chance(200.0, base, per, lo), 0.10)
	# 上限 0 时最高 70%
	_expect("WILL上限 0 -> 70%", Will.retreat_chance(0.0, base, per, lo), 0.70)

	# 意志是否崩溃
	_check("WILL 0 已崩溃", Will.is_broken(0.0))
	_check("WILL -3 已崩溃", Will.is_broken(-3.0))
	_check("WILL 1 未崩溃", not Will.is_broken(1.0))


# ---------------------------------------------------------------- 意志损失

func _test_will_losses() -> void:
	var w: Dictionary = _balance["will"]
	var on_damaged: int = int(w["loss_on_damaged"])
	var on_downed: int = int(w["loss_on_downed"])
	var on_death_extra: int = int(w["loss_on_death_extra"])

	_check("受伤 -1", Will.loss_on_damage(on_damaged) == 1)
	_check("倒地 -15", Will.loss_on_downed(on_downed) == 15)
	_check("死亡 = 倒地15 + 追加15 = -30", Will.loss_on_death(on_downed, on_death_extra) == 30)
	_check("目击距离 15 格", int(w["witness_range"]) == 15)


# ---------------------------------------------------------------- 护盾

func _test_shield() -> void:
	# ① 无技能，护具盾 70 原样
	_expect("护具70 + 无技能 -> 70", Shield.apply_skill_shield(70.0, 0.0, Shield.cap_from([])), 70.0)
	# ② 护具 70 + 钟离(60/60) -> 70，白放不压低
	_expect("护具70 + 钟离60/60 -> 70", Shield.apply_skill_shield(70.0, 60.0, 60.0), 70.0)
	# ③ 护具 30 + 钟离(60/60) -> 60
	_expect("护具30 + 钟离60/60 -> 60", Shield.apply_skill_shield(30.0, 60.0, 60.0), 60.0)
	# ④ 护具 0 + 莱依拉(45/45) -> 45
	_expect("护具0 + 莱依拉45/45 -> 45", Shield.apply_skill_shield(0.0, 45.0, 45.0), 45.0)
	# ⑤ 三个人同时存在 -> 上限取最高 60
	var caps3: float = Shield.cap_from([45.0, 60.0, 50.0])
	_expect("三人技能上限 -> 60", caps3, 60.0)
	_expect("护具0 + 三人技能 -> 60", Shield.apply_skill_shield(0.0, 60.0, caps3), 60.0)
	# ⑥ 莱依拉45 + 蓝砚50 -> 上限 50
	var caps2: float = Shield.cap_from([45.0, 50.0])
	_expect("两人技能上限 -> 50", caps2, 50.0)
	_expect("护具0 + 两人技能 -> 50", Shield.apply_skill_shield(0.0, 50.0, caps2), 50.0)
	# ⑦ 盾被打到 20，再放钟离(60/60) -> 60，可反复补盾
	_expect("盾20 + 钟离60/60 -> 60", Shield.apply_skill_shield(20.0, 60.0, 60.0), 60.0)
	# ⑧ 护具 55 + 蓝砚(50/50) -> 55，白放
	_expect("护具55 + 蓝砚50/50 -> 55", Shield.apply_skill_shield(55.0, 50.0, 50.0), 55.0)

	# 扣盾
	_expect("盾10 吃4 -> 6", Shield.absorb(10.0, 4.0), 6.0)
	_expect("盾3 吃8 -> 0", Shield.absorb(3.0, 8.0), 0.0)


# ---------------------------------------------------------------- 回合顺序

func _test_turn_order() -> void:
	var entries: Array = [
		TurnOrder.make_entry(5, 100.0, false, "enemy_100"),
		TurnOrder.make_entry(2, 150.0, true, "player_150"),
		TurnOrder.make_entry(9, 150.0, false, "enemy_150"),
		TurnOrder.make_entry(1, 100.0, true, "player_100"),
		TurnOrder.make_entry(7, 100.0, false, "enemy_100_id7"),
		TurnOrder.make_entry(3, 80.0, true, "player_80"),
	]
	TurnOrder.sort_entries(entries)

	var ids: Array = entries.map(func(e: Dictionary) -> int: return int(e["unit_id"]))
	# 期望：150 我方(id2) > 150 敌方(id9) > 100 我方(id1) > 100 敌方(id5) > 100 敌方(id7) > 80 我方(id3)
	var expected: Array = [2, 9, 1, 5, 7, 3]
	_check("MOTIVE 150/100/80 排序 = %s" % str(ids), ids == expected)

	# 我方在同一 MOTIVE 上永远压过敌人
	var p: Dictionary = TurnOrder.make_entry(999, 120.0, true)
	var e: Dictionary = TurnOrder.make_entry(1, 120.0, false)
	_check("同 MOTIVE 我方优先", TurnOrder.is_before(p, e))

	# 同阵营同 MOTIVE 按 ID 升序
	var low: Dictionary = TurnOrder.make_entry(3, 120.0, false)
	var high: Dictionary = TurnOrder.make_entry(8, 120.0, false)
	_check("同阵营平局 ID 小者优先", TurnOrder.is_before(low, high))

	# MOTIVE 高者无条件优先（哪怕 ID 更大、是敌方）
	var strong_enemy: Dictionary = TurnOrder.make_entry(50, 200.0, false)
	var weak_player: Dictionary = TurnOrder.make_entry(1, 10.0, true)
	_check("MOTIVE 高者压过阵营优先", TurnOrder.is_before(strong_enemy, weak_player))

	# 确定性：打乱后排序结果一致
	var shuffled: Array = [
		TurnOrder.make_entry(3, 80.0, true),
		TurnOrder.make_entry(7, 100.0, false),
		TurnOrder.make_entry(1, 100.0, true),
		TurnOrder.make_entry(9, 150.0, false),
		TurnOrder.make_entry(5, 100.0, false),
		TurnOrder.make_entry(2, 150.0, true),
	]
	TurnOrder.sort_entries(shuffled)
	var shuffled_ids: Array = shuffled.map(func(e: Dictionary) -> int: return int(e["unit_id"]))
	_check("打乱输入后顺序不变（确定性）", shuffled_ids == expected)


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
