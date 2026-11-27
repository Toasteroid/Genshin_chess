extends SceneTree
## 回合流转 headless 自测（大回合 / 单位回合 / 等待 / AP / 倒地 / 强制撤退）。
## 运行：godot --headless --path game -s res://tests/test_turn_manager.gd

const TurnManager = preload("res://scripts/core/turn_manager.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const Attributes = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _hediffs: HediffRegistry


func _initialize() -> void:
	print("=== Genshin_Chess 回合流转自测 ===")
	_balance = CombatBalance.load_from()
	_hediffs = HediffRegistry.new()
	_check("Hediff 表加载", _hediffs.load_all())

	_test_round_order()
	_test_ap_refresh()
	_test_turn_advance()
	_test_wait_skill()
	_test_forfeit()
	_test_late_join()
	_test_downed_slot()
	_test_retreat_chance_shape()
	_test_win_lose()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_motive: float, p_hp: int = 50, p_will: float = 40.0) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": p_motive, "WILL": p_will, "SHOOT": 0.95, "STRIKE": 0.5},
	})
	return unit


func _manager(units: Array, seed_value: int = 1234) -> TurnManager:
	var manager: TurnManager = TurnManager.new()
	var typed: Array[UnitState] = []
	for unit: UnitState in units:
		typed.append(unit)
	manager.setup(typed, _balance, Rng.new(seed_value))
	return manager


# ---------------------------------------------------------------- 行动轴

func _test_round_order() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0)
	var c: UnitState = _unit(3, UnitState.Side.ENEMY, 150.0)
	var d: UnitState = _unit(4, UnitState.Side.ENEMY, 100.0)
	var e: UnitState = _unit(5, UnitState.Side.PLAYER, 100.0)

	var manager: TurnManager = _manager([a, b, c, d, e])
	manager.begin_round()

	# 150: 我方 1 先于敌方 3；100: 我方 2、5 按 ID，再敌方 4
	var expected: Array = [1, 3, 2, 5, 4]
	_check("行动轴按 MOTIVE 降序 + 我方优先 + ID 升序：%s" % str(manager.action_axis()),
		manager.action_axis() == expected)
	_check("大回合号 = 1", manager.round_number() == 1)
	_check("当前行动者是 ID 1", manager.current_id() == 1)


# ---------------------------------------------------------------- AP 刷新

func _test_ap_refresh() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var b: UnitState = _unit(2, UnitState.Side.ENEMY, 100.0)
	var manager: TurnManager = _manager([a, b])

	manager.begin_round()
	_check("大回合开始 A 获得 2 AP", a.get_ap() == 2)
	_check("大回合开始 B 获得 2 AP", b.get_ap() == 2)

	a.set_ap(0)
	manager.end_turn()
	manager.end_turn()
	_check("行动轴清空 -> 大回合结束", manager.is_round_over())

	manager.begin_round()
	_check("下一个大回合号 = 2", manager.round_number() == 2)
	_check("新大回合 A AP 刷新为 2", a.get_ap() == 2)


# ---------------------------------------------------------------- 回合推进

func _test_turn_advance() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var b: UnitState = _unit(2, UnitState.Side.ENEMY, 100.0)
	var manager: TurnManager = _manager([a, b])
	manager.begin_round()

	var r1: int = manager.resolve_current()
	_check("当前行动者是 A", r1 == 1)

	a.set_ap(0)
	manager.end_turn()
	_check("结束后轮到 B", manager.current_id() == 2)
	_check("A 的 AP 归零", a.get_ap() == 0)

	manager.resolve_current()
	b.set_ap(0)
	manager.end_turn()
	_check("B 结束后大回合结束", manager.is_round_over())

	# 「AP 耗尽自动结束回合」不归 TurnManager：
	# 它由 UnitTurnAction.needs_external_input() 承担（回合主体阶段的阻塞判定），
	# 对应的断言搬到了 tests/test_action_costs.gd，避免同一个规则两处维护。
	var c: UnitState = _unit(7, UnitState.Side.PLAYER, 150.0)
	var d: UnitState = _unit(8, UnitState.Side.ENEMY, 100.0)
	var manager2: TurnManager = _manager([c, d])
	manager2.begin_round()
	_check("AP 还有时可以继续行动", c.get_ap() > 0)
	c.set_ap(0)
	_check("AP 归零是单位状态的变化", c.get_ap() == 0)


# ---------------------------------------------------------------- 等待

