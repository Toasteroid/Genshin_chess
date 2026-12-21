extends SceneTree
## T7 马克西姆·科兹耶夫：撬棍打击 / 竖中指（成功率/嘲讽移动/闪避+60%）/ 借机攻击（MOVE_TILE_PRE 反应）。
## 口径见 DECISIONS 一一四（用户 2026-12-19 确认）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const TargetState = preload("res://scripts/core/target_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatEvasion = preload("res://scripts/systems/combat/evasion.gd")
const CombatFireService = preload("res://scripts/core/combat_fire_service.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CrowbarAction = preload("res://scripts/core/crowbar_action.gd")
const MiddleFingerAction = preload("res://scripts/core/middle_finger_action.gd")
const TauntMoveAction = preload("res://scripts/core/taunt_move_action.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const CharacterSkill = preload("res://scripts/systems/skills/character_skill.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const OpportunistModuleClass = preload("res://scripts/core/opportunist_module.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== T7 马克西姆 ===")
	_balance = CombatBalance.load_from()
	_test_data()
	_test_crowbar()
	_test_middle_finger()
	_test_taunt_move()
	_test_evasion_bonus()
	_test_opportunist()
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


func _unit(p_id: int, p_side: int, hp: int = 30, extra: Dictionary = {}) -> UnitState:
	var config: Dictionary = {
		"id": "t7_max_%d" % p_id,
		"level1": {"HP": hp, "SPEED": 6, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.15, "STRIKE": 0.67},
		"level2": {"DEF": 2, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "sword_01", "side": "standard_pistol", "armor": null, "gear": null},
	}
	for section: String in extra.keys():
		var part: Dictionary = config[section] as Dictionary
		for key: String in (extra[section] as Dictionary).keys():
			part[key] = (extra[section] as Dictionary)[key]
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, config)
	return unit


func _test_data() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t7_max_data", "grid_size": [12, 12], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]},
			{"unit_id": 2, "config": "vesna", "side": "PLAYER", "cell": [2, 8]},
			{"unit_id": 3, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [9, 9]},
		],
	}, _balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var maxim: UnitState = scenario.unit_by_id(1)
	_check("生命 7 / STRIKE 0.67（无链锯加成）", maxim.get_max_hp() == 7 and absf(maxim.attributes.get_final(AttributeSet.STRIKE) - 0.67) < 0.001)
	_check("主武器 = 单手剑 / 副武器 = 制式手枪",
		scenario.main_weapon_of(1).definition.id == "sword_01" and scenario.side_weapon_of(1).definition.id == "standard_pistol")
	var skills: Array = scenario.character_skills_of(1)
	var by_id: Dictionary = {}
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		by_id[str(skill.id)] = skill
	_check("3 个技能（%d）" % skills.size(), skills.size() == 3)
	_check("撬棍打击：cd2 / 结束回合 / damage 4", by_id.has("maxim_crowbar")
		and (by_id["maxim_crowbar"] as CharacterSkill).cd == 2 and (by_id["maxim_crowbar"] as CharacterSkill).ends_turn
		and (by_id["maxim_crowbar"] as CharacterSkill).damage == 4 and (by_id["maxim_crowbar"] as CharacterSkill).implemented)
	_check("借机攻击：passive / implemented", by_id.has("maxim_opportunist")
		and (by_id["maxim_opportunist"] as CharacterSkill).is_passive() and (by_id["maxim_opportunist"] as CharacterSkill).implemented)
	_check("竖中指：cd3 / 结束回合 / implemented", by_id.has("maxim_middle_finger")
		and (by_id["maxim_middle_finger"] as CharacterSkill).cd == 3 and (by_id["maxim_middle_finger"] as CharacterSkill).ends_turn
		and (by_id["maxim_middle_finger"] as CharacterSkill).implemented)
	var session = scenario.make_session()
	var found_opportunist: bool = false
	for raw: Variant in session.reaction_modules():
		var module = raw
		if str(module.definition_id) == "opportunist" and module.owner_unit() == maxim \
				and module is OpportunistModuleClass:
			found_opportunist = true
	_check("战斗开始时自动登记马克西姆的【借机攻击】被动反应模块", found_opportunist)
	var definition = scenario.reaction_registry().definition(&"opportunist")
	_check("反应定义 opportunist：passive=true / 点 MOVE_TILE_PRE",
		definition != null and definition.passive and definition.points.has(InterruptContext.Point.MOVE_TILE_PRE))


