extends SceneTree
## T7 安妮西娅·戈布诺夫四世：数据 + 链锯被动 + 翔坠（飞起/下回合落击）+ 大风车（直线扫掠）+ 几何。
## 口径见 DECISIONS 一一四（用户 2026-12-19 确认）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const TargetState = preload("res://scripts/core/target_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatDamage = preload("res://scripts/systems/combat/damage.gd")
const SkillGeometry = preload("res://scripts/core/skill_geometry.gd")
const SlamChargeAction = preload("res://scripts/core/slam_charge_action.gd")
const SlamStrikeAction = preload("res://scripts/core/slam_strike_action.gd")
const WhirlwindAction = preload("res://scripts/core/whirlwind_action.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const CharacterSkill = preload("res://scripts/systems/skills/character_skill.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== T7 安妮西娅 ===")
	_balance = CombatBalance.load_from()
	_test_data()
	_test_geometry()
	_test_slam_strike()
	_test_slam_session_flow()
	_test_whirlwind()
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
		"id": "t7_ana_%d" % p_id,
		"level1": {"HP": hp, "SPEED": 6, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "sword_01", "side": "", "armor": null, "gear": null},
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
		"id": "t7_ana_data", "grid_size": [12, 12], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [2, 2]},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [9, 9]},
		],
	}, _balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var anisya: UnitState = scenario.unit_by_id(1)
	_check("生命 5（%d）" % anisya.get_max_hp(), anisya.get_max_hp() == 5)
	_check("主武器 = 单手剑（%s）" % scenario.main_weapon_of(1).definition.id,
		scenario.main_weapon_of(1).definition.id == "sword_01")
	_check("副武器 = 制式手枪（%s）" % scenario.side_weapon_of(1).definition.id,
		scenario.side_weapon_of(1).definition.id == "standard_pistol")
	_check("链锯被动：STRIKE 0.54 + 0.35 = 0.89（实际 %.2f）" % anisya.attributes.get_final(AttributeSet.STRIKE),
		absf(anisya.attributes.get_final(AttributeSet.STRIKE) - 0.89) < 0.001 and anisya.has_passive("chainsaw"))
	var skills: Array = scenario.character_skills_of(1)
	_check("3 个技能（%d）" % skills.size(), skills.size() == 3)
	var by_id: Dictionary = {}
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		by_id[str(skill.id)] = skill
	_check("链锯 passive / +0.35", by_id.has("anisya_chainsaw") and (by_id["anisya_chainsaw"] as CharacterSkill).is_passive())
	_check("翔坠：cd4 / 2或1 AP / 结束回合 / radius 2.65 / damage 14 / 飞行循环特效",
		by_id.has("anisya_slam") and (by_id["anisya_slam"] as CharacterSkill).cd == 4
		and (by_id["anisya_slam"] as CharacterSkill).ap_cost == 1 and (by_id["anisya_slam"] as CharacterSkill).ends_turn
		and absf((by_id["anisya_slam"] as CharacterSkill).radius - 2.65) < 0.001
		and (by_id["anisya_slam"] as CharacterSkill).damage == 14
		and (by_id["anisya_slam"] as CharacterSkill).flying_effect)
	_check("大风车：cd4 / 结束回合 / radius 1.0 / max_distance 5.0 / damage 6",
		by_id.has("anisya_whirlwind") and (by_id["anisya_whirlwind"] as CharacterSkill).cd == 4
		and (by_id["anisya_whirlwind"] as CharacterSkill).ends_turn
		and absf((by_id["anisya_whirlwind"] as CharacterSkill).radius - 1.0) < 0.001
		and absf((by_id["anisya_whirlwind"] as CharacterSkill).max_distance - 5.0) < 0.001
		and (by_id["anisya_whirlwind"] as CharacterSkill).damage == 6)
	_check("全部技能已实现", (by_id["anisya_chainsaw"] as CharacterSkill).implemented
		and (by_id["anisya_slam"] as CharacterSkill).implemented
		and (by_id["anisya_whirlwind"] as CharacterSkill).implemented)


