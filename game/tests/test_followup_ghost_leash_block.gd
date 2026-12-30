extends SceneTree
## 2026-12-21 后续两需求先红后绿：
##   （1）幽灵显形逃跑时不能离我方过远：距最近我方单位（切比雪夫，移动口径）≤6 格。
##   （2）伤害被护甲完全吸收时，飘字层显示银白色 BLOCK（真实 3v3 场景开火验收）。

const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const RocketBurstAction = preload("res://scripts/core/rocket_burst_action.gd")
const AreaStrikeAction = preload("res://scripts/core/area_strike_action.gd")
const WhirlwindAction = preload("res://scripts/core/whirlwind_action.gd")
const SlamStrikeAction = preload("res://scripts/core/slam_strike_action.gd")
const FlailAction = preload("res://scripts/core/flail_action.gd")
const SplitterAction = preload("res://scripts/core/splitter_action.gd")
const CrowbarAction = preload("res://scripts/core/crowbar_action.gd")
const CombatDamage = preload("res://scripts/systems/combat/damage.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const AttackPreview = preload("res://scripts/ui/battle/attack_preview.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _weapons: WeaponRegistry = null
var _hediffs: HediffRegistry = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 后续两需求：幽灵显形逃跑拉绳 / 护甲完全吸收 BLOCK ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_ghost_flee_leash()
	_test_block_semantics_prasatige_and_miss()
	_test_block_events_all_armor_actions()
	await _test_block_float_real_scene()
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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _count_text(texts: PackedStringArray, wanted: String) -> int:
	var count: int = 0
	for t: String in texts:
		if t == wanted:
			count += 1
	return count


func _scenario(units: Array) -> BattleScenario:
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "followup_probe", "grid_size": [20, 20], "seed": 7, "units": units,
	}, _balance, _weapons)
	scenario.hediff_lookup = Callable(_hediffs, "get_definition")
	return scenario


