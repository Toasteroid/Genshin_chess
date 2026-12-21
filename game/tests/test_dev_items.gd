extends SceneTree
## 2026-12-20：开发者模式专属超模装备验收。
##   ① 数据：dev_rifle（最终必中 / 伤害 8 / 无限弹药）与 dev_armor（ARMOR +10）都标 dev_only；
##   ② UI 配装列表：DevMode 关闭隐藏、开启可见；
##   ③ PartyBuilder：关闭时拒绝装配，开启时可用；
##   ④ BattleScenario：关闭时拒绝 dev_only 武器/护具，开启时正常装配；
##   ⑤ BattleScene 旧请求回退默认并留痕；
##   ⑥ dev_rifle 跨距离/高 DEF/高闪避仍 100% 命中（最终必中），伤害 8。
const UnitState = preload("res://scripts/core/unit_state.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const EquipmentRegistry = preload("res://scripts/systems/combat/equipment_registry.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const AttackResolver = preload("res://scripts/core/attack_resolver.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const DevMode = preload("res://scripts/core/dev_mode.gd")
const PartySelectWidgets = preload("res://scripts/ui/party_select_widgets.gd")
const PartyBuilder = preload("res://scripts/systems/campaign/party_builder.gd")
const BattleSceneClass = preload("res://scripts/ui/battle/battle_scene.gd")
const Reject = preload("res://scripts/ui/battle/reject.gd")

const DEV_CFG: String = "user://dev_items_test.cfg"
var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _equipment: EquipmentRegistry


func _initialize() -> void:
	print("=== 开发者专属装备 ===")
	DevMode.use_storage_for_tests(DEV_CFG)
	_remove_cfg()
	DevMode.set_enabled(false)
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_equipment = EquipmentRegistry.new()
	_equipment.load_all()
	_test_data()
	_test_ui_filter()
	_test_party_builder()
	_test_scenario_gating()
	_test_battle_scene_sanitize()
	_test_guaranteed_hit()
	DevMode.set_enabled(false)
	_remove_cfg()
	DevMode.reset_storage_for_tests()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _remove_cfg() -> void:
	var abs_path: String = ProjectSettings.globalize_path(DEV_CFG)
	if FileAccess.file_exists(DEV_CFG):
		DirAccess.remove_absolute(abs_path)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _test_data() -> void:
	var rifle = _weapons.get_definition("dev_rifle")
	_check("dev_rifle 数据：dev_only / guaranteed_hit / attack 8 / 无限弹药",
		rifle != null and rifle.dev_only and rifle.guaranteed_hit and absf(rifle.attack - 8.0) < 0.001
		and rifle.has_infinite_ammo())
	var armor = _equipment.definition("dev_armor")
	_check("dev_armor 数据：dev_only / ARMOR +10 / armor 槽",
		armor != null and armor.dev_only and armor.slot == "armor" and absf(float(armor.flat.get("ARMOR", 0.0)) - 10.0) < 0.001)
	var normal = _weapons.get_definition("sword_01")
	_check("普通武器 dev_only=false / guaranteed_hit=false", normal != null and not normal.dev_only and not normal.guaranteed_hit)


func _test_ui_filter() -> void:
	DevMode.set_enabled(false)
	var weapons_off: Array[String] = PartySelectWidgets.weapon_ids()
	var armor_off: Array[String] = PartySelectWidgets.equipment_ids("armor")
	_check("DevMode 关闭：配装列表隐藏 dev_rifle / dev_armor",
		not weapons_off.has("dev_rifle") and not armor_off.has("dev_armor"))
	DevMode.set_enabled(true)
	var weapons_on: Array[String] = PartySelectWidgets.weapon_ids()
	var armor_on: Array[String] = PartySelectWidgets.equipment_ids("armor")
	_check("DevMode 开启：配装列表出现 dev_rifle / dev_armor",
		weapons_on.has("dev_rifle") and armor_on.has("dev_armor"))


func _test_party_builder() -> void:
	var builder = PartyBuilder.new()
	var ok_prepare: bool = builder.prepare_from_file("res://data/maps/fairy_village_01.json")
	_check("PartyBuilder 装配 vol1（%s）" % str(builder.errors), ok_prepare and not builder.selected.is_empty())
	if not ok_prepare or builder.selected.is_empty():
		return
	var config: String = builder.selected[0]
	var loadouts: Dictionary = {config: {"main": "dev_rifle", "side": "standard_pistol", "armor": "dev_armor", "gear": ""}}
	builder.build_party(loadouts, false)
	var off_err: String = "; ".join(builder.errors)
	_check("DevMode 关闭：PartyBuilder 拒绝 dev_only 组装（%s）" % off_err,
		not builder.errors.is_empty() and off_err.contains("开发者模式"))
	_check("DevMode 关闭：can_launch=false", not builder.can_launch(loadouts, false))
	var party: Array[Dictionary] = builder.build_party(loadouts, true)
	_check("DevMode 开启：PartyBuilder 允许 dev_only（errors=%s / party=%d）" % [str(builder.errors), party.size()],
		builder.errors.is_empty() and builder.can_launch(loadouts, true)
		and party[0].get("main_weapon", "") == "dev_rifle" and party[0].get("armor", "") == "dev_armor")


func _test_scenario_gating() -> void:
	DevMode.set_enabled(false)
	var s_off: BattleScenario = BattleScenario.from_dict({
		"id": "dev_items_off", "grid_size": [12, 12], "seed": 1,
		"units": [{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]}],
	}, _balance, _weapons)
	s_off.apply_player_loadout("maxim", "dev_rifle", "", "dev_armor", "")
	var err_off: String = "; ".join(s_off.errors)
	_check("DevMode 关闭：BattleScenario 拒绝 dev_only 武器/护具（%s）" % err_off,
		err_off.contains("开发者模式专属") and absf(s_off.unit_by_id(1).attributes.get_final(AttributeSet.ARMOR)) < 0.001)
	DevMode.set_enabled(true)
	var s_on: BattleScenario = BattleScenario.from_dict({
		"id": "dev_items_on", "grid_size": [12, 12], "seed": 1,
		"units": [{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]}],
	}, _balance, _weapons)
	s_on.apply_player_loadout("maxim", "dev_rifle", "", "dev_armor", "")
	var main_def = s_on.main_weapon_of(1).definition if s_on.main_weapon_of(1) != null else null
	_check("DevMode 开启：BattleScenario 接受 dev_rifle + dev_armor（errors=%s / main=%s / ARMOR %.0f）" % [
		str(s_on.errors), main_def.id if main_def != null else "-", s_on.unit_by_id(1).attributes.get_final(AttributeSet.ARMOR)],
		s_on.errors.is_empty() and main_def != null and main_def.id == "dev_rifle"
		and absf(s_on.unit_by_id(1).attributes.get_final(AttributeSet.ARMOR) - 10.0) < 0.001)