func _test_geometry() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var cells: Array[Vector2i] = SkillGeometry.cells_in_circle(Vector2(5, 5), 2.65, grid)
	_check("翔坠范围（圆与方格相交 <2.65）= 37 格（实际 %d）" % cells.size(), cells.size() == 37)
	_check("(7,7) 斜向 2 格包含（最近点 2.12）", cells.has(Vector2i(7, 7)))
	_check("(2,6) 侧向 3 格包含（最近点 2.55）", cells.has(Vector2i(2, 6)))
	_check("(8,5) 直线 3 格包含（最近点 2.5）", cells.has(Vector2i(8, 5)))
	_check("(8,7) 斜向 (3,2) 不含（最近点 2.915）", not cells.has(Vector2i(8, 7)))
	_check("(9,5) 直线 4 格不含（最近点 3.5）", not cells.has(Vector2i(9, 5)))
	_check("(8,8) 对角 (3,3) 不含（最近点 3.54）", not cells.has(Vector2i(8, 8)))
	_check("圆半径 1 以格心为圆 = 3x3（9 格）", SkillGeometry.cells_in_circle(Vector2(5, 5), 1.0, grid).size() == 9)
	var checks: Array[Vector2] = SkillGeometry.sweep_checks(Vector2i(0, 0), Vector2i(5, 0))
	_check("位移 5.0：起点 + 1..5 + 终点额外 = 7 个判定（实际 %d）" % checks.size(), checks.size() == 7)
	_check("终点整点连续判定两次（最后两点都是 (5,0)）",
		checks[5].is_equal_approx(Vector2(5, 0)) and checks[6].is_equal_approx(Vector2(5, 0)))
	var checks2: Array[Vector2] = SkillGeometry.sweep_checks(Vector2i(0, 0), Vector2i(2, 1))
	_check("位移 sqrt(5)≈2.236：起点 + 1.0 + 2.0 + 终点 = 4 个判定（实际 %d）" % checks2.size(), checks2.size() == 4)
	# 终点合法性
	var test_grid: GridState = GridState.new()
	test_grid.set_grid_size(Vector2i(12, 12))
	test_grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	test_grid.place_unit(2, Vector2i(2, 4))
	var ends: Array[Vector2i] = SkillGeometry.endpoint_cells(Vector2i(2, 2), 5.0, test_grid)
	_check("终点：直线 5 格 (7,2) 被 (3,2) 墙挡住 → 非法", not ends.has(Vector2i(7, 2)))
	_check("终点：直线 5 格 (2,7) 畅通 → 合法", ends.has(Vector2i(2, 7)))
	_check("终点：被单位占据的 (2,4) → 非法", not ends.has(Vector2i(2, 4)))
	_check("终点：穿过单位 (2,4) 的 (2,5) 仍合法（单位不阻挡）", ends.has(Vector2i(2, 5)))
	_check("终点：欧氏 >5 的 (6,6) → 非法", not ends.has(Vector2i(6, 6)))
	_check("终点：欧氏 ≤5 的 (5,2) 被墙挡 → 非法；不经过墙的 (5,5) 合法",
		not ends.has(Vector2i(5, 2)) and ends.has(Vector2i(5, 5)))
	_check("终点不含起点自身", not ends.has(Vector2i(2, 2)))


