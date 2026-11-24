extends SceneTree
## 治疗目标选择（玩家）+ AI 用绷带的验收。
##
## 玩家口径（用户 2026-11-24）：点绷带后**必须选一个友方目标或自己**；点敌人无效；点谁治谁。
## AI 口径：自己血量 < 50% 先自救；自己健康时，救 8 格内「绷带已经用掉、仍然低于 50%」的队友。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== 治疗目标选择 + AI 用绷带 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_test_selection_state()
	_test_click_router()
	_test_catalog_availability()
	_test_ai_heal()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 选中状态
func _test_selection_state() -> void:
	var selection: SelectionState = SelectionState.new()
	selection.begin_heal_target(7, &"bandage_aid")
	_check("进入 HEAL_TARGET 模式", selection.mode == SelectionState.Mode.HEAL_TARGET)
	_check("记住治疗者", selection.selected_unit_id == 7)
	_check("记住正在施放的技能", selection.pending_skill_id == &"bandage_aid")
	selection.clear()
	_check("取消后回到 NONE", selection.mode == SelectionState.Mode.NONE)
	_check("取消后清掉待施放技能", selection.pending_skill_id == &"")
	
	var ally: UnitState = _unit(1, UnitState.Side.PLAYER, 40)
	var enemy: UnitState = _unit(2, UnitState.Side.ENEMY, 40)
	var downed: UnitState = _unit(3, UnitState.Side.PLAYER, 40)
	downed.enter_downed(3)
	_check("友方可以被治疗", SelectionState.can_heal(ally, UnitState.Side.PLAYER))
	_check("自己可以被治疗", SelectionState.can_heal(ally, ally.side))
	_check("敌人不能被治疗", not SelectionState.can_heal(enemy, UnitState.Side.PLAYER))
	_check("倒地队友不能被治疗（R-15 只能撤）", not SelectionState.can_heal(downed, UnitState.Side.PLAYER))


# ---------------------------------------------------------------- ② 点击路由
func _test_click_router() -> void:
	# 用**真实**场景配置（unit_by_id 依赖装配时建的索引，手搓 scenario 查不到）
	var scenario: BattleScenario = BattleScenario.from_json(
		"res://data/battles/skirmish_3v3.json", _balance, _weapons)
	_check("场景装配无错：%s" % str(scenario.errors), scenario.errors.is_empty())
	var grid: GridState = scenario.grid
	var healer: UnitState = scenario.unit_by_id(1)
	var ally: UnitState = scenario.unit_by_id(2)
	var enemy: UnitState = scenario.unit_by_id(12)
	_check("拿到我方两人与一个敌人", healer != null and ally != null and enemy != null)
	if healer == null or ally == null or enemy == null:
		return
	var selection: SelectionState = SelectionState.new()
	selection.begin_heal_target(healer.unit_id, &"bandage_aid")

	var on_ally: ClickRouter.Result = ClickRouter.decide(
		grid.get_cell_of(ally.unit_id), grid, scenario, selection, null)
	_check("点友方 -> HEAL_TARGET（%s）" % ClickRouter.pick_name(on_ally.pick),
		on_ally.pick == ClickRouter.Pick.HEAL_TARGET and on_ally.unit_id == ally.unit_id)
	var on_self: ClickRouter.Result = ClickRouter.decide(
		grid.get_cell_of(healer.unit_id), grid, scenario, selection, null)
	_check("点自己 -> HEAL_TARGET（%s）" % ClickRouter.pick_name(on_self.pick),
		on_self.pick == ClickRouter.Pick.HEAL_TARGET and on_self.unit_id == healer.unit_id)
	var on_enemy: ClickRouter.Result = ClickRouter.decide(
		grid.get_cell_of(enemy.unit_id), grid, scenario, selection, null)
	_check("点敌人 -> HEAL_INVALID（不能治疗敌人，%s）" % ClickRouter.pick_name(on_enemy.pick),
		on_enemy.pick == ClickRouter.Pick.HEAL_INVALID)
	var empty_cell: Vector2i = Vector2i(-1, -1)
	for y: int in grid.get_grid_size().y:
		for x: int in grid.get_grid_size().x:
			if grid.get_occupant(Vector2i(x, y)) < 0:
				empty_cell = Vector2i(x, y)
				break
		if empty_cell.x >= 0:
			break
	var on_empty: ClickRouter.Result = ClickRouter.decide(empty_cell, grid, scenario, selection, null)
	_check("点空地 -> CLEAR（取消，%s）" % ClickRouter.pick_name(on_empty.pick),
		on_empty.pick == ClickRouter.Pick.CLEAR)


# ---------------------------------------------------------------- ③ 技能栏可用性
func _test_catalog_availability() -> void:
	var world: Dictionary = _world()
	var healer: UnitState = world["healer"] as UnitState
	var ally: UnitState = world["ally"] as UnitState
	healer.begin_turn(2)
	var entry: SkillCatalog.Entry = _heal_entry(healer)
	_check("拿到治疗条目", entry != null)
	if entry == null:
		return
	var units: Array = (world["scenario"] as BattleScenario).units
	var nobody: Dictionary = SkillCatalog.availability_of(entry, healer, null, null, units)
	_check("谁都没受伤 -> 不可用（%s）" % nobody.reason, not bool(nobody.enabled))
	ally.apply_damage(3.0)
	var by_ally: Dictionary = SkillCatalog.availability_of(entry, healer, null, null, units)
	_check("自己满血但有受伤队友 -> 可用", bool(by_ally.enabled))