func _test_wait_skill() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0)
	var c: UnitState = _unit(3, UnitState.Side.ENEMY, 80.0)
	var manager: TurnManager = _manager([a, b, c])
	manager.begin_round()
	_check("初始行动轴 [1,2,3]", manager.action_axis() == [1, 2, 3])

	_check("A 选择等待", manager.wait())
	_check("等待不花 AP", a.get_ap() == 2)
	# 挪动延迟到 end_turn() 生效：一条出口，避免「挪过一次又弹一次」
	manager.end_turn()
	_check("等待后行动轴 [2,3,1]", manager.action_axis() == [2, 3, 1])
	_check("等待即结束当前回合，轮到 B", manager.current_id() == 2)

	manager.resolve_current()
	manager.end_turn()
	_check("C 行动", manager.current_id() == 3)
	manager.end_turn()
	_check("A 在本大回合内被第二次轮到", manager.current_id() == 1)
	_check("A 的 AP 没有被刷新（等待不白赚 AP）", a.get_ap() == 2)

	# 最后一个行动者等待没有意义
	_check("轴内只剩自己时等待无效", not manager.wait())
	_check("无效等待不改变行动轴", manager.action_axis() == [1])


# ---------------------------------------------------------------- 放弃剩余 AP

func _test_forfeit() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var b: UnitState = _unit(2, UnitState.Side.ENEMY, 100.0)
	var manager: TurnManager = _manager([a, b])
	manager.begin_round()

	a.set_ap(1)
	manager.forfeit_turn()
	_check("放弃剩余 AP 后结束回合", manager.current_id() == 2)
	_check("放弃后 AP 归零", a.get_ap() == 0)


# ---------------------------------------------------------------- 中途入场

func _test_late_join() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var manager: TurnManager = _manager([a])
	manager.begin_round()
	_check("初始轴只有 A", manager.action_axis() == [1])

	var summon: UnitState = _unit(9, UnitState.Side.PLAYER, 200.0)
	manager.add_unit_late(summon)
	_check("召唤物当回合 AP = 0", summon.get_ap() == 0)
	_check("召唤物当回合不进行动轴（哪怕 MOTIVE 最高）", manager.action_axis() == [1])

	manager.end_turn()
	manager.begin_round()
	_check("下一个大回合召唤物进入行动轴（MOTIVE 200 排第一）",
		manager.action_axis() == [9, 1])
	_check("召唤物新大回合 AP = 2", summon.get_ap() == 2)


# ---------------------------------------------------------------- 倒地占位

func _test_downed_slot() -> void:
	var a: UnitState = _unit(1, UnitState.Side.ENEMY, 150.0, 10)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0)
	var downed: UnitState = _unit(3, UnitState.Side.PLAYER, 120.0, 10)
	downed.apply_damage(10.0)
	downed.enter_downed(3)

	var manager: TurnManager = _manager([a, b, downed])
	manager.begin_round()
	_check("倒地者仍在行动轴上", manager.action_axis().has(3))
	_check("倒地者 AP = 0", downed.get_ap() == 0)

	# 行动轴：150 敌方1, 120 倒地3, 100 我方2
	_check("行动顺序 1,3,2", manager.action_axis() == [1, 3, 2])

	# 倒地者仍占槽位、可被 resolve_current 选中（它的实际结算已搬到 TurnStartAction）
	manager.end_turn()
	_check("resolve_current 选中倒地者", manager.resolve_current() == 3)
	_check("倒地者倒计时未被 TurnManager 推进（已搬到 TurnStartAction）",
		downed.get_downed_turns_left() == 3)


# ---------------------------------------------------------------- Hediff / 撤退已搬走

func _test_retreat_chance_shape() -> void:
	# Hediff 结算、倒地倒计时、WILL 撤退判定已经搬进 TurnStartAction，
	# 它们的集成测试在 test_battle_session.gd 里。这里只校验概率曲线本身。
	var steady: float = CombatWill.retreat_chance(
		60.0, _balance.retreat_base, _balance.retreat_per_point, _balance.retreat_min)
	var fragile: float = CombatWill.retreat_chance(
		30.0, _balance.retreat_base, _balance.retreat_per_point, _balance.retreat_min)
	_check("意志上限 60 的撤退率(%.2f) 低于 30 的(%.2f)" % [steady, fragile], steady < fragile)
	_check("意志 0 时判定为崩溃", CombatWill.is_broken(0.0))


# ---------------------------------------------------------------- 胜负

func _test_win_lose() -> void:
	var ally: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var foe: UnitState = _unit(2, UnitState.Side.ENEMY, 100.0, 10)
	var manager: TurnManager = _manager([ally, foe])

	_check("战斗开始时未胜利", not manager.is_victory())
	_check("战斗开始时未战败", not manager.is_defeat())

	foe.apply_damage(10.0)
	_check("敌方全灭 -> 胜利", manager.is_victory())

	var ally2: UnitState = _unit(3, UnitState.Side.PLAYER, 150.0, 10)
	var manager2: TurnManager = _manager([ally2, _unit(4, UnitState.Side.ENEMY, 100.0)])
	ally2.apply_damage(10.0)
	_check("我方全员倒地 -> 立刻战败（P0-B）", manager2.is_defeat())


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
