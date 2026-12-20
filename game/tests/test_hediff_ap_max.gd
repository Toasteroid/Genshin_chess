extends SceneTree
## T1 vol3 公用机制：Hediff 的 AP 上限修正（used by 迷茫）。
## 规则：Hediff 可在"拥有者自己回合开始时"把本回合 AP 上限降低；生效一次后按正常 duration 清除。
## 运行：godot --headless --path game -s res://tests/test_hediff_ap_max.gd

const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const HediffDefinition = preload("res://scripts/systems/combat/hediff_definition.gd")
const TurnManager = preload("res://scripts/core/turn_manager.gd")
const TurnStartAction = preload("res://scripts/core/turn_start_action.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== Hediff AP 上限修正（迷茫）自测 ===")
	_balance = CombatBalance.load_from()
	_test_definition_field()
	_test_ap_cap_once_then_removed()
	_test_normal_hediff_does_not_change_ap()
	_test_reapply_does_not_stack()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _unit(p_id: int, p_motive: float = 100.0) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, UnitState.Side.PLAYER, {
		"level1": {"HP": 20, "MOTIVE": p_motive, "WILL": 40, "SHOOT": 0.9, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0},
	})
	return unit


func _manager(unit: UnitState) -> TurnManager:
	var manager: TurnManager = TurnManager.new()
	var typed: Array[UnitState] = [unit]
	manager.setup(typed, _balance, Rng.new(1234))
	return manager


func _run_turn_start(unit: UnitState) -> TurnStartAction:
	var action: TurnStartAction = TurnStartAction.new(unit, _balance, Rng.new(7), null, [])
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		action.step()
		guard += 1
	return action


func _ap_down_definition() -> HediffDefinition:
	return HediffDefinition.from_dict({
		"id": "test_ap_down",
		"name": "测试迷茫",
		"max_stacks": 1,
		"duration_turns": 1,
		"ap_max_delta": -1,
	})


func _test_definition_field() -> void:
	var definition: HediffDefinition = _ap_down_definition()
	_check("HediffDefinition 从数据读入 ap_max_delta = -1", definition.ap_max_delta == -1)
	var normal: HediffDefinition = HediffDefinition.from_dict({"id": "test_plain", "max_stacks": 1, "duration_turns": 1})
	_check("缺省 ap_max_delta = 0（不改变现有 Hediff 行为）", normal.ap_max_delta == 0)


func _test_ap_cap_once_then_removed() -> void:
	var unit: UnitState = _unit(1)
	var manager: TurnManager = _manager(unit)
	manager.begin_round()
	_check("大回合开始先获得默认 2 AP", unit.get_ap() == 2)
	unit.apply_hediff(_ap_down_definition())
	_check("迷茫已登记在单位身上", unit.has_hediff("test_ap_down"))
	_run_turn_start(unit)
	_check("自己的下一个回合开始时最大 AP = 1", unit.get_max_ap() == 1)
	_check("当前 AP 同时被压到 1", unit.get_ap() == 1)
	_check("生效 1 次后迷茫被清除", not unit.has_hediff("test_ap_down"))
	manager.begin_round()
	_check("再下一个大回合 AP 上限恢复为默认 2", unit.get_ap() == 2 and unit.get_max_ap() == 2)


func _test_normal_hediff_does_not_change_ap() -> void:
	var unit: UnitState = _unit(2)
	_manager(unit).begin_round()
	unit.apply_hediff(HediffDefinition.from_dict({
		"id": "test_plain_2",
		"name": "无 AP 修正",
		"max_stacks": 1,
		"duration_turns": 1,
	}))
	_run_turn_start(unit)
	_check("没有 ap_max_delta 的 Hediff 不改变 AP（2 仍是 2）", unit.get_ap() == 2 and unit.get_max_ap() == 2)


func _test_reapply_does_not_stack() -> void:
	var unit: UnitState = _unit(3)
	_manager(unit).begin_round()
	var definition: HediffDefinition = _ap_down_definition()
	unit.apply_hediff(definition)
	unit.apply_hediff(definition)
	var instance: HediffInstance = unit.get_hediff("test_ap_down")
	_check("max_stacks=1 时重复施加不叠层", instance != null and instance.stacks == 1)
	_run_turn_start(unit)
	_check("重复施加后 AP 仍为 1（不是 0）", unit.get_ap() == 1 and unit.get_max_ap() == 1)
