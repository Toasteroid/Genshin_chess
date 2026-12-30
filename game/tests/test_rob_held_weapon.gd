extends SceneTree
## 2026-12-27 用户确认：新增正式状态 UnitState.held_weapon_slot（默认主武器）；玩家与敌人 AI 都以「最近一次开火实际使用的武器」为手持槽位；
## 劫越偷「当前未手持的那把」（手持主武器→副武器；手持副武器→主武器）；查看模式/INFO 对被偷武器显示「已失窃，该武器不可用」且不显示弹药/射程。
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const RobAction = preload("res://scripts/core/rob_action.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const BattleTransaction = preload("res://scripts/core/battle_transaction.gd")
const BattleInfoPanel = preload("res://scripts/ui/battle/info_panel.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== 劫越：手持武器状态 / 动态偷取 / 失窃显示 ===")
	_balance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	_test_held_state_and_firing(registry)
	_test_rob_dynamic(registry)
	_test_info_display(registry)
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


func _scenario(registry: WeaponRegistry) -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "rob_held_test", "grid_size": [12, 10], "seed": 17,
		"units": [
			{"unit_id": 1, "config": "yevgeniya", "side": "PLAYER", "cell": [5, 5],
			 "main_weapon": "burst_rifle", "side_weapon": "standard_pistol", "level1_override": {"HP": 50}},
			{"unit_id": 2, "config": "vol4_training_dummy_sara", "side": "ENEMY", "cell": [6, 5],
			 "level1_override": {"HP": 100}},
		],
	}, _balance, registry)
	return s


func _held(unit: UnitState) -> String:
	if unit == null or not unit.has_method("held_weapon_slot"):
		return "<无方法>"
	return str(unit.held_weapon_slot())