func _test_crowbar() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var caster: UnitState = _unit(1, UnitState.Side.PLAYER, 7)
	var enemy: UnitState = _unit(2, UnitState.Side.ENEMY, 30)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(6, 5))
	caster.begin_turn(2)
	var events: Array = []
	var action: CrowbarAction = CrowbarAction.new(caster, enemy, grid, _balance, [caster, enemy], events, null, "maxim_crowbar", 4)
	action.step()
	_check("撬棍打击：敌人 HP 30 → 26（4 点近战伤害）", enemy.get_hp() == 26)
	_check("撬棍打击：向后击退 1 格到 (7,5)", grid.get_cell_of(2) == Vector2i(7, 5))
	_check("撬棍打击：AP 2 → 0", caster.get_ap() == 0)
	var saw_push: bool = false
	var saw_damage: bool = false
	var saw_moved: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "crowbar_push" and e.tag == "maxim_crowbar" and e.other_id == 2:
			saw_push = true
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == 2 and absf(e.amount - 4.0) < 0.001 and e.tag == "maxim_crowbar":
			saw_damage = true
		if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 2:
			saw_moved = true
	_check("事件：crowbar_push / DAMAGE 4 / MOVED（带 skill tag）", saw_push and saw_damage and saw_moved)

	# 击退落点被占 → 击退无效但伤害照常
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(12, 12))
	var caster2: UnitState = _unit(11, UnitState.Side.PLAYER, 7)
	var enemy2: UnitState = _unit(12, UnitState.Side.ENEMY, 30)
	var ally2: UnitState = _unit(13, UnitState.Side.PLAYER, 30)
	grid2.place_unit(11, Vector2i(5, 5))
	grid2.place_unit(12, Vector2i(6, 5))
	grid2.place_unit(13, Vector2i(7, 5))
	caster2.begin_turn(2)
	var events2: Array = []
	var blocked: CrowbarAction = CrowbarAction.new(caster2, enemy2, grid2, _balance, [caster2, enemy2, ally2], events2, null, "maxim_crowbar", 4)
	blocked.step()
	var saw_blocked: bool = false
	for e: BattleEvent in events2:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "crowbar_push_blocked" and e.tag == "maxim_crowbar":
			saw_blocked = true
	_check("击退落点被占：击退无效（仍在 (6,5)）但伤害照常（HP 26）且事件 blocked",
		grid2.get_cell_of(12) == Vector2i(6, 5) and enemy2.get_hp() == 26 and not blocked.pushed and saw_blocked)

	# 斜向 / 距离 2：非法；友军：非法
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(12, 12))
	var caster3: UnitState = _unit(21, UnitState.Side.PLAYER, 7)
	var enemy3: UnitState = _unit(22, UnitState.Side.ENEMY, 30)
	grid3.place_unit(21, Vector2i(5, 5))
	grid3.place_unit(22, Vector2i(6, 6))
	caster3.begin_turn(2)
	var diag: CrowbarAction = CrowbarAction.new(caster3, enemy3, grid3, _balance, [caster3, enemy3], [], null, "maxim_crowbar", 4)
	diag.step()
	_check("撬棍打击：斜向相邻被拒（%s）且不扣 AP" % diag.rejected_reason,
		diag.rejected_reason == "not_adjacent" and caster3.get_ap() == 2)
	var ally: UnitState = _unit(23, UnitState.Side.PLAYER, 30)
	var wrong_side: CrowbarAction = CrowbarAction.new(caster3, ally, grid3, _balance, [caster3, ally], [], null, "maxim_crowbar", 4)
	wrong_side.step()
	_check("撬棍打击：友军被拒（%s）" % wrong_side.rejected_reason, wrong_side.rejected_reason == "not_enemy")


