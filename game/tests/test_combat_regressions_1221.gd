extends SceneTree
## 2026-12-21 用户报障四问回归（共享战斗层）：
##   ① 我方开火 MISS 只跳一次 MISS（旧代码 try_attack 在逐发 SHOT_RESOLVED 之外又兜底 on_miss → 双 MISS）。
##   ② 帕拉萨提 2 点扣血定位：燃烧 tick 2 点真实伤害（按"失去 HP"口径绕盾，现记入统一战报日志）；
##      同时修掉真实自伤 bug：近战敌人攻击时【以牙还牙】把投弹者自己也算进爆炸目标（1 点真实伤害 ×2）。
##   ③ 幽灵显形时机：我方只花 1 AP 移动进入 8 格（回合未结束停在 WAITING_INPUT）也必须立刻显形。
##   ④ 悔棋底层通用回滚：移动前捕获整份战斗状态事务快照（BattleTransaction），悔棋时整体回滚，
##      不维护任何"移动会触发什么"的清单（幽灵显形/伤害/弹药/反应消耗等全部原样返还）。

const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const RetaliateAction = preload("res://scripts/core/retaliate_action.gd")
const AreaStrikeAction = preload("res://scripts/core/area_strike_action.gd")
const BattleTransaction = preload("res://scripts/core/battle_transaction.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const CombatEvasion = preload("res://scripts/systems/combat/evasion.gd")
const WeaponDefinition = preload("res://scripts/systems/combat/weapon_definition.gd")
const WeaponState = preload("res://scripts/systems/combat/weapon_state.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const AttackPreview = preload("res://scripts/ui/battle/attack_preview.gd")
const MoveRange = preload("res://scripts/ui/battle/move_range.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _weapons: WeaponRegistry = null
var _hediffs: HediffRegistry = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 2026-12-21 四问回归（MISS / 帕拉萨提 / 幽灵显形 / 悔棋事务） ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_weapon_snapshot_state()
	_test_retaliate_does_not_hit_self()
	_test_burning_tick_logged_and_true_damage()
	_test_area_strike_shield_events()
	_test_miss_single_popup_real_scene()
	await _test_shield_only_hit_no_miss_real_scene()
	await _test_ghost_reveal_and_undo_transaction_real_scene()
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
		"id": "reg1221_probe", "grid_size": [14, 14], "seed": 7, "units": units,
	}, _balance, _weapons)
	scenario.hediff_lookup = Callable(_hediffs, "get_definition")
	return scenario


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


func _close(scene) -> void:
	scene.queue_free()
	await _frames(1)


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


## 找一个站上去后这一枪几何合法的空格（覆盖/掩体会挡），返回格；找不到返回 (-1,-1)。
func _legal_shot_cell(scene, actor: UnitState, enemy: UnitState, weapon: WeaponState) -> Vector2i:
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


func _test_weapon_snapshot_state() -> void:
	var def: WeaponDefinition = WeaponDefinition.from_dict({
		"id": "probe_gun", "attack": 3.0, "max_range": 4, "ammo_cap": 5, "burst": 1,
	})
	var w: WeaponState = WeaponState.new(def)
	w.spend(2)
	w.grow_attack(1.0, 5.0)
	var snap: Dictionary = w.capture_state()
	w.spend(1)
	w.grow_attack(1.0, 5.0)
	w.restore_state(snap)
	_check("WeaponState 事务快照：弹药/成长往返（ammo=%d growth=%.1f）" % [w.ammo, w.growth_bonus],
		w.ammo == 3 and absf(w.growth_bonus - 1.0) < 0.001)


func _test_retaliate_does_not_hit_self() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [4, 4], "main_weapon": "sword_01"},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 4], "main_weapon": "fatui_rifle"},
	])
	var pras: UnitState = s.unit_by_id(1)
	var foe: UnitState = s.unit_by_id(2)
	var events: Array = []
	var hp_before: int = foe.get_hp()
	var ret: RetaliateAction = RetaliateAction.new(
		pras, s.grid.get_cell_of(2), s.grid, s.units, events, 1)
	ret.step()
	_check("以牙还牙：近战敌人攻击时不再炸到自己（帕拉萨提 HP %d→%d，双翼盾 %.0f 不变）" % [
		pras.get_max_hp(), pras.get_hp(), pras.get_shield()],
		pras.get_hp() == pras.get_max_hp() and absf(pras.get_shield() - 15.0) < 0.001)
	_check("以牙还牙：仍命中相邻攻击者（HP %d→%d）" % [hp_before, foe.get_hp()], foe.get_hp() == hp_before - 1)
	var hit_self: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == pras.unit_id:
			hit_self = true
	_check("以牙还牙：事件里没有帕拉萨提自己受伤", not hit_self)