func _test_slam_strike() -> void:
	# ① 落点候选 + 相邻 8 格范围（不分敌我：敌方与友方都吃 14；靶标也吃；范围外不受伤）
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var caster: UnitState = _unit(1, UnitState.Side.PLAYER, 30)
	var enemy: UnitState = _unit(2, UnitState.Side.ENEMY, 30)
	var ally: UnitState = _unit(3, UnitState.Side.PLAYER, 30)
	var far_enemy: UnitState = _unit(4, UnitState.Side.ENEMY, 30)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(7, 5))
	grid.place_unit(3, Vector2i(6, 6))
	grid.place_unit(4, Vector2i(9, 9))
	var targets: TargetState = TargetState.new()
	targets.setup([{"cell": [7, 6], "hp": 1}, {"cell": [10, 10], "hp": 1}])
	var candidates: Array[Vector2i] = SlamStrikeAction.landing_cells(Vector2i(5, 5), 2.65, grid, targets)
	_check("翔坠落点候选：半径 2.65 内可站立空格，排除自身/被占格/靶标格（%d 个）" % candidates.size(),
		candidates.has(Vector2i(6, 5)) and not candidates.has(Vector2i(5, 5))
		and not candidates.has(Vector2i(7, 5)) and not candidates.has(Vector2i(7, 6)))
	var adj: Array[Vector2i] = SlamStrikeAction.adjacent_cells(Vector2i(6, 5))
	_check("相邻 8 格 = 8 个且不含中心", adj.size() == 8 and not adj.has(Vector2i(6, 5)))
	caster.set_flying(1)
	caster.set_delayed_strike(2.65, 14, "anisya_slam")
	caster.set_ap(2)
	var events: Array = []
	var action: SlamStrikeAction = SlamStrikeAction.new(
		caster, Vector2i(6, 5), [caster, enemy, ally, far_enemy], targets, grid, _balance, events)
	action.step()
	_check("翔坠落地：移动到所选落点 (6,5)（%s），清飞行/待落击，AP 不变（%d）" % [
		str(grid.get_cell_of(1)), caster.get_ap()],
		grid.get_cell_of(1) == Vector2i(6, 5) and not caster.is_flying()
		and not caster.has_delayed_strike() and caster.get_ap() == 2)
	_check("相邻 8 格所有单位（不分敌我）：敌方 HP 30→16，友方 HP 30→16",
		enemy.get_hp() == 16 and ally.get_hp() == 16)
	_check("相邻 8 格外的敌人不被波及（HP 30）", far_enemy.get_hp() == 30)
	_check("相邻靶标被打碎、范围外靶标保留",
		not targets.has(Vector2i(7, 6)) and targets.has(Vector2i(10, 10)))
	var saw_hit_enemy: bool = false
	var saw_hit_ally: bool = false
	var saw_damage_enemy: bool = false
	var saw_damage_ally: bool = false
	var saw_destroy: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "slam_hit" and e.tag == "anisya_slam" and e.other_id == 2:
			saw_hit_enemy = true
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "slam_hit" and e.tag == "anisya_slam" and e.other_id == 3:
			saw_hit_ally = true
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == 2 and absf(e.amount - 14.0) < 0.001 and e.tag == "anisya_slam":
			saw_damage_enemy = true
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == 3 and absf(e.amount - 14.0) < 0.001 and e.tag == "anisya_slam":
			saw_damage_ally = true
		if e.kind == BattleEvent.Kind.TARGET_DESTROYED and e.text == "target@7,6" and e.tag == "anisya_slam":
			saw_destroy = true
	_check("事件：slam_hit ×2 + DAMAGE 14 ×2 + TARGET_DESTROYED target@7,6（都带 skill tag）",
		saw_hit_enemy and saw_hit_ally and saw_damage_enemy and saw_damage_ally and saw_destroy)
	_check("事件含 MOVED（移动至落点）与 slam_land",
		_has_kind(events, BattleEvent.Kind.MOVED) and _has_text(events, "slam_land"))

	# ② 没有可攻击敌人/靶标：仍移动落地（不吞二段），只发 slam_no_target
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(12, 12))
	var caster2: UnitState = _unit(11, UnitState.Side.PLAYER, 30)
	grid2.place_unit(11, Vector2i(5, 5))
	caster2.set_flying(1)
	caster2.set_delayed_strike(2.65, 14, "anisya_slam")
	var events2: Array = []
	var action2: SlamStrikeAction = SlamStrikeAction.new(
		caster2, Vector2i(6, 5), [caster2], TargetState.new(), grid2, _balance, events2)
	action2.step()
	_check("无目标也不吞二段：落地到 (6,5)、清飞行/待落击、slam_no_target 事件",
		grid2.get_cell_of(11) == Vector2i(6, 5) and not caster2.is_flying()
		and not caster2.has_delayed_strike() and action2.rejected_reason.is_empty()
		and _has_text(events2, "slam_no_target"))

	# ③ 非法落点（不在候选内）被拒且不落地（保留待落击，等待重新选格）
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(12, 12))
	var caster3: UnitState = _unit(21, UnitState.Side.PLAYER, 30)
	grid3.place_unit(21, Vector2i(5, 5))
	caster3.set_flying(1)
	caster3.set_delayed_strike(2.65, 14, "anisya_slam")
	var action3: SlamStrikeAction = SlamStrikeAction.new(
		caster3, Vector2i(9, 5), [caster3], TargetState.new(), grid3, _balance, [])
	action3.step()
	_check("非法落点被拒（%s）且保留待落击/飞行" % action3.rejected_reason,
		action3.rejected_reason == "invalid_landing" and grid3.get_cell_of(21) == Vector2i(5, 5)
		and caster3.is_flying() and caster3.has_delayed_strike())

	# ④ 存读档：delayed_strike / taunt / 闪避加成
	var unit: UnitState = _unit(31, UnitState.Side.PLAYER, 30)
	unit.set_delayed_strike(2.65, 14, "anisya_slam")
	unit.set_taunt(99, "maxim_middle_finger")
	unit.grant_next_attack_evasion(0.60)
	var data: Dictionary = unit.to_dict()
	var restored: UnitState = UnitState.new()
	restored.load_from_dict(data, Callable())
	_check("存读档：delayed_strike / taunt / 闪避加成完整往返",
		restored.has_delayed_strike() and absf(float(restored.delayed_strike().get("radius", 0.0)) - 2.65) < 0.001
		and restored.delayed_strike().get("label", "") == "anisya_slam"
		and restored.has_taunt() and int(restored.taunt().get("source_id", -1)) == 99
		and absf(restored.evasion_next_attack_bonus() - 0.60) < 0.001)