func _test_ghost_flee_leash() -> void:
	var sc: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_ghost", "side": "ENEMY", "cell": [10, 10]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [5, 10]},
	])
	_check("幽灵拉绳场景装配干净（%s）" % str(sc.errors), sc != null and not sc.has_errors())
	if sc == null or sc.has_errors():
		return
	sc.make_session()
	var ghost: UnitState = sc.unit_by_id(1)
	var player: UnitState = sc.unit_by_id(2)
	ghost.begin_turn(2)
	ghost.remove_hediff("ghost_veil")
	var player_cell: Vector2i = sc.grid.get_cell_of(player.unit_id)
	var ghost_cell: Vector2i = sc.grid.get_cell_of(ghost.unit_id)
	var pf = sc.make_pathfinder()
	var targets: Array = [player]
	var decision: AiDecision = TacticalAi.decide(
		ghost, ghost_cell, sc.main_weapon_of(1), pf, targets, sc.grid,
		Callable(sc.grid, "cell_kind_at"), _balance, sc.ai_weights_of(1),
		[], [], sc.ai_style_of(1), null, {}, null, sc)
	_check("幽灵显形且技能不可用：先逃跑 MOVE（实际 %s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.MOVE)
	var dest: Vector2i = decision.dest_cell
	var dist: int = BoardMetrics.chebyshev(dest, player_cell)
	_check("逃跑落点距最近我方单位 ≤6 格（%s → 玩家 %s，切比雪夫 %d；旧代码会跑到 11 格）" % [
		str(dest), str(player_cell), dist], dest.x >= 0 and dist <= 6)
	_check("逃跑落点确实离开了原格（%s → %s）" % [str(ghost_cell), str(dest)], dest != ghost_cell)
	# 已在 6 格外绝不继续远离：只能靠近（旧代码会选更远的格子）
	sc.grid.place_unit(1, Vector2i(15, 10))
	var outside_dec: AiDecision = TacticalAi.decide(
		ghost, Vector2i(15, 10), sc.main_weapon_of(1), pf, targets, sc.grid,
		Callable(sc.grid, "cell_kind_at"), _balance, sc.ai_weights_of(1),
		[], [], sc.ai_style_of(1), null, {}, null, sc)
	var outside_dest: Vector2i = outside_dec.dest_cell
	_check("已在 6 格外（距离 10）时只允许靠近：MOVE 落点 %s 切比雪夫 %d < 10" % [
		str(outside_dest), BoardMetrics.chebyshev(outside_dest, player_cell)],
		outside_dec.kind == AiDecision.Kind.MOVE and outside_dest.x >= 0
		and BoardMetrics.chebyshev(outside_dest, player_cell) < 10)


func _test_block_semantics_prasatige_and_miss() -> void:
	var sc: BattleScenario = _scenario([
		{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [5, 5], "main_weapon": "sword_01"},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [9, 5], "main_weapon": "fatui_rifle"},
	])
	sc.make_session()
	var pras: UnitState = sc.unit_by_id(1)
	var enemy: UnitState = sc.unit_by_id(2)
	_check("口径前提：帕拉萨提有 ARMOR 3 与双翼盾 15（HP 7）",
		pras.attributes.get_final_int(AttributeSet.ARMOR) == 3 and absf(pras.get_shield() - 15.0) < 0.001
		and pras.get_max_hp() == 7)
	_check("口径前提：愚人众制式步枪单发伤害 2 ≤ 护甲 3", CombatDamage.fully_absorbed_by_armor(2.0, 0.0, 0.0, 0.0, 3.0, 0.0))
	_check("公式：减伤把伤害变 0 不算护甲格挡", not CombatDamage.fully_absorbed_by_armor(2.0, 0.0, 0.0, 1.0, 3.0, 0.0))
	_check("公式：无护甲不算格挡", not CombatDamage.fully_absorbed_by_armor(2.0, 0.0, 0.0, 0.0, 0.0, 0.0))
	# 命中被护甲吞掉：ARMOR_BLOCKED、不是 MISS、HP/盾都不动
	var hit_events: Array = _run_attack(sc, 2, 1, 1000.0)
	_check("2 伤害命中帕拉萨提（ARMOR 3）：HP 7→7 / 盾 15→15（不被吞血也不扣盾）",
		pras.get_hp() == 7 and absf(pras.get_shield() - 15.0) < 0.001)
	_check("命中被护甲完全吸收：发 ARMOR_BLOCKED（1 次）且 SHOT_RESOLVED 是 hit",
		_count_event(hit_events, BattleEvent.Kind.ARMOR_BLOCKED, 1) == 1
		and _count_shot_text(hit_events, "hit") == 1 and _count_shot_text(hit_events, "miss") == 0)
	# 普通未命中：只发 MISS，不得发 ARMOR_BLOCKED（高 DEF 保证低命中率，固定 seed 扫描找到一次真实 MISS）
	sc.unit_by_id(1).attributes.set_modifier("test:def", {"DEF": 99999.0}, {}, {})
	var miss_events: Array = []
	for seed_value: int in range(1, 120):
		var probe_events: Array = _run_attack(sc, 2, 1, 1000.0, seed_value)
		if _count_shot_text(probe_events, "miss") == 1:
			miss_events = probe_events
			break
	_check("普通 MISS：只有 SHOT_RESOLVED miss，没有 ARMOR_BLOCKED（block=%d miss=%d hit=%d）" % [
		_count_event(miss_events, BattleEvent.Kind.ARMOR_BLOCKED, 1), _count_shot_text(miss_events, "miss"),
		_count_shot_text(miss_events, "hit")],
		_count_event(miss_events, BattleEvent.Kind.ARMOR_BLOCKED, 1) == 0
		and _count_shot_text(miss_events, "miss") == 1 and _count_shot_text(miss_events, "hit") == 0)


func _run_attack(sc: BattleScenario, attacker_id: int, defender_id: int, shoot_flat: float, seed_value: int = 7) -> Array:
	var attacker: UnitState = sc.unit_by_id(attacker_id)
	var defender: UnitState = sc.unit_by_id(defender_id)
	var weapon = sc.main_weapon_of(attacker_id)
	attacker.set_ap(2)
	attacker.attributes.set_modifier("test:shoot", {"SHOOT": shoot_flat}, {}, {})
	if weapon != null:
		weapon.reload()
	var events: Array = []
	var action: AttackAction = AttackAction.new(
		attacker, defender, weapon,
		sc.grid.get_cell_of(attacker_id), sc.grid.get_cell_of(defender_id), false,
		Callable(sc.grid, "cell_kind_at"), _balance, DeterministicRng.new(seed_value), events,
		ApEconomy.free_action(), false)
	action.step()
	return events


func _count_event(events: Array, kind: int, other_id: int = -9999) -> int:
	var count: int = 0
	for e: BattleEvent in events:
		if e.kind != kind:
			continue
		if other_id != -9999 and e.other_id != other_id:
			continue
		count += 1
	return count


func _count_shot_text(events: Array, text: String) -> int:
	var count: int = 0
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.SHOT_RESOLVED and e.text == text:
			count += 1
	return count


func _high_armor(unit: UnitState) -> void:
	unit.attributes.set_modifier("test:armor_block", {"ARMOR": 999.0}, {}, {})
	unit.set_shield(0.0)


