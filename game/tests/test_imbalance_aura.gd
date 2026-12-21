extends SceneTree
## 2026-12-20：阿廖莎【地形战术】后半段（失衡被动）统一验证。
##   ① 自身在场时：任何敌方单位的失衡移动按实际格数 ×2 直接损失生命（真实伤害，绕护盾/护甲）；
##   ② 地形战术自身不再重复扣血：每格 2 点由被动统一结算（不是 4 点）；
##   ③ 撬棍 1 格位移 → 2 点真伤（塔卫 12 盾/4 甲不吸收）；
##   ④ 敌方盾击推动我方（友方）不触发「对敌军」的被动；
##   ⑤ 阿廖莎不在场（倒地/离场）→ 不触发；
##   ⑥ 其他「损失生命」表述（燃烧 Hediff / 以牙还牙）同样绕过护盾/护甲（真实伤害）。
const UnitState = preload("res://scripts/core/unit_state.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const TerrainTacticAction = preload("res://scripts/core/terrain_tactic_action.gd")
const CrowbarAction = preload("res://scripts/core/crowbar_action.gd")
const ShieldBashAction = preload("res://scripts/core/shield_bash_action.gd")
const RetaliateAction = preload("res://scripts/core/retaliate_action.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	print("=== 阿廖莎失衡被动 / 真实伤害 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_aura_registered_and_snapshot()
	_test_terrain_single_true_damage()
	_test_crowbar_aura_true_damage()
	_test_shield_bash_ally_no_aura()
	_test_aura_inactive()
	_test_other_life_loss_true_damage()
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


func _scenario(units: Array, size: Array = [16, 12]) -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict(
		{"id": "imbalance_aura_probe", "grid_size": size, "seed": 13, "units": units},
		_balance, _weapons)
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _has_damage(events: Array, unit_id: int, other_id: int, amount: float, text: String) -> bool:
	for raw: Variant in events:
		var e: BattleEvent = raw as BattleEvent
		if (e != null and e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.unit_id == unit_id
				and e.other_id == other_id and absf(e.amount - amount) < 0.001 and e.text == text):
			return true
	return false


func _test_aura_registered_and_snapshot() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "maxim", "side": "PLAYER", "cell": [2, 4]},
	])
	_check("场景装配干净（%s）" % str(s.errors), not s.has_errors())
	var alyosha: UnitState = s.unit_by_id(1)
	_check("阿廖莎被动数值来自技能数据：imbalance_loss_per_tile = 2（%d）且登记 imbalance_aura" % alyosha.imbalance_loss_per_tile(),
		alyosha.imbalance_loss_per_tile() == 2 and alyosha.has_passive("imbalance_aura"))
	var maxim: UnitState = s.unit_by_id(2)
	_check("无该被动的单位 = 0", maxim.imbalance_loss_per_tile() == 0 and not maxim.has_passive("imbalance_aura"))
	var restored: UnitState = UnitState.new()
	var ok: bool = restored.load_from_dict(alyosha.to_dict(), Callable(_hediffs, "get_definition"))
	_check("快照 JSON 往返保留被动数值（%d / ok=%s）" % [restored.imbalance_loss_per_tile(), str(ok)],
		ok and restored.imbalance_loss_per_tile() == 2)


func _test_terrain_single_true_damage() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "fatui_towerguard", "side": "ENEMY", "cell": [3, 2]},
	])
	var alyosha: UnitState = s.unit_by_id(1)
	var tower: UnitState = s.unit_by_id(2)
	alyosha.set_ap(2)
	var events: Array = []
	var action: TerrainTacticAction = TerrainTacticAction.new(
		alyosha, Vector2i(1, 0), s.grid, s.units, DeterministicRng.new(9), events, null, 1)
	action.step()
	_check("地形战术：塔卫位移 1 格到 (4,2)（%s）" % str(s.grid.get_cell_of(2)),
		action.pushed.size() == 1 and s.grid.get_cell_of(2) == Vector2i(4, 2))
	_check("地形战术：每格 2 点只结算一次（HP 4→2，若双算会到 0；实际 HP %d）" % tower.get_hp(),
		tower.get_hp() == 2 and int(action.pushed[0]["damage"]) == 2)
	_check("真实伤害：塔卫 12 盾/4 甲都不吸收（盾 %.1f / HP %d）" % [tower.get_shield(), tower.get_hp()],
		absf(tower.get_shield() - 12.0) < 0.001 and tower.get_hp() == 2)
	_check("伤害事件来源 = 阿廖莎（unit=1）text=terrain_push amount=2",
		_has_damage(events, 1, 2, 2.0, "terrain_push"))