func _test_held_state_and_firing(registry: WeaponRegistry) -> void:
	var s: BattleScenario = _scenario(registry)
	_check("测试场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	session.set_victory_enabled(false)
	var sara: UnitState = s.unit_by_id(1)
	var dummy: UnitState = s.unit_by_id(2)
	_check("UnitState 新增正式状态 held_weapon_slot，默认 main（实际 %s）" % _held(sara),
		sara.has_method("held_weapon_slot") and _held(sara) == "main")
	sara.begin_turn(2)
	# 用副武器真实开火（AttackAction → CombatFireService → AttackResolver）
	var side_atk: AttackAction = AttackAction.new(sara, dummy, s.side_weapon_of(1),
		Vector2i(5, 5), Vector2i(6, 5), false, Callable(s.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(3), [], ApEconomy.fixed_cost(1, false))
	side_atk.step()
	_check("真实开火使用副武器（standard_pistol）→ held_weapon_slot=side（实际 %s）" % _held(sara),
		_held(sara) == "side")
	# 再用主武器开火 → 切回 main
	var main_atk: AttackAction = AttackAction.new(sara, dummy, s.main_weapon_of(1),
		Vector2i(5, 5), Vector2i(6, 5), false, Callable(s.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(4), [], ApEconomy.free_action())
	main_atk.step()
	_check("真实开火使用主武器（burst_rifle）→ held_weapon_slot=main（实际 %s）" % _held(sara),
		_held(sara) == "main")
	# 悔棋事务回滚该状态：先用副武器开火成 side → 快照 → 再用主武器开火成 main → 回滚后应恢复 side
	sara.begin_turn(2)
	var side_atk2: AttackAction = AttackAction.new(sara, dummy, s.side_weapon_of(1),
		Vector2i(5, 5), Vector2i(6, 5), false, Callable(s.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(5), [], ApEconomy.free_action())
	side_atk2.step()
	_check("回滚前：副武器开火后 held_weapon_slot=side", _held(sara) == "side")
	var snap: Dictionary = BattleTransaction.capture(s, session)
	var main_atk2: AttackAction = AttackAction.new(sara, dummy, s.main_weapon_of(1),
		Vector2i(5, 5), Vector2i(6, 5), false, Callable(s.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(6), [], ApEconomy.free_action())
	main_atk2.step()
	_check("回滚前：主武器开火后 held_weapon_slot=main", _held(sara) == "main")
	var report: Dictionary = BattleTransaction.restore(snap, s, session)
	_check("BattleTransaction 快照/回滚包含 held_weapon_slot（回滚后=side，实际 %s，errors=%s）" % [
		_held(sara), str(report.get("errors", []))],
		(report.get("errors", []) as Array).is_empty() and _held(sara) == "side")


func _test_rob_dynamic(registry: WeaponRegistry) -> void:
	var s: BattleScenario = _scenario(registry)
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	session.set_victory_enabled(false)
	var sara: UnitState = s.unit_by_id(1)
	var dummy: UnitState = s.unit_by_id(2)
	# 假人先「用副武器开火」→ 手持槽位变成 side（目标手持副武器时，劫越应偷主武器）
	dummy.begin_turn(2)
	var dummy_side_atk: AttackAction = AttackAction.new(dummy, sara, s.side_weapon_of(2),
		Vector2i(6, 5), Vector2i(5, 5), false, Callable(s.grid, "cell_kind_at"), _balance,
		DeterministicRng.new(7), [], ApEconomy.free_action())
	dummy_side_atk.step()
	_check("敌人假人用副武器开火 → held_weapon_slot=side（实际 %s）" % _held(dummy), _held(dummy) == "side")
	# 找成功种子执行劫越：应偷主武器（burst_rifle），副武器保持可用
	var ok: bool = false
	for seed_value: int in range(1, 40):
		sara.begin_turn(2)
		var main_w: WeaponState = s.main_weapon_of(2)
		var side_w: WeaponState = s.side_weapon_of(2)
		main_w.disabled = false
		side_w.disabled = false
		session.loot_items.clear()
		var action: RobAction = RobAction.new(sara, dummy, s, s.grid, _balance,
			DeterministicRng.new(seed_value), [], ApEconomy.fixed_cost(2, true), &"yevgeniya_rob")
		action.loot_callback = Callable(session, "record_loot")
		action.step()
		if action.success:
			var slot_text: String = str(session.loot_items[0].get("slot", "")) if session.loot_items.size() > 0 else ""
			var weapon_text: String = str(session.loot_items[0].get("weapon_id", "")) if session.loot_items.size() > 0 else ""
			ok = action.stolen_weapon_id == "burst_rifle" and main_w.disabled and not side_w.disabled \
				and slot_text == "main" and weapon_text == "burst_rifle"
			break
	_check("目标手持副武器时，劫越偷未手持的主武器（burst_rifle 禁用 / standard_pistol 仍可用 / loot 槽位 main）", ok)


func _test_info_display(registry: WeaponRegistry) -> void:
	var s: BattleScenario = _scenario(registry)
	if s == null or s.has_errors():
		return
	var dummy: UnitState = s.unit_by_id(2)
	var side_w: WeaponState = s.side_weapon_of(2)
	side_w.disabled = true
	var panel: BattleInfoPanel = BattleInfoPanel.new()
	panel.configure(s)
	panel.set_inspect(dummy)
	if panel.is_collapsed("weapon"):
		panel.toggle_section("weapon")
	var text: String = "\n".join(panel.lines())
	var side_line: String = ""
	var main_line: String = ""
	for line: String in panel.lines():
		if line.contains("副武器："):
			side_line = line.strip_edges()
		elif line.contains("主武器："):
			main_line = line.strip_edges()
	_check("查看单位 INFO：被偷的副武器标注「已失窃，该武器不可用」，不显示可用弹药/射程（实际行：%s）" % side_line,
		side_line == "副武器：冬契军制式手枪（已失窃，该武器不可用）")
	_check("同卡片主武器仍正常显示（行：%s）" % main_line,
		main_line.begins_with("主武器：连发步枪（8 格，弹药 ") and text.contains("主武器："))
	panel.queue_free()
