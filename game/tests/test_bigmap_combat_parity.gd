extends SceneTree
## 大地图 vs 3v3：同一套单位/武器/相对站位/地形输入，战斗结算必须一致。
## 目的：证明地图只是 GridState 提供者，不改变战斗行为。

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


func _initialize() -> void:
	print("=== 大地图 / 3v3 战斗行为对拍 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_check("大地图数据读取", MapData.from_json("res://data/maps/fairy_village_01.json").is_clean())
	# 3v3 旧场景没有 layers，用装配网格；大地图用 MapLoader。

	var scenarios: Array = []
	scenarios.append(_scenario("skirmish", Vector2i(16, 10), Vector2i(2, 2), Vector2i(6, 2),
		"", Vector2i(2, 2), Vector2i(6, 2)))
	scenarios.append(_scenario("bigmap", Vector2i(115, 90), Vector2i(48, 45), Vector2i(52, 45),
		"res://data/maps/fairy_village_01.json", Vector2i(48, 45), Vector2i(52, 45)))

	# 开阔地
	_normalize(scenarios, 0, -1)
	var open_small: Dictionary = _fire(scenarios[0], 20261204)
	var open_big: Dictionary = _fire(scenarios[1], 20261204)
	_check("开阔地结果一致", _same(open_small, open_big))
	_check("开阔地命中链一致（%.4f / %.4f）" % [open_small.hit, open_big.hit],
		is_equal_approx(float(open_small.hit), float(open_big.hit)))
	_check("开阔地命中/伤害一致（%s / %s）" % [str(open_small.hits), str(open_big.hits)],
		open_small.hits == open_big.hits and open_small.damage == open_big.damage)

	# 目标旁掩体（同一相对格）
	_normalize(scenarios, 0, 1)
	var cover_small: Dictionary = _fire(scenarios[0], 20261205)
	var cover_big: Dictionary = _fire(scenarios[1], 20261205)
	_check("掩体结果一致", _same(cover_small, cover_big))
	_check("掩体闪避加成一致（%.4f / %.4f）" % [cover_small.cover, cover_big.cover],
		is_equal_approx(float(cover_small.cover), float(cover_big.cover)))

	# 中间不可通过掩体：两边都必须拒绝同一原因
	_normalize(scenarios, 1, -1)
	var los_small: Dictionary = _fire(scenarios[0], 20261206)
	var los_big: Dictionary = _fire(scenarios[1], 20261206)
	_check("无 LoS 地图无关地拒绝（%s / %s）" % [los_small.reason, los_big.reason],
		not los_small.legal and not los_big.legal and los_small.reason == los_big.reason)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _scenario(_label: String, _size: Vector2i, _a: Vector2i, _b: Vector2i,
		map_path: String, spawn_a: Vector2i, spawn_b: Vector2i) -> Dictionary:
	var data: Dictionary = {
		"id": _label, "grid_size": [_size.x, _size.y], "seed": 20261204,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [spawn_a.x, spawn_a.y],
				"main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY",
				"cell": [spawn_b.x, spawn_b.y], "main_weapon": "sniper_01",
				"level1_override": {"HP": 999}},
		],
	}
	var scenario: BattleScenario = BattleScenario.from_dict(data, _balance, _registry)
	var grid: GridState = scenario.grid
	if not map_path.is_empty():
		var map_data: MapData = MapData.from_json(map_path)
		grid = MapLoader.load_grid(map_data)
		_check("%s 地图格生成" % _label, grid != null)
	# 测试只看战斗行为，不受靶子耐久/死亡影响（通过场景配置注入，不直写私有字段）。
	# 两边使用同一套相对地形：先清出开阔地。
	for y: int in range(spawn_a.y - 1, spawn_b.y + 2):
		for x: int in range(spawn_a.x - 1, spawn_b.x + 2):
			if grid.is_inside(Vector2i(x, y)):
				grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
				grid.clear_prop(Vector2i(x, y))
	# 大地图用外部地图网格替换；3v3 用装配网格。
	if not map_path.is_empty():
		_check("%s adopt_grid" % _label, scenario.adopt_grid(grid))
	else:
		_check("%s 使用装配网格" % _label, scenario.grid != null)
	return {"scenario": scenario, "a": spawn_a, "b": spawn_b, "label": _label}


func _normalize(scenarios: Array, middle_kind: int, cover_offset: int) -> void:
	for entry: Dictionary in scenarios:
		var scenario: BattleScenario = entry["scenario"]
		var a: Vector2i = entry["a"]
		var b: Vector2i = entry["b"]
		var middle: Vector2i = Vector2i((a.x + b.x) / 2, a.y)
		if middle_kind >= 0:
			scenario.grid.set_cell_kind(middle, CellKind.Type.IMPASSABLE_COVER if middle_kind == 1 else middle_kind)
		if cover_offset >= 0:
			var cover: Vector2i = b + Vector2i(-cover_offset, 0)
			if scenario.grid.is_inside(cover):
				scenario.grid.set_cell_kind(cover, CellKind.Type.PASSABLE_COVER)
				scenario.grid.clear_prop(cover)


func _fire(entry: Dictionary, seed_value: int) -> Dictionary:
	var scenario: BattleScenario = entry["scenario"]
	var attacker: UnitState = scenario.unit_by_id(1)
	var defender: UnitState = scenario.unit_by_id(2)
	var weapon: WeaponState = scenario.main_weapon_of(1)
	var events: Array = []
	var action: AttackAction = AttackAction.new(
		attacker, defender, weapon,
		scenario.grid.get_cell_of(1), scenario.grid.get_cell_of(2), false,
		Callable(scenario.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(seed_value), events, ApEconomy.free_action(), false)
	action.step()
	var result: AttackResolver.VolleyResult = action.result
	if result == null or not result.rejected_reason.is_empty():
		return {"legal": false, "reason": result.rejected_reason if result != null else action.rejected_reason,
			"hit": 0.0, "cover": 0.0, "hits": 0, "damage": 0}
	var kinds: Array[String] = []
	for event: BattleEvent in events:
		kinds.append(BattleEvent.kind_name(event.kind))
	return {"legal": true, "reason": "", "hit": result.chain.shot_chance,
		"cover": result.chain.cover_bonus, "hits": result.any_hit,
		"damage": result.total_hp_damage, "kinds": kinds}


func _same(a: Dictionary, b: Dictionary) -> bool:
	return bool(a.legal) == bool(b.legal) and str(a.reason) == str(b.reason) \
		and is_equal_approx(float(a.hit), float(b.hit)) \
		and is_equal_approx(float(a.cover), float(b.cover)) \
		and int(a.damage) == int(b.damage) and bool(a.hits) == bool(b.hits)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