func _test_middle_finger() -> void:
	_check("成功率公式：马克西姆 WILL56 vs 友军薇斯纳 → 116% 截到 100%",
		absf(MiddleFingerAction.success_chance(56.0, 99.0, false) - 1.0) < 0.001)
	_check("成功率公式：对敌人 WILL99 → 60+56-99 = 17%",
		absf(MiddleFingerAction.success_chance(56.0, 99.0, true) - 0.17) < 0.001)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var caster: UnitState = _unit(1, UnitState.Side.PLAYER, 7, {"level1": {"WILL": 56}})
	var ally: UnitState = _unit(2, UnitState.Side.PLAYER, 30, {"level1": {"WILL": 99}})
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(5, 8))
	caster.begin_turn(2)
	var events: Array = []
	var action: MiddleFingerAction = MiddleFingerAction.new(
		caster, ally, grid, 6, DeterministicRng.new(7), events, null, "maxim_middle_finger")
	action.step()
	_check("对友军竖中指：必成功（chance=%.2f）" % action.chance, action.success and absf(action.chance - 1.0) < 0.001)
	_check("目标挂嘲讽标记（source=1 / label）", ally.has_taunt()
		and int(ally.taunt().get("source_id", -1)) == 1 and str(ally.taunt().get("label", "")) == "maxim_middle_finger")
	_check("马克西姆获得「下 1 次攻击闪避 +60%」", absf(caster.evasion_next_attack_bonus() - 0.60) < 0.001)
	_check("AP 2 → 0", caster.get_ap() == 0)
	var saw_ok: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "taunt_ok" and e.tag == "maxim_middle_finger" and e.other_id == 2:
			saw_ok = true
	_check("事件：taunt_ok（other=目标，tag=skill_id）", saw_ok)

	# 副武器射程外：4 格内？制式手枪射程 6；放到 7 格外
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(16, 12))
	var caster2: UnitState = _unit(11, UnitState.Side.PLAYER, 7, {"level1": {"WILL": 56}})
	var enemy2: UnitState = _unit(12, UnitState.Side.ENEMY, 30)
	grid2.place_unit(11, Vector2i(2, 5))
	grid2.place_unit(12, Vector2i(9, 5))
	caster2.begin_turn(2)
	var far: MiddleFingerAction = MiddleFingerAction.new(
		caster2, enemy2, grid2, 6, DeterministicRng.new(7), [], null, "maxim_middle_finger")
	far.step()
	_check("竖中指：超出副武器射程 6 格被拒（%s）且不扣 AP" % far.rejected_reason,
		far.rejected_reason == "out_of_range" and caster2.get_ap() == 2 and not enemy2.has_taunt())

	# 对敌人成功（WILL 0 → 116% 必成功）
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(12, 12))
	var caster3: UnitState = _unit(21, UnitState.Side.PLAYER, 7, {"level1": {"WILL": 56}})
	var enemy3: UnitState = _unit(22, UnitState.Side.ENEMY, 30, {"level1": {"WILL": 0}})
	grid3.place_unit(21, Vector2i(5, 5))
	grid3.place_unit(22, Vector2i(6, 5))
	caster3.begin_turn(2)
	var events3: Array = []
	var enemy_action: MiddleFingerAction = MiddleFingerAction.new(
		caster3, enemy3, grid3, 6, DeterministicRng.new(3), events3, null, "maxim_middle_finger")
	enemy_action.step()
	_check("对敌人（WILL 0）竖中指：成功且挂嘲讽", enemy_action.success and enemy3.has_taunt())