func _test_burning_tick_logged_and_true_damage() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [8, 8], "main_weapon": "fatui_rifle"},
	])
	var session: BattleSession = s.make_session()
	session.set_victory_enabled(false)
	var pras: UnitState = s.unit_by_id(1)
	pras.apply_hediff(_hediffs.get_definition("burning"))
	session.advance()
	var events: Array = session.drain_events()
	var hediff_event: BattleEvent = null
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.HEDIFF_DAMAGE and e.unit_id == pras.unit_id:
			hediff_event = e
			break
	_check("燃烧 tick：2 点真实伤害绕过护盾（HP %d→%d / 盾 %.0f 不变）——符合『失去生命』口径" % [
		pras.get_max_hp(), pras.get_hp(), pras.get_shield()],
		pras.get_hp() == pras.get_max_hp() - 2 and absf(pras.get_shield() - 15.0) < 0.001)
	_check("燃烧事件带具体 Hediff id（text=burning / amount=2；旧代码只写 hediff 无法定位）",
		hediff_event != null and hediff_event.text == "burning" and absf(hediff_event.amount - 2.0) < 0.001)
	var presenter_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_presenter.gd")
	var turn_src: String = FileAccess.get_file_as_string("res://scripts/core/turn_start_action.gd")
	_check("重要战斗事件统一日志（presenter 含 [战报] + Hediff 具体 id）",
		presenter_src.contains("[战报]") and presenter_src.contains("_log_battle_event(event)")
		and turn_src.contains("String(hediff_id)"))


func _test_area_strike_shield_events() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [4, 5], "main_weapon": "sword_01"},
		{"unit_id": 2, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [9, 5]},
	])
	var pras: UnitState = s.unit_by_id(1)
	var art: UnitState = s.unit_by_id(2)
	art.add_area_strike(Vector2i(4, 5), [Vector2i(4, 5)], 12, "fatui_artillery_burning_wings")
	var events: Array = []
	var area: AreaStrikeAction = AreaStrikeAction.new(art, s.units, s.grid, events, _balance)
	area.step()
	_check("区域轰炸命中帕拉萨提：先扣盾（15→%.0f），HP 不变（%d/%d）" % [
		pras.get_shield(), pras.get_hp(), pras.get_max_hp()],
		absf(pras.get_shield() - 6.0) < 0.001 and pras.get_hp() == pras.get_max_hp())
	var shield_event: BattleEvent = null
	var red_hp_event: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.SHIELD_DAMAGED and e.other_id == pras.unit_id:
			shield_event = e
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.other_id == pras.unit_id:
			red_hp_event = true
	_check("区域轰炸护盾反馈：发 SHIELD_DAMAGED 9（银灰）且不把盾伤当红字 HP 伤害（damage_event=%s）" % str(red_hp_event),
		shield_event != null and absf(shield_event.amount - 9.0) < 0.001 and not red_hp_event)
	_check("区域轰炸 hit_results 带盾伤/HP 伤（%s）" % str(area.hit_results),
		area.hit_results.size() == 1 and absf(float(area.hit_results[0].get("shield_damage", 0.0)) - 9.0) < 0.001
		and int(area.hit_results[0].get("hp_damage", -1)) == 0)