func _test_block_events_all_armor_actions() -> void:
	# 1) 喀秋莎：2 发都命中且被护甲完全吸收 → 2 个 ARMOR_BLOCKED，HP/盾不变
	var sc_rocket: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_mutant", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
	])
	var rc: UnitState = sc_rocket.unit_by_id(1)
	var rt: UnitState = sc_rocket.unit_by_id(2)
	rc.attributes.set_modifier("test:hit", {"SHOOT": 1000.0}, {}, {})
	_high_armor(rt)
	var re: Array = []
	var rocket: RocketBurstAction = RocketBurstAction.new(
		rc, rt, sc_rocket.grid, 16, 2, 2.0, _balance, DeterministicRng.new(1), re, ApEconomy.free_action(), &"", 0)
	rocket.step()
	_check("喀秋莎被护甲完全吸收：每发一个 ARMOR_BLOCKED（%d/2）/ HP 不变" % _count_event(re, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(re, BattleEvent.Kind.ARMOR_BLOCKED, 2) == 2 and rt.get_hp() == rt.get_max_hp())

	# 2) 区域轰炸：命中被护甲完全吸收 → ARMOR_BLOCKED
	var sc_area: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
	])
	var ac: UnitState = sc_area.unit_by_id(1)
	var at: UnitState = sc_area.unit_by_id(2)
	_high_armor(at)
	ac.add_area_strike(Vector2i(10, 5), [Vector2i(10, 5)], 12, "test_area")
	var ae: Array = []
	var area: AreaStrikeAction = AreaStrikeAction.new(ac, sc_area.units, sc_area.grid, ae, _balance)
	area.step()
	_check("区域轰炸被护甲完全吸收：发 ARMOR_BLOCKED（%d）/ HP 不变" % _count_event(ae, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(ae, BattleEvent.Kind.ARMOR_BLOCKED, 2) == 1 and at.get_hp() == at.get_max_hp())

	# 3) 大风车：circle 命中被护甲完全吸收 → ARMOR_BLOCKED
	var sc_whirl: BattleScenario = _scenario([
		{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 2]},
	])
	var wc: UnitState = sc_whirl.unit_by_id(1)
	var wt: UnitState = sc_whirl.unit_by_id(2)
	_high_armor(wt)
	var we: Array = []
	var whirl: WhirlwindAction = WhirlwindAction.new(
		wc, Vector2i(4, 2), sc_whirl.grid, sc_whirl.units, null, _balance, we,
		ApEconomy.free_action(), "whirlwind", 1.0, 5.0, 6)
	whirl.step()
	_check("大风车被护甲完全吸收：发 ARMOR_BLOCKED（%d）/ HP 不变" % _count_event(we, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(we, BattleEvent.Kind.ARMOR_BLOCKED, 2) > 0 and wt.get_hp() == wt.get_max_hp())

	# 4) 翔坠：相邻 8 格被护甲完全吸收 → ARMOR_BLOCKED
	var sc_slam: BattleScenario = _scenario([
		{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 5]},
	])
	var slc: UnitState = sc_slam.unit_by_id(1)
	var slt: UnitState = sc_slam.unit_by_id(2)
	_high_armor(slt)
	slc.set_delayed_strike(2.65, 14, "slam")
	var sle: Array = []
	var slam: SlamStrikeAction = SlamStrikeAction.new(
		slc, Vector2i(5, 6), sc_slam.units, null, sc_slam.grid, _balance, sle)
	slam.step()
	_check("翔坠被护甲完全吸收：发 ARMOR_BLOCKED（%d）/ HP 不变" % _count_event(sle, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(sle, BattleEvent.Kind.ARMOR_BLOCKED, 2) > 0 and slt.get_hp() == slt.get_max_hp())

	# 5) 颅具链枷：每段被护甲完全吸收 → ARMOR_BLOCKED
	var sc_flail: BattleScenario = _scenario([
		{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 5]},
	])
	var fc: UnitState = sc_flail.unit_by_id(1)
	var ft: UnitState = sc_flail.unit_by_id(2)
	_high_armor(ft)
	var fe: Array = []
	var flail: FlailAction = FlailAction.new(fc, ft, sc_flail.units, _balance, fe, ApEconomy.free_action())
	flail.step()
	_check("颅具链枷被护甲完全吸收：发 ARMOR_BLOCKED（%d）/ HP 不变" % _count_event(fe, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(fe, BattleEvent.Kind.ARMOR_BLOCKED, 2) > 0 and ft.get_hp() == ft.get_max_hp())

	# 6) 分裂人：两段都被护甲完全吸收 → 2 个 ARMOR_BLOCKED
	var sc_split: BattleScenario = _scenario([
		{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 5]},
	])
	var spc: UnitState = sc_split.unit_by_id(1)
	var spt: UnitState = sc_split.unit_by_id(2)
	_high_armor(spt)
	var spe: Array = []
	var split: SplitterAction = SplitterAction.new(
		spc, spt, _balance, spe, ApEconomy.free_action(), true, null, 2, 6)
	split.step()
	_check("分裂人两段被护甲完全吸收：ARMOR_BLOCKED=2 / HP 不变" ,
		_count_event(spe, BattleEvent.Kind.ARMOR_BLOCKED, 2) == 2 and spt.get_hp() == spt.get_max_hp())

	# 7) 撬棍：近战伤害被护甲完全吸收 → ARMOR_BLOCKED（位移仍发生）
	var sc_crow: BattleScenario = _scenario([
		{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 5]},
	])
	var cc: UnitState = sc_crow.unit_by_id(1)
	var ct: UnitState = sc_crow.unit_by_id(2)
	_high_armor(ct)
	var ce: Array = []
	var crow: CrowbarAction = CrowbarAction.new(
		cc, ct, sc_crow.grid, _balance, sc_crow.units, ce, ApEconomy.free_action(), "crowbar", 4)
	crow.step()
	_check("撬棍伤害被护甲完全吸收：ARMOR_BLOCKED（%d）/ HP 不变" % _count_event(ce, BattleEvent.Kind.ARMOR_BLOCKED, 2),
		_count_event(ce, BattleEvent.Kind.ARMOR_BLOCKED, 2) == 1 and ct.get_hp() == ct.get_max_hp())