func _test_taunt_move() -> void:
	# 会话级：目标下个自己回合开始前强制移动到马克西姆周围最近空格
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var source: UnitState = _unit(1, UnitState.Side.PLAYER, 7, {"level1": {"MOTIVE": 100}})
	var target: UnitState = _unit(2, UnitState.Side.PLAYER, 30, {"level1": {"MOTIVE": 200}})
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(5, 8))
	var session: BattleSession = BattleSession.new()
	session.setup(grid, [source, target], _balance, DeterministicRng.new(1))
	session.begin()
	target.set_taunt(1, "maxim_middle_finger")
	session.advance()
	_check("目标回合开始前强制移动到马克西姆周围最近空格 (5,6)（实际 %s）" % str(grid.get_cell_of(2)),
		grid.get_cell_of(2) == Vector2i(5, 6))
	_check("嘲讽标记已消耗；没有扣目标的 AP（%d）" % target.get_ap(), not target.has_taunt() and target.get_ap() == 2)
	var events: Array = session.drain_events()
	var saw_move: bool = false
	var saw_moved_event: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "taunt_move" and e.unit_id == 2 and e.other_id == 1 and e.tag == "maxim_middle_finger":
			saw_move = true
		if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 2:
			saw_moved_event = true
	_check("事件：MOVED(target) + taunt_move（tag=skill_id）", saw_move and saw_moved_event)

	# 没有合法空格：不移动、留日志、清标记
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(12, 12))
	var src2: UnitState = _unit(11, UnitState.Side.PLAYER, 7)
	var tgt2: UnitState = _unit(12, UnitState.Side.PLAYER, 30)
	var ring: Array = [src2, tgt2]
	grid2.place_unit(11, Vector2i(5, 5))
	grid2.place_unit(12, Vector2i(5, 9))
	var ring_id: int = 20
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var blocker: UnitState = _unit(ring_id, UnitState.Side.PLAYER, 30)
			grid2.place_unit(ring_id, Vector2i(5 + dx, 5 + dy))
			ring.append(blocker)
			ring_id += 1
	tgt2.set_taunt(11, "maxim_middle_finger")
	var events2: Array = []
	var move_action: TauntMoveAction = TauntMoveAction.new(tgt2, ring, grid2, events2)
	move_action.step()
	var saw_blocked: bool = false
	for e: BattleEvent in events2:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "taunt_move_blocked":
			saw_blocked = true
	_check("嘲讽者周围 8 格全被占：不移动、留 blocked 事件、清标记",
		not move_action.moved and grid2.get_cell_of(12) == Vector2i(5, 9) and not tgt2.has_taunt() and saw_blocked)


func _test_evasion_bonus() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t7_max_evasion", "grid_size": [12, 12], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [5, 5]},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [8, 5], "main_weapon": "fatui_rifle"},
		],
	}, _balance, registry)
	var session = scenario.make_session()
	var maxim: UnitState = scenario.unit_by_id(1)
	var attacker: UnitState = scenario.unit_by_id(2)
	var weapon = scenario.main_weapon_of(2)
	var cell_kind_of: Callable = Callable(scenario.grid, "cell_kind_at")
	var def_pen: float = weapon.definition.def_pen
	var evade_base: float = CombatEvasion.evasion_multiplier(2.0, 0.0, def_pen,
		_balance.defense_softness, _balance.evasion_min, _balance.evasion_max)
	var evade_boost: float = CombatEvasion.evasion_multiplier(2.0, 0.0, def_pen,
		_balance.defense_softness, _balance.evasion_min, _balance.evasion_max, 0.60)
	maxim.grant_next_attack_evasion(0.60)
	var result1 = CombatFireService.resolve_unit(attacker, maxim, weapon,
		scenario.grid.get_cell_of(2), scenario.grid.get_cell_of(1), false, cell_kind_of,
		_balance, DeterministicRng.new(11), false)
	_check("闪避 +60%% 计入命中链（%.3f → %.3f）" % [evade_base, evade_boost],
		result1.rejected_reason.is_empty() and evade_boost < evade_base
		and absf(result1.chain.evasion_multiplier - evade_boost) < 0.001)
	_check("下 1 次攻击后消耗闪避加成（%s）" % str(maxim.evasion_next_attack_bonus()),
		absf(maxim.evasion_next_attack_bonus()) < 0.001)
	var result2 = CombatFireService.resolve_unit(attacker, maxim, weapon,
		scenario.grid.get_cell_of(2), scenario.grid.get_cell_of(1), false, cell_kind_of,
		_balance, DeterministicRng.new(11), false)
	_check("第 2 次攻击恢复基础闪避（%.3f）" % result2.chain.evasion_multiplier,
		absf(result2.chain.evasion_multiplier - evade_base) < 0.001)


