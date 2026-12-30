extends SceneTree
## 第五章 2026-12-31 对齐后的三条硬约束（守卫）：
##   ① TurnManager：白名单外我方单位**不进行动轴**（用户 2026-12-31，全局统一），白名单变更当回合生效；
##   ② WaveDirector：新增受控触发 region_entered（cells + units，位置查询由战斗侧注入探针）；
##   ③ LevelContract：difficulty 第三档 epic + region_entered 校验。
const UnitState = preload("res://scripts/core/unit_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const LEVEL_PATH: String = "res://data/maps/winter_palace_01.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== vol5 对齐守卫（行动轴白名单 / region_entered / epic 难度）===")
	_balance = CombatBalance.load_from()
	_test_turn_axis_whitelist()
	_test_session_whitelist_helpers()
	_test_wave_region_trigger()
	_test_level_contract()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _unit(p_id: int, p_side: int, p_motive: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": 50, "MOTIVE": p_motive, "WILL": 40.0, "SHOOT": 0.95, "STRIKE": 0.5},
	})
	return unit


func _test_turn_axis_whitelist() -> void:
	var u1: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var u2: UnitState = _unit(2, UnitState.Side.PLAYER, 140.0)
	var u3: UnitState = _unit(3, UnitState.Side.PLAYER, 130.0)
	var u4: UnitState = _unit(4, UnitState.Side.PLAYER, 120.0)
	var e9: UnitState = _unit(9, UnitState.Side.ENEMY, 90.0)
	var manager: TurnManager = TurnManager.new()
	manager.setup([u1, u2, u3, u4, e9] as Array[UnitState], _balance, Rng.new(7))
	# 注意：GDScript 的 lambda 按**值**捕获局部变量 —— 白名单放进字典（引用）才能改
	var state: Dictionary = {"allowed": [1, 2]}
	manager.axis_whitelist = func(unit_id: int) -> bool: return (state["allowed"] as Array).has(unit_id)
	manager.begin_round()
	_eq("白名单 [1,2]：行动轴 = 白名单内我方 + 敌方（实际 %s）" % str(manager.action_axis()), str(manager.action_axis()), str([1, 2, 9]))
	# 白名单变更（A2 → A5）：非当前行动者的白名单外单位立刻从剩余轴里摘掉；当前行动者保留
	state["allowed"] = [3, 4]
	var removed: Array[int] = manager.prune_axis_excluded()
	_check("prune 摘掉白名单外的 2（实际摘掉 %s）" % str(removed), str(removed) == str([2]))
	_eq("prune 后行动轴 = [1(当前), 9]", str(manager.action_axis()), str([1, 9]))
	# 无白名单（缺省）= 全部上轴（保持旧行为）
	var manager2: TurnManager = TurnManager.new()
	manager2.setup([u1, u2, u3] as Array[UnitState], _balance, Rng.new(7))
	manager2.begin_round()
	_eq("无白名单：我方全部上轴（实际 %s）" % str(manager2.action_axis()), str(manager2.action_axis()), str([1, 2, 3]))


func _test_session_whitelist_helpers() -> void:
	var session: BattleSession = BattleSession.new()
	_check("空白名单 = 全部可上轴", session.is_on_turn_axis(1) and session.is_on_turn_axis(99))
	session.set_controlled_units([2, 3])
	_check("白名单 [2,3]：1 不上轴 / 2 上轴", not session.is_on_turn_axis(1) and session.is_on_turn_axis(2))
	_check("is_player_controlled 同口径（1 否 / 2 是）", not session.is_player_controlled(1) and session.is_player_controlled(2))
	session.set_controlled_units([])
	_check("清空白名单恢复全部可上轴", session.is_on_turn_axis(1))