func _has_kind(events: Array, kind: int) -> bool:
	for e: BattleEvent in events:
		if e.kind == kind:
			return true
	return false


func _has_text(events: Array, text: String) -> bool:
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == text:
			return true
	return false


func _test_slam_session_flow() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t7_slam_flow", "grid_size": [12, 12], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5]},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [10, 10], "main_weapon": "fatui_rifle"},
		],
		"targets": [{"cell": [6, 5], "hp": 1}],
	}, _balance, registry)
	_check("翔坠流程场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session = scenario.make_session()
	session.advance()   # 到安妮西娅回合
	var caster: UnitState = session.current_unit()
	_check("轮到安妮西娅（u%d）" % (caster.unit_id if caster != null else -1), caster != null and caster.unit_id == 1)
	var charge: SlamChargeAction = SlamChargeAction.new(caster, 2.65, 14, "anisya_slam", session.event_sink())
	charge.skill_id = &"anisya_slam"
	_check("提交翔坠蓄力", session.submit(charge))
	session.advance()
	_check("蓄力后：AP 0 / 飞行中 / 待落击已登记", caster.get_ap() == 0 and caster.is_flying() and caster.has_delayed_strike())
	_check("蓄力后尚未伤害靶标（二段不再自动落击）", scenario.targets.has(Vector2i(6, 5)))
	session.end_turn()   # 结束敌人回合
	session.advance()    # 到安妮西娅下一个自己回合（等待玩家选落点）
	_check("下个自己回合开始：停在 WAITING_INPUT 等落点，不自动结算（state=%d / 靶标仍在=%s）" % [
		session.state(), str(scenario.targets.has(Vector2i(6, 5)))],
		session.state() == BattleSession.State.WAITING_INPUT and session.current_unit() == caster
		and caster.is_flying() and caster.has_delayed_strike()
		and scenario.targets.has(Vector2i(6, 5)))
	_check("新回合 AP 重置为 2（%d）", caster.get_ap() == 2)
	var events: Array = session.drain_events()
	var saw_skill: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.SKILL_USED and e.text == "anisya_slam":
			saw_skill = true
	_check("蓄力事件：SKILL_USED anisya_slam", saw_skill)
	# 玩家点击落点 (5,6)：移动到该格并打碎相邻 (6,5) 靶标；随后本回合继续可操作（AP 2）
	var landing_action: SlamStrikeAction = SlamStrikeAction.new(
		caster, Vector2i(5, 6), session.units, scenario.targets, scenario.grid, _balance, session.event_sink())
	_check("提交落点动作（点击落点后）", session.submit(landing_action))
	session.advance()
	_check("落点结算：移动到 (5,6)、靶标被打碎、落地清飞行/待落击、AP 仍 2（%d）" % caster.get_ap(),
		scenario.grid.get_cell_of(1) == Vector2i(5, 6) and not scenario.targets.has(Vector2i(6, 5))
		and not caster.is_flying() and not caster.has_delayed_strike() and caster.get_ap() == 2)
	_check("落地后仍停在 WAITING_INPUT（本回合继续可操作，state=%d）" % session.state(),
		session.state() == BattleSession.State.WAITING_INPUT and session.current_unit() == caster)
	events = session.drain_events()
	var saw_destroy: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.TARGET_DESTROYED and e.tag == "anisya_slam" and e.text == "target@6,5":
			saw_destroy = true
	_check("落点事件：TARGET_DESTROYED(target@6,5) tag=anisya_slam", saw_destroy)


func _test_whirlwind() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var caster: UnitState = _unit(1, UnitState.Side.PLAYER, 5)
	var ally: UnitState = _unit(2, UnitState.Side.PLAYER, 30)
	var enemy: UnitState = _unit(3, UnitState.Side.ENEMY, 30)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(2, Vector2i(2, 4))
	grid.place_unit(3, Vector2i(3, 5))
	var targets: TargetState = TargetState.new()
	targets.setup([{"cell": [3, 4], "hp": 1}, {"cell": [5, 5], "hp": 1}, {"cell": [2, 8], "hp": 1}])
	caster.begin_turn(2)
	var events: Array = []
	var action: WhirlwindAction = WhirlwindAction.new(
		caster, Vector2i(7, 5), grid, [caster, ally, enemy], targets, _balance, events,
		null, "anisya_whirlwind", 1.0, 5.0, 6)
	action.step()
	_check("大风车：起点 2、5.0 位移 → 7 次判定（实际 %d）" % action.checks, action.checks == 7)
	_check("施法者 AP 2 → 0", caster.get_ap() == 0)
	_check("敌方 u3 被 3 次判定命中：HP 30 → 12（实际 %d）" % enemy.get_hp(), enemy.get_hp() == 12)
	_check("友军 u2 被 2 次判定命中：HP 30 → 18（实际 %d）" % ally.get_hp(), ally.get_hp() == 18)
	_check("施法者自己不被命中：HP 5", caster.get_hp() == 5)
	_check("靶标 (3,4) 与 (5,5) 被打碎；范围外 (2,8) 保留",
		not targets.has(Vector2i(3, 4)) and not targets.has(Vector2i(5, 5)) and targets.has(Vector2i(2, 8)))
	var destroyed_events: int = 0
	var damage_to_enemy: int = 0
	var moved: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.TARGET_DESTROYED and e.tag == "anisya_whirlwind":
			destroyed_events += 1
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == 3 and e.text == "whirlwind" and e.tag == "anisya_whirlwind":
			damage_to_enemy += 1
		if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 1:
			moved = true
	_check("事件：2 条 TARGET_DESTROYED tag=anisya_whirlwind；u3 有 3 条 DAMAGE 事件",
		destroyed_events == 2 and damage_to_enemy == 3)
	_check("施法者移动到终点 (7,5) 并发 MOVED 事件",
		moved and grid.get_cell_of(1) == Vector2i(7, 5) and grid.get_cell_of(2) == Vector2i(2, 4))

	# 非法终点：超距 / 被占 / 墙
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(12, 12))
	var c2: UnitState = _unit(11, UnitState.Side.PLAYER, 5)
	var blocker: UnitState = _unit(12, UnitState.Side.PLAYER, 30)
	grid2.place_unit(11, Vector2i(2, 2))
	grid2.place_unit(12, Vector2i(4, 2))
	c2.begin_turn(2)
	var far_events: Array = []
	var far: WhirlwindAction = WhirlwindAction.new(c2, Vector2i(8, 2), grid2, [c2, blocker], null, _balance, far_events)
	far.step()
	_check("终点欧氏距离 6 > 5 被拒（%s）且不扣 AP" % far.rejected_reason,
		far.rejected_reason == "invalid_endpoint" and c2.get_ap() == 2 and grid2.get_cell_of(11) == Vector2i(2, 2))
	var occ_events: Array = []
	var occ: WhirlwindAction = WhirlwindAction.new(c2, Vector2i(4, 2), grid2, [c2, blocker], null, _balance, occ_events)
	occ.step()
	_check("终点被占据被拒（%s）" % occ.rejected_reason, occ.rejected_reason == "invalid_endpoint")
	grid2.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var wall_events: Array = []
	var wall: WhirlwindAction = WhirlwindAction.new(c2, Vector2i(5, 2), grid2, [c2, blocker], null, _balance, wall_events)
	wall.step()
	_check("直线被墙挡住被拒（%s）" % wall.rejected_reason, wall.rejected_reason == "invalid_endpoint")