func _test_opportunist() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t7_opportunist", "grid_size": [12, 12], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [5, 5]},
			{"unit_id": 2, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [6, 5], "main_weapon": "fatui_rifle"},
		],
	}, _balance, registry)
	_check("借机攻击场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session = scenario.make_session()
	session.advance()
	_check("轮到马克西姆", session.current_unit() != null and session.current_unit().unit_id == 1)
	session.end_turn()
	session.advance()
	_check("轮到敌人（u2）", session.current_unit() != null and session.current_unit().unit_id == 2)
	session.drain_events()
	var enemy: UnitState = scenario.unit_by_id(2)
	var hp_before: int = enemy.get_hp()
	var moved_cells: Array = []
	var on_enter: Callable = func(uid: int, cell: Vector2i) -> void:
		movement_cells_append(moved_cells, cell)
		scenario.grid.place_unit(uid, cell)
	var is_alive: Callable = func(uid: int) -> bool:
		var u: UnitState = scenario.unit_by_id(uid)
		return u != null and u.is_active()
	var cost: ApEconomy.Cost = ApEconomy.move_cost(1, enemy.attributes.get_final_int(AttributeSet.SPEED))
	var move: MoveAction = MoveAction.new(
		enemy.unit_id, [Vector2i(7, 5)] as Array[Vector2i], on_enter, is_alive,
		enemy.attributes.get_final(AttributeSet.MOTIVE), cost, Callable(enemy, "spend_ap"))
	_check("提交敌人主动离开相邻 4 格的移动", session.submit(move))
	session.advance()
	var events: Array = session.drain_events()
	var saw_action: bool = false
	var saw_trigger: bool = false
	var shots: int = 0
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.tag == "opportunist" and e.text == "attack" and e.unit_id == 1 and e.other_id == 2:
			saw_action = true
		if e.kind == BattleEvent.Kind.OVERWATCH_TRIGGERED and e.text == "opportunist" and e.unit_id == 1 and e.other_id == 2:
			saw_trigger = true
		if e.kind == BattleEvent.Kind.SHOT_RESOLVED and e.unit_id == 1 and e.other_id == 2:
			shots += 1
	_check("借机攻击在离开前触发：ACTION(attack, tag=opportunist) + OVERWATCH_TRIGGERED(opportunist) + SHOT_RESOLVED",
		saw_action and saw_trigger and shots >= 1)
	_check("敌人最终完成移动（可死但默认存活）：HP %d → %d / 位置 %s" % [hp_before, enemy.get_hp(), str(scenario.grid.get_cell_of(2))],
		(scenario.grid.get_cell_of(2) == Vector2i(7, 5)) or enemy.is_dead())
	_check("借机攻击 0 AP：敌人只扣了移动 1 AP（2 → %d）" % enemy.get_ap(), enemy.get_ap() == 1)


func movement_cells_append(list: Array, cell: Vector2i) -> void:
	list.append(cell)