func _test_miss_single_popup_real_scene() -> void:
	var scene = await _open_3v3()
	var actor: UnitState = scene.session.current_unit()
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	var enemy: UnitState = _nearest_enemy(scene, actor)
	_check("MISS 场景：找到当前我方与敌人/主武器", actor != null and enemy != null and weapon != null)
	if actor == null or enemy == null or weapon == null:
		await _close(scene)
		return
	var legal: Vector2i = _legal_shot_cell(scene, actor, enemy, weapon)
	_check("MISS 场景：找到几何合法的开火站位（%s）" % str(legal), legal.x >= 0)
	if legal.x < 0:
		await _close(scene)
		return
	scene.grid.place_unit(actor.unit_id, legal)
	actor.attributes.set_modifier("test:miss_zero", {"SHOOT": -999.0, "STRIKE": -999.0}, {}, {})
	enemy.attributes.set_modifier("test:miss_def", {"DEF": 999.0}, {}, {})
	var shots_expected: int = maxi(1, weapon.available_shots())
	var before_miss: int = _count_text(scene.hud.float_text.recent_texts(), "MISS")
	await scene.intents.try_attack(enemy, weapon)
	await _frames(3)
	var after_miss: int = _count_text(scene.hud.float_text.recent_texts(), "MISS")
	var hud_text: String = scene.hud.hud_label.text if scene.hud.hud_label != null else ""
	_check("真实开火 MISS：只跳 %d 次 MISS（期望 %d；旧代码逐发 + 兜底 = %d）" % [
		after_miss - before_miss, shots_expected, shots_expected + 1],
		after_miss - before_miss == shots_expected)
	_check("MISS 后 HUD 为打空文案（%s）" % hud_text, hud_text.contains("打空"))
	await _close(scene)


func _test_shield_only_hit_no_miss_real_scene() -> void:
	var scene = await _open_3v3()
	var actor: UnitState = scene.session.current_unit()
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	var enemy: UnitState = _nearest_enemy(scene, actor)
	if actor == null or enemy == null or weapon == null:
		_check("护盾命中场景装配", false)
		await _close(scene)
		return
	var legal: Vector2i = _legal_shot_cell(scene, actor, enemy, weapon)
	if legal.x < 0:
		_check("护盾命中场景找到合法站位", false)
		await _close(scene)
		return
	scene.grid.place_unit(actor.unit_id, legal)
	actor.attributes.set_modifier("test:shield_hit", {"SHOOT": 1000.0, "STRIKE": 1000.0}, {}, {})
	enemy.attributes.set_modifier("test:shield_def", {"DEF": -999.0, "ARMOR": -999.0, "SHOOT_DIM": -999.0, "STRIKE_DIM": -999.0}, {}, {})
	enemy.add_shield_skill_cap(50.0)
	enemy.set_shield(50.0)
	var hp_before: int = enemy.get_hp()
	var before_miss: int = _count_text(scene.hud.float_text.recent_texts(), "MISS")
	await scene.intents.try_attack(enemy, weapon)
	await _frames(3)
	var after_miss: int = _count_text(scene.hud.float_text.recent_texts(), "MISS")
	var hud_text: String = scene.hud.hud_label.text if scene.hud.hud_label != null else ""
	_check("真实开火命中护盾：HP 不变（%d→%d）、护盾被削（50→%.0f）、不跳 MISS（%d→%d）" % [
		hp_before, enemy.get_hp(), enemy.get_shield(), before_miss, after_miss],
		enemy.get_hp() == hp_before and enemy.get_shield() < 50.0 and after_miss == before_miss)
	_check("命中护盾的 HUD 文案不是打空（%s）" % hud_text,
		hud_text.contains("护盾") and not hud_text.contains("打空"))
	await _close(scene)