# ---------------------------------------------------------------- ④ AI 用绷带
func _test_ai_heal() -> void:
	# ① 自己残血 -> 自救
	var w1: Dictionary = _world()
	var healer1: UnitState = w1["healer"] as UnitState
	healer1.apply_damage(float(healer1.get_max_hp()) * 0.6)
	_check("前提：自己血量已低于 50%（%d/%d）" % [healer1.get_hp(), healer1.get_max_hp()],
		_ratio(healer1) < 0.5)
	var d1: AiDecision = _decide(w1)
	_check("AI 自救（%s）" % AiDecision.kind_name(d1.kind), d1.kind == AiDecision.Kind.HEAL)
	_check("自救的目标是自己", d1.target_unit_id == healer1.unit_id)
	_check("原因可读（%s）" % d1.reason, d1.reason == "heal_self")
	
	# ② 自己健康 + 队友绷带用掉且残血 -> 救队友
	var w2: Dictionary = _world()
	var healer2: UnitState = w2["healer"] as UnitState
	var ally2: UnitState = w2["ally"] as UnitState
	ally2.consume_skill_use(&"bandage_aid")   # 队友自己的绷带已经用掉
	ally2.apply_damage(float(ally2.get_max_hp()) * 0.6)
	var d2: AiDecision = _decide(w2)
	_check("自己健康时救队友（%s）" % AiDecision.kind_name(d2.kind),
		d2.kind == AiDecision.Kind.HEAL and d2.reason == "heal_ally")
	_check("治疗对象是那个队友", d2.target_unit_id == ally2.unit_id)
	
	# ③ 队友自己还有绷带 -> 不抢（让他自救）
	var w3: Dictionary = _world()
	(w3["ally"] as UnitState).apply_damage(float((w3["ally"] as UnitState).get_max_hp()) * 0.6)
	var d3: AiDecision = _decide(w3)
	_check("队友还有绷带时不抢着治（%s）" % (AiDecision.kind_name(d3.kind) if d3 != null else "null"),
		d3 == null or d3.kind != AiDecision.Kind.HEAL)
	
	# ④ 队友太远（超过 8 格）-> 不治
	var w4: Dictionary = _world()
	var ally4: UnitState = w4["ally"] as UnitState
	var grid4: GridState = w4["grid"] as GridState
	ally4.consume_skill_use(&"bandage_aid")
	ally4.apply_damage(float(ally4.get_max_hp()) * 0.6)
	grid4.place_unit(ally4.unit_id, Vector2i(12, 1))   # 与治疗者相距 10 格
	var d4: AiDecision = _decide(w4)
	_check("超出 8 格的队友不治（%s）" % (AiDecision.kind_name(d4.kind) if d4 != null else "null"),
		d4 == null or d4.kind != AiDecision.Kind.HEAL)
	
	# ⑤ 没有绷带 -> 不会治疗
	var w5: Dictionary = _world()
	var healer5: UnitState = w5["healer"] as UnitState
	healer5.apply_damage(float(healer5.get_max_hp()) * 0.6)
	healer5.consume_skill_use(&"bandage_aid")
	var d5: AiDecision = _decide(w5)
	_check("绷带用完后 AI 不再治疗（%s）" % (AiDecision.kind_name(d5.kind) if d5 != null else "null"),
		d5 == null or d5.kind != AiDecision.Kind.HEAL)


# ---------------------------------------------------------------- 辅助
func _world() -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(16, 4))
	for y: int in 4:
		for x: int in 16:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	var healer: UnitState = _unit(1, UnitState.Side.PLAYER, 40)
	var ally: UnitState = _unit(2, UnitState.Side.PLAYER, 40)
	var enemy: UnitState = _unit(9, UnitState.Side.ENEMY, 40)
	_grant_bandage(healer)
	_grant_bandage(ally)
	grid.place_unit(1, Vector2i(2, 1))
	grid.place_unit(2, Vector2i(4, 1))
	grid.place_unit(9, Vector2i(8, 1))
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var scenario: BattleScenario = BattleScenario.new()
	scenario.grid = grid
	scenario.units = [healer, ally, enemy]
	healer.begin_turn(2)
	ally.begin_turn(2)
	return {"grid": grid, "scenario": scenario, "healer": healer, "ally": ally, "enemy": enemy}


func _decide(world: Dictionary) -> AiDecision:
	var grid: GridState = world["grid"] as GridState
	var healer: UnitState = world["healer"] as UnitState
	var ally: UnitState = world["ally"] as UnitState
	var enemy: UnitState = world["enemy"] as UnitState
	var pathfinder: BattlePathfinder = BattlePathfinder.new()
	pathfinder.setup(grid, func(_unit_id: int) -> bool: return true)
	return AiBrain.decide(
		healer, grid.get_cell_of(healer.unit_id), _weapons.create_state("bow_01"),
		pathfinder, [enemy], grid, Callable(grid, "cell_kind_at"), _balance,
		AiWeights.load_from(), [healer, ally])


func _grant_bandage(unit: UnitState) -> void:
	unit.grant_skill(&"bandage_aid", {
		"kind": "heal", "amount": 2, "uses_per_battle": 1, "ap_cost": 1,
		"ends_turn": false, "label": "使用绷带", "icon": "res://assets/ui/button/bandage_aid.png",
		"deny_when_full": "血量已满，不需要包扎",
	})


func _heal_entry(unit: UnitState) -> SkillCatalog.Entry:
	var registry: EquipmentRegistry = EquipmentRegistry.new()
	registry.load_all()
	var entries: Array[SkillCatalog.Entry] = SkillCatalog.granted_entries(unit, registry)
	return entries[0] if entries.size() > 0 else null


func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.9, "STRIKE": 0.5, "SPEED": 4},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _ratio(unit: UnitState) -> float:
	return float(unit.get_hp()) / float(maxi(1, unit.get_max_hp()))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