func _open_3v3():
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	await _frames(4)
	for unit: UnitState in scene.scenario.units:
		unit.land()
	await scene._advance_until_player_turn()
	return scene


func _nearest_enemy(scene, actor: UnitState) -> UnitState:
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var best: UnitState = null
	var best_d: int = 1 << 30
	for unit: UnitState in scene.scenario.units:
		if unit == null or unit.side == actor.side or not unit.is_active():
			continue
		var cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var d: int = maxi(absi(cell.x - actor_cell.x), absi(cell.y - actor_cell.y))
		if d < best_d:
			best_d = d
			best = unit
	return best


func _legal_shot_cell(scene, actor: UnitState, enemy: UnitState, weapon) -> Vector2i:
	var original_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var moved_to: Vector2i = Vector2i(-1, -1)
	var size: Vector2i = scene.grid.get_grid_size()
	for y: int in size.y:
		if moved_to.x >= 0:
			break
		for x: int in size.x:
			var c: Vector2i = Vector2i(x, y)
			if scene.grid.get_occupant(c) >= 0:
				continue
			if scene.grid.cell_kind_at(c) != CellKind.Type.OPEN:
				continue
			if not scene.grid.place_unit(actor.unit_id, c):
				continue
			var probe: AttackPreview = AttackPreview.compute(
				actor, enemy, weapon, scene.grid, scene.balance, ApEconomy.free_action())
			if probe.legal:
				moved_to = c
				break
		scene.grid.place_unit(actor.unit_id, original_cell)
	return moved_to


func _test_block_float_real_scene() -> void:
	var scene = await _open_3v3()
	var actor: UnitState = scene.session.current_unit()
	var weapon = scene.scenario.main_weapon_of(actor.unit_id)
	var enemy: UnitState = _nearest_enemy(scene, actor)
	_check("BLOCK 场景：当前我方/敌人/主武器就绪", actor != null and enemy != null and weapon != null)
	if actor == null or enemy == null or weapon == null:
		scene.queue_free()
		return
	var legal: Vector2i = _legal_shot_cell(scene, actor, enemy, weapon)
	_check("BLOCK 场景：找到几何合法开火站位（%s）" % str(legal), legal.x >= 0)
	if legal.x < 0:
		scene.queue_free()
		return
	scene.grid.place_unit(actor.unit_id, legal)
	actor.attributes.set_modifier("test:block_hit", {"SHOOT": 1000.0, "STRIKE": 1000.0}, {}, {})
	enemy.attributes.set_modifier("test:block_armor",
		{"ARMOR": 999.0, "DEF": -999.0, "SHOOT_DIM": -999.0, "STRIKE_DIM": -999.0}, {}, {})
	enemy.set_shield(0.0)
	var shots_expected: int = maxi(1, weapon.available_shots())
	var hp_before: int = enemy.get_hp()
	var before_block: int = _count_text(scene.hud.float_text.recent_texts(), "BLOCK")
	await scene.intents.try_attack(enemy, weapon)
	await _frames(3)
	var after_block: int = _count_text(scene.hud.float_text.recent_texts(), "BLOCK")
	_check("真实开火命中但护甲完全吸收：HP 不变（%d→%d）、每发一个 BLOCK（%d→%d，期望 %d 个）" % [
		hp_before, enemy.get_hp(), before_block, after_block, shots_expected],
		enemy.get_hp() == hp_before and after_block - before_block == shots_expected)
	scene.queue_free()
	await _frames(1)
