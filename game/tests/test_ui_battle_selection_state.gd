extends SceneTree
## UI-03 验收：选中 / 取消选中（SelectionState）。
##
## 覆盖：
##   1. 四条转移：我方单位 -> UNIT、敌人 -> ATTACK_TARGET、可达空地 -> MOVE_TARGET、其他 -> NONE
##   2. 「仅当已有 UNIT」两条前置条件（没有选中时点敌人/空地都只能清空）
##   3. 倒地 / 死亡单位不可被选中、不可被瞄准（is_active 与 can_be_targeted 都要断）
##   4. clear / set_hover / mode_name

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var _checks: int = 0
var _failures: int = 0
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 选中状态（UI-03）===")
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_predicates()
	_test_transitions()
	_test_preconditions()
	_test_unselectable()
	_test_misc()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 用例

func _test_predicates() -> void:
	var ally: UnitState = _make_unit(1, UnitState.Side.PLAYER)
	var foe: UnitState = _make_unit(2, UnitState.Side.ENEMY)
	_check("我方健康单位可选中", SelectionState.can_select(ally))
	_check("敌方单位不可被我方选中", not SelectionState.can_select(foe))
	_check("null 不可选中", not SelectionState.can_select(null))
	_check("敌方健康单位可被瞄准", SelectionState.can_attack(foe))
	_check("我方单位不是攻击目标", not SelectionState.can_attack(ally))

	var downed: UnitState = _make_unit(3, UnitState.Side.PLAYER)
	downed.enter_downed(5)
	_check("倒地者 is_active 为 false", not downed.is_active())
	_check("倒地者 can_be_targeted 为 false（无敌）", not downed.can_be_targeted())
	_check("倒地者不可被我方选中", not SelectionState.can_select(downed))

	var dead_foe: UnitState = _make_unit(4, UnitState.Side.ENEMY)
	dead_foe.apply_damage(9999.0)
	_check("敌人 HP 归零后直接死亡（R-15）", dead_foe.is_dead())
	_check("死亡敌人不可被瞄准", not SelectionState.can_attack(dead_foe))


func _test_transitions() -> void:
	var state: SelectionState = SelectionState.new()
	var ally: UnitState = _make_unit(10, UnitState.Side.PLAYER)
	var foe: UnitState = _make_unit(11, UnitState.Side.ENEMY)
	_check("初始为 NONE", state.mode == SelectionState.Mode.NONE and state.is_empty())

	_check("点我方单位 -> true", state.pick_unit(ally))
	_check("进入 UNIT 模式", state.mode == SelectionState.Mode.UNIT)
	_check("记录选中 id", state.selected_unit_id == 10)

	_check("点敌人 -> true", state.pick_enemy(foe))
	_check("进入 ATTACK_TARGET", state.mode == SelectionState.Mode.ATTACK_TARGET)
	_check("记录目标 id", state.target_unit_id == 11)

	state.pick_unit(ally)
	_check("点可达空地 -> true", state.pick_reachable_cell(Vector2i(4, 5)))
	_check("进入 MOVE_TARGET", state.mode == SelectionState.Mode.MOVE_TARGET)
	_check("记录悬停格", state.hover_cell == Vector2i(4, 5))


func _test_preconditions() -> void:
	var state: SelectionState = SelectionState.new()
	var foe: UnitState = _make_unit(20, UnitState.Side.ENEMY)
	_check("没选我方时点敌人 -> false", not state.pick_enemy(foe))
	_check("没选我方时点敌人后仍是 NONE", state.mode == SelectionState.Mode.NONE)
	_check("没选我方时点空地 -> false", not state.pick_reachable_cell(Vector2i(1, 1)))
	_check("没选我方时点空地后仍是 NONE", state.mode == SelectionState.Mode.NONE)


func _test_unselectable() -> void:
	var state: SelectionState = SelectionState.new()
	var ally: UnitState = _make_unit(30, UnitState.Side.PLAYER)
	var downed: UnitState = _make_unit(31, UnitState.Side.PLAYER)
	var dead_foe: UnitState = _make_unit(32, UnitState.Side.ENEMY)
	downed.enter_downed(4)
	dead_foe.apply_damage(9999.0)

	state.pick_unit(ally)
	_check("选中后点死者目标 -> false", not state.pick_enemy(dead_foe))
	_check("点死者目标后清空为 NONE", state.mode == SelectionState.Mode.NONE)

	state.pick_unit(downed)
	_check("点倒地队友不可选中", state.mode == SelectionState.Mode.NONE and state.selected_unit_id == -1)


func _test_misc() -> void:
	var state: SelectionState = SelectionState.new()
	var ally: UnitState = _make_unit(40, UnitState.Side.PLAYER)
	state.pick_unit(ally)
	state.pick_reachable_cell(Vector2i(2, 2))
	state.set_hover(Vector2i(9, 9))
	_check("set_hover 记录悬停格", state.hover_cell == Vector2i(9, 9))
	_check("mode_name 可读", state.mode_name() == "MOVE_TARGET")
	state.clear()
	_check("clear 回到 NONE", state.mode == SelectionState.Mode.NONE)
	_check("clear 清掉选中与目标", state.selected_unit_id == -1 and state.target_unit_id == -1)
	_check("clear 不覆盖悬停格（高亮仍需要它）", state.hover_cell == Vector2i(9, 9))


# ---------------------------------------------------------------- 工具

func _make_unit(unit_id: int, side: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, _config)
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