func _test_crowbar_aura_true_damage() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [2, 3]},
		{"unit_id": 3, "config": "fatui_towerguard", "side": "ENEMY", "cell": [3, 2]},
	])
	var maxim: UnitState = s.unit_by_id(1)
	var tower: UnitState = s.unit_by_id(3)
	maxim.set_ap(2)
	var events: Array = []
	var action: CrowbarAction = CrowbarAction.new(
		maxim, tower, s.grid, _balance, s.units, events, null, "maxim_crowbar", 4)
	action.step()
	_check("撬棍：塔卫被击退 1 格到 (4,2)", s.grid.get_cell_of(3) == Vector2i(4, 2) and action.pushed)
	_check("撬棍 1 格位移吃失衡被动：塔卫 HP 4→2（-2 真伤），12 盾/4 甲不变（盾 %.1f / HP %d）" % [tower.get_shield(), tower.get_hp()],
		tower.get_hp() == 2 and absf(tower.get_shield() - 12.0) < 0.001)
	_check("撬棍位移触发阿廖莎伤害事件（unit=2 / other=3 / 2 点 / terrain_push）",
		_has_damage(events, 2, 3, 2.0, "terrain_push"))
	# 敌方也可以被任何一方的位移技能移动：移动到 2 格（例如盾击 6 格）按 2×实际格数
	var s2: BattleScenario = _scenario([
		{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "fatui_towerguard", "side": "ENEMY", "cell": [2, 6]},
	])
	var alyosha2: UnitState = s2.unit_by_id(1)
	var tower2: UnitState = s2.unit_by_id(2)
	var field = load("res://scripts/core/imbalance_field.gd").new(s2.units, [])
	var moved: Array = field.on_displaced(s2.grid, tower2.unit_id, Vector2i(2, 6), 2)
	_check("失衡被动按距离 200%：位移 2 格 → 4 点真伤（HP 4→0），盾仍 12",
		tower2.get_hp() == 0 and absf(tower2.get_shield() - 12.0) < 0.001
		and moved.size() == 1 and int((moved[0] as Dictionary).get("damage", -1)) == 4)


func _test_shield_bash_ally_no_aura() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "maxim", "side": "PLAYER", "cell": [6, 5]},
		{"unit_id": 3, "config": "alyosha", "side": "PLAYER", "cell": [2, 2]},
	])
	var tower: UnitState = s.unit_by_id(1)
	var maxim: UnitState = s.unit_by_id(2)
	var confusion = _hediffs.get_definition("confusion")
	tower.set_ap(2)
	var events: Array = []
	var action: ShieldBashAction = ShieldBashAction.new(
		tower, maxim, s.grid, confusion, s.units, ApEconomy.fixed_cost(2, true), events,
		&"fatui_towerguard_steel_bash", 3)
	action.step()
	_check("敌方盾击推动我方：位移 6 格（(6,5)→(12,5)），被推动的是友方 → 不触发对敌军的失衡被动（HP %d / 盾 %.1f）" % [maxim.get_hp(), maxim.get_shield()],
		s.grid.get_cell_of(2) == Vector2i(12, 5) and maxim.get_hp() == 7 and absf(maxim.get_shield()) < 0.001)
	_check("友方被推不产生 terrain_push 伤害事件", not _has_damage(events, 3, 2, 2.0, "terrain_push"))


func _test_aura_inactive() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]},
		{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [2, 3]},
		{"unit_id": 3, "config": "fatui_towerguard", "side": "ENEMY", "cell": [3, 2]},
	])
	var maxim: UnitState = s.unit_by_id(1)
	var alyosha: UnitState = s.unit_by_id(2)
	var tower: UnitState = s.unit_by_id(3)
	alyosha.apply_direct_hp_loss(alyosha.get_hp()) # 倒地 → 不在场
	_check("阿廖莎倒地后 is_active=false", not alyosha.is_active())
	maxim.set_ap(2)
	var events: Array = []
	var action: CrowbarAction = CrowbarAction.new(
		maxim, tower, s.grid, _balance, s.units, events, null, "maxim_crowbar", 4)
	action.step()
	_check("阿廖莎不在场：撬棍位移仍成立（(4,2)）但无失衡真伤（HP 4 / 盾 12）",
		s.grid.get_cell_of(3) == Vector2i(4, 2) and tower.get_hp() == 4
		and absf(tower.get_shield() - 12.0) < 0.001)
	_check("阿廖莎不在场：无 terrain_push 事件", not _has_damage(events, 2, 3, 2.0, "terrain_push"))


func _test_other_life_loss_true_damage() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [2, 2]},
		{"unit_id": 2, "config": "prasatige", "side": "PLAYER", "cell": [8, 8]},
	])
	var tower: UnitState = s.unit_by_id(1)
	var burning = _hediffs.get_definition("burning")
	tower.apply_hediff(burning)
	var tick: int = tower.settle_hediff_at(0)
	_check("燃烧（失去 HP 表述）：每回合 2 点真实伤害，塔卫 12 盾/4 甲不吸收（tick=%d / HP 4→%d / 盾 %.1f）" % [tick, tower.get_hp(), tower.get_shield()],
		tick == 2 and tower.get_hp() == 2 and absf(tower.get_shield() - 12.0) < 0.001)
	var prasatige: UnitState = s.unit_by_id(2)
	var events: Array = []
	var retaliate: RetaliateAction = RetaliateAction.new(prasatige, Vector2i(2, 1), s.grid, s.units, events, 1)
	retaliate.step()
	_check("以牙还牙（伤害事件）：同样直接扣 HP，不碰塔卫护盾（HP 2→1 / 盾 %.1f）" % tower.get_shield(),
		tower.get_hp() == 1 and absf(tower.get_shield() - 12.0) < 0.001)
