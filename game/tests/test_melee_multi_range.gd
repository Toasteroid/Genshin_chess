extends SceneTree
## 2026-12-27 用户报障：多格射程近战武器（如 max_range=2 的长柄/大剑）在距离不为 1 但处于射程内时，
## 被旧代码硬编码 distance > 1 误判 out_of_range（HUD 显示开火不成立）。期望：射程内合法、超射程才拒绝。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const AttackResolver = preload("res://scripts/core/attack_resolver.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 多格射程近战武器：距离不为 1 但在射程内应合法 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_test_resolver_and_preview()
	await _test_real_click_melee_range_two()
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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _test_resolver_and_preview() -> void:
	# 纯逻辑：长柄武器 fatui_inscribed_lance = 近战 / max_range 2 / attack 7 / ammo_cap 0
	var lance: WeaponDefinition = _registry.get_definition("fatui_inscribed_lance")
	_check("长柄武器数据：近战 / max_range=2（kind=%s range=%d）" % [
		str(lance.kind) if lance != null else "null", lance.max_range if lance != null else -1],
		lance != null and lance.is_melee() and lance.max_range == 2)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 10))
	var attacker: UnitState = UnitState.new()
	attacker.setup(1, UnitState.Side.PLAYER, {"level1": {"HP": 10, "STRIKE": 0.6, "SPEED": 4, "SHOOT": 0.5, "DEF": 0}, "level2": {}})
	attacker.set_ap(2)
	var defender: UnitState = UnitState.new()
	defender.setup(2, UnitState.Side.ENEMY, {"level1": {"HP": 20, "DEF": 0, "STRIKE": 0.5, "SHOOT": 0.5}, "level2": {}})
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(2, Vector2i(3, 1))
	var weapon: WeaponState = _registry.create_state("fatui_inscribed_lance")
	# 距离 2（直线）：在射程内 → 合法（旧代码 distance > 1 → out_of_range）
	var near: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, weapon, Vector2i(1, 1), Vector2i(3, 1), false,
		Callable(func(_cell: Vector2i) -> int: return CellKind.Type.OPEN), _balance)
	_check("近战 max_range=2：距离 2 在射程内 → legal（旧代码误判 out_of_range；实际 legal=%s reason=%s）" % [
		str(near.legal), str(near.reject_reason)],
		near.legal and near.reject_reason.is_empty() and near.is_melee and near.distance == 2)
	# 距离 3：超出 max_range 2 → out_of_range
	var far: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, weapon, Vector2i(1, 1), Vector2i(4, 1), false,
		Callable(func(_cell: Vector2i) -> int: return CellKind.Type.OPEN), _balance)
	_check("近战 max_range=2：距离 3 超射程 → out_of_range（实际 %s）" % str(far.reject_reason),
		not far.legal and far.reject_reason == "out_of_range")
	# AttackPreview（UI 预判，旧代码直接照抄 resolver 的 out_of_range）距离 2 应合法且武器说明「近战 2 格」
	var preview: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("开火预判（UI）：近战 2 格距离 2 合法，武器说明含「近战 2 格」（actual legal=%s text=%s）" % [
		str(preview.legal), preview.weapon_text()],
		preview.legal and preview.weapon_text().contains("近战 2 格"))
	# InfoPanel 武器行：旧代码写死「近战 1 格」，应按真实 max_range 显示「近战 2 格」
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "melee_range_info", "grid_size": [12, 10], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "jeremia", "side": "PLAYER", "cell": [5, 5],
			 "main_weapon": "fatui_inscribed_lance", "side_weapon": ""},
		],
	}, _balance, _registry)
	var panel: BattleInfoPanel = BattleInfoPanel.new()
	panel.configure(s)
	panel.set_current(s.unit_by_id(1))
	if panel.is_collapsed("weapon"):
		panel.toggle_section("weapon")
	var info_text: String = "\n".join(panel.lines())
	_check("INFO 武器行：多格近战按真实射程显示「近战 2 格」而非写死「近战 1 格」",
		info_text.contains("近战 2 格") and not info_text.contains("近战 1 格"))
	panel.queue_free()


func _test_real_click_melee_range_two() -> void:
	# 真实场景：给车尔尼配主武器=长柄（近战 2 格射程）+ 副武器手枪；站在距假人 2 格处真实点击主武器开火
	BattleRequestClass.set_pending(LEVEL_ID, MAP_PATH, [{
		"config": "jeremia", "main_weapon": "fatui_inscribed_lance", "side_weapon": "standard_pistol",
		"armor": "", "gear": "",
	}], {})
	var battle = BattleScenePack.instantiate()
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	battle.story_runner.skip_chapter()
	await _frames(8)
	_check("真实场景到达 vol4_2_jeremia（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_2_jeremia")
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("对白推进完成（%s）" % str(adv), adv)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 1)
	_check("轮到车尔尼（input=u%d）" % battle.input_unit_id, battle.input_unit_id == 1)
	var actor: UnitState = battle.scenario.unit_by_id(1)
	var weapon: WeaponState = battle.scenario.main_weapon_of(1)
	_check("真实选人请求生效：主武器=长柄近战（range=%d）" % (weapon.definition.max_range if weapon != null and weapon.definition != null else -1),
		weapon != null and weapon.definition.id == "fatui_inscribed_lance"
		and weapon.definition.is_melee() and weapon.definition.max_range == 2)
	var moved: Dictionary = battle.story_host.port.move_unit(1, Vector2i(21, 76))
	await _frames(8)
	_check("车尔尼就位到距假人 101 两格 (21,76)（%s）" % str(moved.get("ok", false)),
		bool(moved.get("ok", false)) and battle.grid.get_cell_of(1) == Vector2i(21, 76)
		and BoardMetrics.chebyshev(Vector2i(21, 76), battle.grid.get_cell_of(101)) == 2)
	# 预判应为合法（旧代码会 out_of_range / 开火不成立）
	var preview: AttackPreview = AttackPreview.compute(actor, battle.scenario.unit_by_id(101), weapon, battle.grid, battle.balance)
	_check("真实场景开火预判：距离 2 在长柄射程内 legal（actual legal=%s reason=%s）" % [
		str(preview.legal), str(preview.reject_reason)],
		preview.legal and preview.reject_reason.is_empty())
	# 真实点击【主武器射击】→ 真实点击假人 101 → 应被受理（扣完 AP、进入攻击事件），而不是被 out_of_range 拦截
	var selected: bool = await driver._select_actor(1)
	var armed: bool = await driver._click_skill_button("melee_fire")
	await _frames(4)
	_check("真实点击【近战】进入选目标（selected=%s armed=%s）" % [str(selected), str(armed)],
		selected and armed)
	var reject_before: int = Reject.recent().size()
	var shots_before: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 1, "other": 101})
	# 真实攻击两段式：第一次点目标=锁定，第二次点同一个目标=开火
	await driver._click_world(battle.grid.get_cell_of(101))
	await _frames(4)
	await driver._click_world(battle.grid.get_cell_of(101))
	await _frames(24)
	var shots_after: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 1, "other": 101})
	var new_rejects: int = Reject.recent().size() - reject_before
	_check("真实点击假人开火：被受理（SHOT 事件 %d→%d，本次新拒绝 %d 条，AP %d）" % [
		shots_before, shots_after, new_rejects, actor.get_ap()],
		shots_after > shots_before)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
