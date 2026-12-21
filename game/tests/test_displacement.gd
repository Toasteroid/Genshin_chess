extends SceneTree
## T5 vol3 公用机制：失衡移动（Displacement）—— 从阿廖莎【地形战术】的击退提取的单一实现。
## 规则（行为与地形战术一致）：逐格沿 direction 前进；越界 / 不可走地形 / 有单位 即停。
## 只负责移动：伤害、事件文本、附加状态由调用方按各自数据决定（不在这里写死）。
## 运行：godot --headless --path game -s res://tests/test_displacement.gd

const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const Displacement = preload("res://scripts/core/displacement.gd")
const ImbalanceField = preload("res://scripts/core/imbalance_field.gd")
const TerrainTacticAction = preload("res://scripts/core/terrain_tactic_action.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 失衡移动（Displacement）自测 ===")
	_test_open_path()
	_test_wall_stops()
	_test_unit_stops()
	_test_boundary_stops()
	_test_diagonal()
	_test_zero_and_invalid()
	_test_terrain_tactic_unchanged()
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


func _grid(w: int, h: int) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(w, h))
	return grid


func _test_open_path() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(2, 2))
	var r: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i(1, 0), 3, ImbalanceField.new([], []))
	_check("空地推 3 格：moved=3（%d）" % int(r["moved"]), int(r["moved"]) == 3)
	_check("终点 = (5,2)（%s）" % str(r["cell"]), (r["cell"] as Vector2i) == Vector2i(5, 2))
	_check("网格占用同步到 (5,2)", grid.get_cell_of(1) == Vector2i(5, 2) and grid.get_occupant(Vector2i(5, 2)) == 1)
	_check("起点占用被清空", grid.get_occupant(Vector2i(2, 2)) == -1)


func _test_wall_stops() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(2, 2))
	grid.set_cell_kind(Vector2i(4, 2), CellKind.Type.IMPASSABLE_COVER)
	var r: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i(1, 0), 4, ImbalanceField.new([], []))
	_check("撞墙即停：moved=1（%d）" % int(r["moved"]), int(r["moved"]) == 1)
	_check("停在墙前一格 (3,2)", (r["cell"] as Vector2i) == Vector2i(3, 2))
	_check("blocked 标记为真", bool(r["blocked"]))


func _test_unit_stops() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(2, 2))
	grid.place_unit(2, Vector2i(4, 2))
	var r: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i(1, 0), 4, ImbalanceField.new([], []))
	_check("撞人即停：moved=1（%d）" % int(r["moved"]), int(r["moved"]) == 1)
	_check("停在挡路单位前一格 (3,2)", (r["cell"] as Vector2i) == Vector2i(3, 2))
	_check("挡路单位仍在 (4,2)", grid.get_cell_of(2) == Vector2i(4, 2))


func _test_boundary_stops() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(9, 2))
	var r: Dictionary = Displacement.displace(grid, 1, Vector2i(9, 2), Vector2i(1, 0), 3, ImbalanceField.new([], []))
	_check("越界即停：moved=0（%d）" % int(r["moved"]), int(r["moved"]) == 0)
	_check("位置不变 (9,2)", grid.get_cell_of(1) == Vector2i(9, 2))


func _test_diagonal() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(2, 2))
	var r: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i(1, 1), 2, ImbalanceField.new([], []))
	_check("斜向位移（塔卫/撬棍用）：moved=2（%d）" % int(r["moved"]), int(r["moved"]) == 2)
	_check("斜向终点 (4,4)", (r["cell"] as Vector2i) == Vector2i(4, 4))


func _test_zero_and_invalid() -> void:
	var grid: GridState = _grid(10, 10)
	grid.place_unit(1, Vector2i(2, 2))
	var r0: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i.ZERO, 3, ImbalanceField.new([], []))
	_check("方向为零不移动", int(r0["moved"]) == 0 and grid.get_cell_of(1) == Vector2i(2, 2))
	var r1: Dictionary = Displacement.displace(grid, 1, Vector2i(2, 2), Vector2i(1, 0), 0, ImbalanceField.new([], []))
	_check("步数为 0 不移动", int(r1["moved"]) == 0 and grid.get_cell_of(1) == Vector2i(2, 2))


func _test_terrain_tactic_unchanged() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t5_terrain_ref", "grid_size": [14, 12], "seed": 21,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"},
			{"unit_id": 4, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	_check("地形战术参考场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var alyosha: UnitState = scenario.unit_by_id(1)
	alyosha.set_ap(2)
	var events: Array = []
	var action: TerrainTacticAction = TerrainTacticAction.new(
		alyosha, Vector2i(1, 0), scenario.grid, scenario.units, DeterministicRng.new(9), events,
		null, 6)
	action.step()
	var want: int = DeterministicRng.new(9).roll_int(1, 6)
	_check("地形战术仍命中 1 人", action.pushed.size() == 1)
	if action.pushed.size() == 1:
		var info: Dictionary = action.pushed[0]
		_check("与旧 RNG 同 seed 的击退格数一致（%d = %d）" % [int(info["tiles"]), want], int(info["tiles"]) == want)
		_check("伤害仍 = 实际格数×2（%d）" % int(info["damage"]), int(info["damage"]) == want * 2)
		_check("终点 = (3+want, 2)", (info["cell"] as Vector2i) == Vector2i(3 + want, 2))
		_check("事件仍带 MOVED/DAMAGE/ACTION_PERFORMED",
			_has_event(events, BattleEvent.Kind.MOVED) and _has_event(events, BattleEvent.Kind.DAMAGE_DEALT)
			and _has_event(events, BattleEvent.Kind.ACTION_PERFORMED))
	_check("地形战术仍不耗 AP", alyosha.get_ap() == 2)


func _has_event(events: Array, kind: int) -> bool:
	for e: BattleEvent in events:
		if e.kind == kind:
			return true
	return false