func _test_battle_scene_sanitize() -> void:
	DevMode.set_enabled(false)
	var scene = BattleSceneClass.new()
	var member: Dictionary = {"config": "maxim", "main_weapon": "dev_rifle", "side_weapon": "standard_pistol",
		"armor": "dev_armor", "gear": ""}
	var clean: Dictionary = scene._sanitize_dev_loadout(member)
	scene.free()
	_check("BattleScene：关闭开发者模式时旧请求 dev 装备回退单位默认（main=%s / armor=%s / side=%s）" % [
		str(clean.get("main_weapon", "")), str(clean.get("armor", "")), str(clean.get("side_weapon", ""))],
		clean.get("main_weapon", "") == "sword_01" and clean.get("armor", "") == ""
		and clean.get("side_weapon", "") == "standard_pistol")
	_check("BattleScene：回退走 Reject 留痕（不静默）",
		not Reject.recent().is_empty() and Reject.recent()[-1].contains("开发者"))


func _test_guaranteed_hit() -> void:
	DevMode.set_enabled(true)
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "dev_rifle_hit", "grid_size": [20, 12], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "maxim", "side": "PLAYER", "cell": [2, 2]},
			{"unit_id": 2, "config": "fatui_towerguard", "side": "ENEMY", "cell": [8, 2]},
		],
	}, _balance, _weapons)
	s.apply_player_loadout("maxim", "dev_rifle", "", "", "")
	var maxim: UnitState = s.unit_by_id(1)
	var tower: UnitState = s.unit_by_id(2)
	var weapon = s.main_weapon_of(1)
	var cell_kind: Callable = func(_c: Vector2i) -> int: return CellKind.Type.OPEN
	var pv = AttackResolver.preview_volley(maxim, tower, weapon, s.grid.get_cell_of(1), s.grid.get_cell_of(2), false, cell_kind, _balance)
	_check("dev_rifle：距离 6 格（超出必中区）打 DEF13 塔卫，预判命中率仍 100%%（legal=%s / hit=%.0f%% / 闪避=%.1f%%）" % [
		str(pv.legal), pv.hit_chance * 100.0, pv.evasion * 100.0],
		pv.legal and absf(pv.hit_chance - 1.0) < 0.0001 and pv.evasion > 0.2)
	# 真实结算：必中 + 武器攻击 8（塔卫 4 甲/20% 近战远程减伤 → 2.4 伤害进护盾）
	var volley = AttackResolver.resolve_volley(
		maxim, tower, weapon, s.grid.get_cell_of(1), s.grid.get_cell_of(2), false,
		cell_kind, _balance, DeterministicRng.new(99), false)
	_check("dev_rifle 真实开火：必中（any_hit=%s / 每发伤害 %.1f）且护盾被削 %.1f" % [
		str(volley.any_hit), volley.chain.damage_per_hit if volley.chain != null else -1.0, volley.total_shield_damage],
		volley.any_hit and absf(volley.chain.damage_per_hit - 2.4) < 0.001
		and absf(tower.get_shield() - (12.0 - 2.4)) < 0.001 and tower.get_hp() == 4)