func _test_ghost_reveal_and_undo_transaction_real_scene() -> void:
	var scene = await _open_3v3()
	var actor: UnitState = scene.session.current_unit()
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	if scene.move_range == null:
		scene._recompute_move_range(actor)
	var one_ap: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
	var dest: Vector2i = Vector2i(-1, -1)
	var ghost_cell: Vector2i = Vector2i(-1, -1)
	for d: Vector2i in one_ap:
		if d == from_cell:
			continue
		for off: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
				Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			var g: Vector2i = d + off
			if g == from_cell or g == d or not scene.grid.is_inside(g):
				continue
			if scene.grid.get_occupant(g) != -1 or scene.grid.cell_kind_at(g) != CellKind.Type.OPEN:
				continue
			dest = d
			ghost_cell = g
			break
		if dest.x >= 0:
			break
	_check("找到 1AP 可达格与相邻幽灵出生格（dest=%s ghost=%s）" % [str(dest), str(ghost_cell)],
		dest.x >= 0 and ghost_cell.x >= 0)
	if dest.x < 0 or ghost_cell.x < 0:
		await _close(scene)
		return
	var ghost_entry: Dictionary = {
		"unit_id": 900, "config": "fatui_ghost", "side": "ENEMY",
		"cell": [ghost_cell.x, ghost_cell.y], "main_weapon": "fatui_rifle",
	}
	var ghost: UnitState = scene.scenario.spawn_unit(ghost_entry, ghost_cell)
	_check("幽灵真实生成且初始隐现（%s）" % str(scene.scenario.errors),
		ghost != null and ghost.has_hediff("ghost_veil") and ghost.is_untargetable())
	if ghost == null:
		await _close(scene)
		return
	scene.session.units.append(ghost)
	scene.unit_views.spawn_unit(ghost)
	await _frames(2)
	var gview: UnitView = scene.unit_views.view_of(900)
	_check("幽灵初始视图半透明（alpha=%.2f）" % (gview.pawn_tint().a if gview != null else -1.0),
		gview != null and gview.pawn_tint().a < 0.999)
	var hp_before_move: int = actor.get_hp()
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	var ammo_before: int = weapon.ammo if weapon != null else 0
	await scene.intents.try_move(dest)
	await _frames(2)
	_check("只花 1 AP 移动进 8 格：回合未结束（AP=%d）但幽灵立刻显形（veil=%s / 可被攻击=%s）" % [
		actor.get_ap(), str(ghost.has_hediff("ghost_veil")), str(ghost.can_be_targeted())],
		scene.grid.get_cell_of(actor.unit_id) == dest and actor.get_ap() == 1
		and not ghost.has_hediff("ghost_veil") and ghost.can_be_targeted())
	_check("显形后真实视图恢复不透明（alpha=%.2f）" % (gview.pawn_tint().a if gview != null else -1.0),
		gview != null and absf(gview.pawn_tint().a - 1.0) < 0.001)
	# 通用事务验证：移动后追加任意状态副作用（与"移动触发物"无关的同层状态），悔棋也必须整体返还。
	var side_effect_hp: bool = false
	if actor.get_hp() > 1:
		actor.apply_direct_hp_loss(1)
		side_effect_hp = true
	var side_effect_ammo: bool = false
	if weapon != null and not weapon.has_infinite_ammo() and weapon.ammo > 0:
		weapon.spend(1)
		side_effect_ammo = true
	await scene.undo.try_undo()
	await _frames(2)
	_check("悔棋后：回到原格 %s、AP 恢复 %d、显形返还（veil=%s / 不可被攻击=%s）" % [
		str(from_cell), actor.get_ap(), str(ghost.has_hediff("ghost_veil")), str(ghost.is_untargetable())],
		scene.grid.get_cell_of(actor.unit_id) == from_cell and actor.get_ap() == 2
		and ghost.has_hediff("ghost_veil") and ghost.is_untargetable())
	_check("悔棋后：幽灵视图与寻路格一起返还（alpha=%.2f / dest 空格=%s）" % [
		gview.pawn_tint().a if gview != null else -1.0, str(scene.grid.get_occupant(dest) == -1)],
		gview != null and gview.pawn_tint().a < 0.999 and scene.grid.get_occupant(dest) == -1
		and not scene.pathfinder.is_cell_solid(dest))
	_check("悔棋通用性：非清单副作用也整体返还（HP %s / 弹药 %s）" % [
		str(actor.get_hp() == hp_before_move), str(weapon == null or weapon.ammo == ammo_before)],
		(not side_effect_hp or actor.get_hp() == hp_before_move)
		and (not side_effect_ammo or (weapon != null and weapon.ammo == ammo_before)))
	_check("悔棋记录清空（不可连续悔棋）", not scene.can_undo())
	await _close(scene)