func _test_wave_region_trigger() -> void:
	var director: WaveDirector = WaveDirector.new()
	var waves: Array = [{
		"id": 1,
		"trigger": {"type": "region_entered", "cells": [[8, 30], [8, 31]], "units": [1, 2]},
		"units": [{"config": "fatui_ghost", "side": "ENEMY", "cell": [20, 30], "rank": "Normal"}],
	}]
	_check("region_entered 波次通过校验", director.setup_from_waves(waves))
	director.start()
	_eq("没有探针时不触发", director.drain_ready(1).size(), 0)
	var entered: Array = []
	director.region_probe = func(units: Array, cells: Array) -> bool:
		entered.append([units, cells])
		return cells.has([8, 30])
	_eq("探针返回 true → 波次就绪", director.drain_ready(1).size(), 1)
	_check("探针收到 (units, cells) 两个参数（与剧本 region_entered 同形）",
		entered.size() == 1 and (entered[0][0] as Array).size() == 2 and (entered[0][1] as Array).size() == 2)
	director.mark_spawned(1)
	_eq("已刷出的波次不会重复就绪", director.drain_ready(1).size(), 0)
	# 缺 cells / 非法格 → 显式报错（不静默）
	# after_wave（用户 2026-12-30）：本波必须等 after_wave 波清空后才触发 —— 提前进带不刷，清空后立刻刷
	var chain: WaveDirector = WaveDirector.new()
	var chain_ok: bool = chain.setup_from_waves([
		{"id": 1, "trigger": {"type": "region_entered", "cells": [[1, 1]]},
			"units": [{"config": "fatui_ghost", "cell": [10, 10], "rank": "Normal"}]},
		{"id": 2, "trigger": {"type": "region_entered", "cells": [[2, 2]], "after_wave": 1},
			"units": [{"config": "fatui_ghost", "cell": [11, 10], "rank": "Normal"}]},
	])
	_check("after_wave 链（1 → 2）通过校验", chain_ok)
	chain.region_probe = func(_units: Array, cells: Array) -> bool: return true
	chain.start()
	var ready_first: Array[Dictionary] = chain.drain_ready(1)
	_eq("两波的位置条件都满足：先只放第 1 波（第 2 波等 after_wave 1 清空）", ready_first.size(), 1)
	chain.mark_spawned(1)
	_eq("第 1 波还没清空：第 2 波不刷（提前站进第 2 带也没用）", chain.drain_ready(1).size(), 0)
	chain.notify_wave_cleared(1)
	_eq("第 1 波清空后：已满足位置条件的第 2 波立刻可刷", chain.drain_ready(1).size(), 1)
	var bad_after: WaveDirector = WaveDirector.new()
	_check("after_wave 引用不存在波次被拒绝", not bad_after.setup_from_waves([
		{"id": 1, "trigger": {"type": "region_entered", "cells": [[1, 1]], "after_wave": 9},
			"units": [{"config": "fatui_ghost", "cell": [10, 10], "rank": "Normal"}]}]))
	var bad: WaveDirector = WaveDirector.new()
	_check("缺 cells 的 region_entered 被拒绝", not bad.setup_from_waves([{
		"id": 1, "trigger": {"type": "region_entered"}, "units": [{"config": "fatui_ghost", "cell": [1, 1], "rank": "Normal"}] }]))
	var bad2: WaveDirector = WaveDirector.new()
	_check("非法格（非 [x,y]）的 region_entered 被拒绝", not bad2.setup_from_waves([{
		"id": 1, "trigger": {"type": "region_entered", "cells": [[8]]}, "units": [{"config": "fatui_ghost", "cell": [1, 1], "rank": "Normal"}] }]))


func _test_level_contract() -> void:
	var contract: LevelContract = LevelContract.new()
	_check("winter_palace_01 契约解析成功（%s）" % str(contract.errors), contract.load_from_file(LEVEL_PATH))
	_eq("difficulty = epic", contract.difficulty, "epic")
	_check("epic 属于高难度（is_high_difficulty）且 is_epic() 为真", contract.is_high_difficulty() and contract.is_epic())
	_eq("difficulty_file 与契约同口径", LevelContract.difficulty_file(LEVEL_PATH), "epic")
	# epic 的合法性：手搭一份最小契约
	var base: Dictionary = {
		"id": "probe_epic", "grid_size": [150, 50], "map": "res://data/maps/winter_palace_01.json",
		"player_units_source": "party", "difficulty": "epic",
		"units": [{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 36], "main_weapon": "burst_rifle", "rank": "Normal"}],
		"waves": [{"id": 1, "trigger": {"type": "region_entered", "cells": [[10, 30]], "units": [1]},
			"units": [{"config": "fatui_ghost", "side": "ENEMY", "cell": [20, 30], "rank": "Normal"}]}],
	}
	var ok: LevelContract = LevelContract.new()
	_check("epic + region_entered 契约合法（%s）" % str(ok.errors), ok.load_from_dict(base) and ok.is_epic())
	var bad_diff: Dictionary = base.duplicate(true)
	bad_diff["difficulty"] = "legendary"
	var bad_contract: LevelContract = LevelContract.new()
	_check("非法难度被拒绝", not bad_contract.load_from_dict(bad_diff))
	var bad_cells: Dictionary = base.duplicate(true)
	bad_cells["waves"] = [{"id": 1, "trigger": {"type": "region_entered"}, "units": [{"config": "fatui_ghost", "side": "ENEMY", "cell": [20, 30], "rank": "Normal"}]}]
	_check("region_entered 缺 cells 被 LevelContract 拒绝", not LevelContract.new().load_from_dict(bad_cells))


func _eq(label: String, actual: Variant, expected: Variant) -> void:
	_checks += 1
	if str(actual) == str(expected):
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] %s（实际 %s，期望 %s）" % [label, actual, expected])


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
