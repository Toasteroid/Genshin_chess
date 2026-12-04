extends SceneTree
## 固定 seed 的决策/行为序列 parity：
##   靶子开火、AI 决策、监视触发，在 3v3 小网格与大地图网格上必须一致。
## 这里只比较「相对站位/地形」；地图本身可以不同，规则不能不同。

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 固定 seed 决策序列 parity ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()
	var small_base: Dictionary = {"a": Vector2i(2, 2), "b": Vector2i(6, 2), "c": Vector2i(2, 5),
		"target": Vector2i(6, 5)}
	var big_base: Dictionary = {"a": Vector2i(48, 45), "b": Vector2i(52, 45), "c": Vector2i(48, 40),
		"target": Vector2i(52, 42)}
	for seed_value: int in [20261204, 20261205, 20261206]:
		var small: Dictionary = _make("small", Vector2i(20, 16), small_base, seed_value, "")
		var big: Dictionary = _make("big", Vector2i(115, 90), big_base, seed_value,
			"res://data/maps/fairy_village_01.json")
		_check("seed %d 小网格装配" % seed_value, bool(small["ok"]))
		_check("seed %d 大地图装配" % seed_value, bool(big["ok"]))
		if bool(small["ok"]) and bool(big["ok"]):
			_check("seed %d AI 决策一致" % seed_value, _same_ai(small, big))
			_check("seed %d 靶子开火一致" % seed_value, _same_target(small, big))
			_check("seed %d 监视触发一致" % seed_value, _same_overwatch(small, big, seed_value))
	_finish()


func _make(label: String, size: Vector2i, base: Dictionary, seed_value: int, map_path: String) -> Dictionary:
	var target_cell: Vector2i = base["target"]
	var data: Dictionary = {
		"id": "parity_" + label, "grid_size": [size.x, size.y], "seed": seed_value,
		"units": [
			{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY",
				"cell": [base["a"].x, base["a"].y], "main_weapon": "sniper_01",
				"level1_override": {"HP": 999}},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER",
				"cell": [base["b"].x, base["b"].y], "main_weapon": "sniper_01",
				"level1_override": {"HP": 999}},
			{"unit_id": 3, "config": "linnea", "side": "PLAYER",
				"cell": [base["c"].x, base["c"].y], "main_weapon": "burst_rifle",
				"level1_override": {"HP": 999}},
		],
		"targets": [{"cell": [target_cell.x, target_cell.y], "hp": 5}],
	}
	var scenario: BattleScenario = BattleScenario.from_dict(data, _balance, _registry)
	if scenario.has_errors():
		return {"ok": false}
	if not map_path.is_empty():
		var map_data: MapData = MapData.from_json(map_path)
		if not map_data.is_clean():
			return {"ok": false}
		var grid: GridState = MapLoader.load_grid(map_data)
		if grid == null or not scenario.adopt_grid(grid):
			return {"ok": false}
	var g: GridState = scenario.grid
	# 清掉本地测试区域的地形，保留「相对站位相同」这一唯一变量。
	var min_x: int = base["a"].x - 2
	var max_x: int = base["target"].x + 2
	var min_y: int = base["c"].y - 2
	var max_y: int = base["target"].y + 2
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var cell: Vector2i = Vector2i(x, y)
			if g.is_inside(cell):
				g.set_cell_kind(cell, CellKind.Type.OPEN)
				g.clear_prop(cell)
	return {"ok": true, "scenario": scenario, "base": base, "seed": seed_value}


func _same_ai(small: Dictionary, big: Dictionary) -> bool:
	var ds: AiDecision = _ai(small)
	var db: AiDecision = _ai(big)
	return ds.kind == db.kind and ds.target_unit_id == db.target_unit_id \
		and ds.dest_cell == db.dest_cell and ds.path == db.path


func _ai(entry: Dictionary) -> AiDecision:
	var scenario: BattleScenario = entry["scenario"]
	var base: Dictionary = entry["base"]
	var actor: UnitState = scenario.unit_by_id(1)
	var target: UnitState = scenario.unit_by_id(2)
	var finder: BattlePathfinder = scenario.make_pathfinder()
	return AiBrain.decide(
		actor, Vector2i(base["a"]), scenario.main_weapon_of(1), finder, [target],
		scenario.grid, Callable(scenario.grid, "cell_kind_at"), _balance, _weights, [], [])


func _same_target(small: Dictionary, big: Dictionary) -> bool:
	var a: Dictionary = _target(small)
	var b: Dictionary = _target(big)
	return bool(a["fired"]) == bool(b["fired"]) and str(a["reason"]) == str(b["reason"]) \
		and int(a["hp"]) == int(b["hp"]) and int(a["ap"]) == int(b["ap"])


func _target(entry: Dictionary) -> Dictionary:
	var scenario: BattleScenario = entry["scenario"]
	var base: Dictionary = entry["base"]
	var actor: UnitState = scenario.unit_by_id(1)
	var cell: Vector2i = base["target"]
	var action: TargetShotAction = TargetShotAction.new(
		actor, cell, scenario.targets, [], ApEconomy.free_action(), "main",
		scenario.main_weapon_of(1), scenario.grid.get_cell_of(1),
		Callable(scenario.grid, "cell_kind_at"))
	var reason: String = action.validate()
	action.step()
	return {"fired": action.fired, "reason": reason, "hp": scenario.targets.hp(cell),
		"ap": actor.get_ap()}


func _same_overwatch(small: Dictionary, big: Dictionary, seed_value: int) -> bool:
	return _overwatch(small, seed_value) == _overwatch(big, seed_value)


func _overwatch(entry: Dictionary, seed_value: int) -> bool:
	var scenario: BattleScenario = entry["scenario"]
	var base: Dictionary = entry["base"]
	var shooter: UnitState = scenario.unit_by_id(3)
	var mover: UnitState = scenario.unit_by_id(1)
	shooter.set_on_overwatch(true)
	var module: OverwatchModule = OverwatchModule.new(
		shooter, scenario.main_weapon_of(3), scenario.grid, _balance,
		DeterministicRng.new(seed_value), Callable(scenario, "unit_by_id"), [])
	var from_cell: Vector2i = base["a"]
	var ctx: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, mover.unit_id, from_cell, from_cell + Vector2i(1, 0))
	return module.can_trigger(ctx)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
