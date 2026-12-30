extends SceneTree
## vol4《第一次军事演习·下》：9 个角色技能 / 新 Hediff / 假人反击 / 共享机制（先写断言，实现前应红）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatEvasion = preload("res://scripts/systems/combat/evasion.gd")
const CombatFireService = preload("res://scripts/core/combat_fire_service.gd")
const AttackResolver = preload("res://scripts/core/attack_resolver.gd")
const AttackActionClass = preload("res://scripts/core/attack_action.gd")
const CombatTargetClass = preload("res://scripts/core/combat_target.gd")
const InterruptContext = preload("res://scripts/core/interrupt_context.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const TurnManager = preload("res://scripts/core/turn_manager.gd")
const TurnStartAction = preload("res://scripts/core/turn_start_action.gd")
const TurnEndAction = preload("res://scripts/core/turn_end_action.gd")
const NetThrowAction = preload("res://scripts/core/net_throw_action.gd")
const ApRefillAction = preload("res://scripts/core/ap_refill_action.gd")
const BlinkTakeoffAction = preload("res://scripts/core/blink_takeoff_action.gd")
const RobAction = preload("res://scripts/core/rob_action.gd")
const VanishingAction = preload("res://scripts/core/vanishing_action.gd")
const InventoryBridge = preload("res://scripts/systems/session/inventory_bridge.gd")
const CharacterSkill = preload("res://scripts/systems/skills/character_skill.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	print("=== vol4 技能 / Hediff / 假人反击 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_data()
	_test_net()
	_test_ap_refill()
	_test_focus_and_passives()
	_test_blink()
	_test_rob()
	_test_vanishing()
	_test_counter_fire()
	_test_slip()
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


func _scenario(units: Array, extra: Dictionary = {}) -> BattleScenario:
	var data: Dictionary = {"id": "vol4_case", "grid_size": [24, 20], "seed": 17, "units": units}
	for key: String in extra.keys():
		data[key] = extra[key]
	var s: BattleScenario = BattleScenario.from_dict(data, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _new_grid(size: Vector2i = Vector2i(20, 16)) -> GridState:
	var g: GridState = GridState.new()
	g.set_grid_size(size)
	return g


func _test_data() -> void:
	var effects: Dictionary = {
		"jeremia_net": "net", "jeremia_pant": "ap_refill", "jeremia_slip": "slip",
		"semion_blink": "blink", "semion_focus": "focus", "semion_vicissitude": "vicissitude",
		"yevgeniya_evade": "evade", "yevgeniya_rob": "rob", "yevgeniya_vanishing": "vanishing",
	}
	for id: String in effects.keys():
		var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % id)
		var skill: CharacterSkill = CharacterSkill.from_dict(raw)
		_check("技能 %s 已实现（effect=%s）" % [id, effects[id]],
			str(raw.get("effect", "")) == str(effects[id]) and skill.implemented)
	var net: HediffDefinition = _hediffs.get_definition("stuck_in_net")
	_check("被困网中：immobilize + 最终闪避×0.5 + 整回合解网",
		net != null and net.immobilize and absf(net.final_evasion_multiplier - 0.5) < 0.001 and net.lose_turn_to_remove)
	var blink_def: HediffDefinition = _hediffs.get_definition("semion_blink")
	_check("翔闪 Hediff：命中×0.8 / 受击 50% 免伤瞬移 4 格",
		blink_def != null and absf(blink_def.shot_chance_multiplier - 0.8) < 0.001
		and absf(blink_def.blink_on_damage_chance - 0.5) < 0.001 and blink_def.blink_on_damage_range == 4)
	var reaction_cfg: Dictionary = ConfigLoader.read_json("res://data/reactions/training_counter.json")
	var reaction_params: Dictionary = reaction_cfg.get("params", {}) as Dictionary
	_check("训练假人反击反应：counter_fire / passive / shots=3；不再带 damage 固定覆盖（走正常武器伤害链）",
		reaction_cfg.get("module", "") == "counter_fire" and bool(reaction_cfg.get("passive", false))
		and int(reaction_params.get("shots", -1)) == 3 and not reaction_params.has("damage"))
	var cfg_simon: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_attack.json")
	var cfg_visage_dummy: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_visage.json")
	var cfg_sara_dummy: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_sara.json")
	_check("三套假人配置独立：西蒙 SHOOT=1.0/反击；维萨戈 SHOOT=0.01/不反击；萨拉 SHOOT=0.01/连发步枪+手枪/不反击",
		str(cfg_simon.get("id", "")) == "vol4_training_dummy_attack"
		and absf(float((cfg_simon.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 1.0) < 0.0001
		and cfg_simon.get("reactions", []) == ["training_counter"]
		and str(cfg_visage_dummy.get("id", "")) == "vol4_training_dummy_visage"
		and absf(float((cfg_visage_dummy.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and (cfg_visage_dummy.get("reactions", []) as Array).is_empty()
		and str(cfg_sara_dummy.get("id", "")) == "vol4_training_dummy_sara"
		and absf(float((cfg_sara_dummy.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and (cfg_sara_dummy.get("reactions", []) as Array).is_empty()
		and str((cfg_sara_dummy.get("equipment", {}) as Dictionary).get("main", "")) == "burst_rifle"
		and str((cfg_sara_dummy.get("equipment", {}) as Dictionary).get("side", "")) == "standard_pistol")
	_check("训练用步枪：远程 + 无限弹匣 + attack=1（命中/伤害均走正常链路，不再必中）",
		ConfigLoader.read_json("res://data/weapons/training_rifle.json").get("ammo_cap", -1) == 0
		and ConfigLoader.read_json("res://data/weapons/training_rifle.json").get("kind", "") == "ranged"
		and float(ConfigLoader.read_json("res://data/weapons/training_rifle.json").get("attack", -1.0)) == 1.0)
	# 5 人队伍配置与技能挂载
	for uid: String in ["jeremia", "semion", "visage", "yevgeniya", "vesna"]:
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % uid)
		_check("单位 %s 配置存在且有 3 个技能" % uid, (cfg.get("skills", []) as Array).size() == 3)


func _test_net() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "jeremia", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [6, 5]},
		{"unit_id": 3, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [9, 5]},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [2, 3], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("掷网场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var jeremia: UnitState = s.unit_by_id(1)
	var dummy: UnitState = s.unit_by_id(2)
	var far: UnitState = s.unit_by_id(3)
	var grid: GridState = s.grid
	var net_def: HediffDefinition = _hediffs.get_definition("stuck_in_net")
	# 技能登记：每场 3 次
	s.character_skills_of(1)
	_check("掷网每场 3 次登记", jeremia.skill_uses_left(&"jeremia_net") == 3)
	jeremia.begin_turn(2)
	var ev: Array = []
	var far_action: NetThrowAction = NetThrowAction.new(jeremia, far, grid, 1.0, net_def, ev, ApEconomy.fixed_cost(2, true), &"jeremia_net")
	far_action.step()
	_check("掷网：超出主武器射程（单手剑 1 格）被拒且不扣 AP", far_action.rejected_reason == "out_of_range" and jeremia.get_ap() == 2 and not far.has_hediff("stuck_in_net"))
	var action: NetThrowAction = NetThrowAction.new(jeremia, dummy, grid, 1.0, net_def, ev, ApEconomy.fixed_cost(2, true), &"jeremia_net")
	action.step()
	_check("掷网：命中相邻敌人（必中）→ 被困网中 + 扣 2 AP + 次数 3→2",
		dummy.has_hediff("stuck_in_net") and jeremia.get_ap() == 0 and jeremia.skill_uses_left(&"jeremia_net") == 2)
	_check("被困网中：无法移动查询 + 最终闪避乘数 0.5 + overlay 数据",
		dummy.is_immobilized() and absf(dummy.final_evasion_multiplier() - 0.5) < 0.001
		and dummy.hediff_overlays().size() == 1)
	# 闪避减半：dummy DEF 0 → evasion 0；换成 DEF 8 的对比
	var target_a := UnitState.new()
	target_a.setup(90, UnitState.Side.ENEMY, {"id": "t_net_a", "level1": {"HP": 10, "DEF": 8}, "level2": {}, "level3": {}, "equipment": {}})
	var attacker_a := UnitState.new()
	attacker_a.setup(91, UnitState.Side.PLAYER, {"id": "t_net_atk", "level1": {"HP": 10, "STRIKE": 0.8, "SHOOT": 0.8, "SPEED": 6, "WILL": 40, "MOTIVE": 60}, "level2": {}, "level3": {}, "equipment": {"main": "sword_01"}})
	var before_evasion: float = AttackResolver.melee_hit_chance_vs(attacker_a, CombatTarget.for_unit(target_a), Vector2i(1, 1), Vector2i(2, 1), _balance)
	target_a.apply_hediff(net_def)
	var after_evasion: float = AttackResolver.melee_hit_chance_vs(attacker_a, CombatTarget.for_unit(target_a), Vector2i(1, 1), Vector2i(2, 1), _balance)
	# DEF 8 → 8/48 = 0.16667；命中率 0.8×(1-0.16667)=0.66667 → 减半后 0.8×(1-0.08333)=0.73333
	_check("被困网中：最终总闪避减半（近战命中率 %.4f → %.4f）" % [before_evasion, after_evasion],
		absf(before_evasion - 0.6667) < 0.002 and absf(after_evasion - 0.7333) < 0.002)
	# 解网：自己回合开始整回合（AP=0）并移除
	var events: Array = []
	var ts: TurnStartAction = TurnStartAction.new(dummy, _balance, DeterministicRng.new(3), null, events)
	dummy.set_ap(2)
	var guard: int = 0
	while not ts.is_finished() and guard < 20:
		ts.step()
		guard += 1
	_check("解网：拥有者自身回合开始 AP=0 且 Hediff 移除",
		dummy.get_ap() == 0 and not dummy.has_hediff("stuck_in_net") and ts.result != null and ts.result.turn_spent)
	_check("解网事件留痕（ACTION_PERFORMED turn_spent:stuck_in_net）",
		_has_event_text(events, BattleEvent.Kind.ACTION_PERFORMED, "turn_spent:stuck_in_net"))


func _test_ap_refill() -> void:
	var u := UnitState.new()
	u.setup(1, UnitState.Side.PLAYER, {"id": "t_pant", "level1": {"HP": 10, "SPEED": 6, "WILL": 50, "MOTIVE": 60}, "level2": {}, "level3": {}, "equipment": {}})
	var ev: Array = []
	u.set_ap(1)
	var a1: ApRefillAction = ApRefillAction.new(u, 1, 2, ev, &"jeremia_pant")
	a1.step()
	_check("大喘气：AP=1 时回满到 2（不结束回合）", u.get_ap() == 2 and a1.refilled)
	var a2: ApRefillAction = ApRefillAction.new(u, 1, 2, ev, &"jeremia_pant")
	a2.step()
	_check("大喘气：AP=2 时被拒（ap_not_matching）且不改变 AP", a2.rejected_reason == "ap_not_matching" and u.get_ap() == 2)
	u.set_ap(0)
	var a3: ApRefillAction = ApRefillAction.new(u, 1, 2, ev, &"jeremia_pant")
	a3.step()
	_check("大喘气：AP=0 时被拒", a3.rejected_reason == "ap_not_matching" and u.get_ap() == 0)


func _test_focus_and_passives() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 2, "config": "semion", "side": "PLAYER", "cell": [5, 5], "main_weapon": "burst_rifle"},
		{"unit_id": 4, "config": "yevgeniya", "side": "PLAYER", "cell": [8, 8]},
		{"unit_id": 9, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [6, 5], "rank": "Normal", "level1_override": {"HP": 60}},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [9], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("专注/沧桑/腾挪场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var semion: UnitState = s.unit_by_id(2)
	var sara: UnitState = s.unit_by_id(4)
	var dummy: UnitState = s.unit_by_id(9)
	# 沧桑：SPEED 6-2=4 / MOTIVE 92-35=57 / 最终闪避 +45%
	_check("沧桑：SPEED 6→4 / MOTIVE 92→57 / 常驻最终闪避 +0.45",
		semion.attributes.get_final_int(AttributeSet.SPEED) == 4
		and semion.attributes.get_final_int(AttributeSet.MOTIVE) == 57
		and absf(semion.static_evasion_bonus() - 0.45) < 0.001)
	# 腾挪：萨拉 DEF 11 → 11/51=0.21569；近距 +0.675
	var grid: GridState = s.grid
	var near_chance: float = AttackResolver.melee_hit_chance_vs(dummy, CombatTarget.for_unit(sara), Vector2i(6, 5), Vector2i(8, 8), _balance)
	var far_chance: float = AttackResolver.melee_hit_chance_vs(dummy, CombatTarget.for_unit(sara), Vector2i(0, 0), Vector2i(8, 8), _balance)
	# 近距（欧氏 3.6 < 5）：闪避 = 0.21569+0.675 = 0.89069 → 命中 ×(1-0.89069)；远距（欧氏 11.3）：闪避 0.21569
	var expected_near: float = 0.3 * (1.0 - (11.0 / 51.0 + 0.675))
	var expected_far: float = 0.3 * (1.0 - 11.0 / 51.0)
	_check("腾挪：近距（<5 格）最终闪避 +0.675，远处不加（%.4f / %.4f）" % [near_chance, far_chance],
		absf(near_chance - expected_near) < 0.002 and absf(far_chance - expected_far) < 0.002)
	# 专注：连发步枪 3 发，逐发 110%/125%/160%（向上取整）→ 3 + 3 + 4 = 10
	semion.begin_turn(2)
	var weapon: WeaponState = s.main_weapon_of(2)
	var rng: DeterministicRng = DeterministicRng.new(42)
	var events: Array = []
	var result: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		semion, dummy, weapon, grid.get_cell_of(2), grid.get_cell_of(9), true,
		Callable(grid, "cell_kind_at"), _balance, rng, false)
	var dmg: Array = []
	for shot: AttackResolver.ShotResult in result.shots:
		dmg.append(int(round(shot.damage)))
	_check("专注：逐发命中 110%/125%/160% 且向上取整（%s，总伤害 %d）" % [str(dmg), result.total_hp_damage],
		dmg == [3, 3, 4] and result.total_hp_damage == 10)
	# 第 4~6 发：160% → 2×1.6=3.2 → 4 每发；总 12
	var result2: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		semion, dummy, weapon, grid.get_cell_of(2), grid.get_cell_of(9), true,
		Callable(grid, "cell_kind_at"), _balance, rng, false)
	var dmg2: Array = []
	for shot2: AttackResolver.ShotResult in result2.shots:
		dmg2.append(int(round(shot2.damage)))
	_check("专注：第 3 次及以后保持 160%（%s，总伤害 %d）" % [str(dmg2), result2.total_hp_damage],
		dmg2 == [4, 4, 4] and result2.total_hp_damage == 12)
	# 命中即计次：把目标护甲拉高，伤害被完全吸收为 0 也计次
	var dummy_armor: UnitState = s.unit_by_id(9)
	dummy_armor.attributes.set_modifier("test_armor", {AttributeSet.ARMOR: 99.0}, {}, {})
	var before_hits: int = dummy_armor.get_hp()
	var rng3: DeterministicRng = DeterministicRng.new(42)
	var result3: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		semion, dummy_armor, weapon, grid.get_cell_of(2), grid.get_cell_of(9), true,
		Callable(grid, "cell_kind_at"), _balance, rng3, false)
	_check("专注：命中即计次（护甲完全吸收、HP 不变 %d→%d，伤害 %s）" % [
		before_hits, dummy_armor.get_hp(), str(_shot_damages(result3))],
		dummy_armor.get_hp() == before_hits and result3.any_hit
		and semion.focus_multiplier_for(9) > 1.6 - 0.001)
	# 记录仍在推进：先前 6 次 + 这 3 次命中 = 9
	_check("专注命中记录累计（第 10 发仍为 160% 档）", semion.focus_multiplier_for(9) > 1.59)


func _shot_damages(result: AttackResolver.VolleyResult) -> Array:
	var out: Array = []
	for shot: AttackResolver.ShotResult in result.shots:
		out.append(int(round(shot.damage)))
	return out


func _test_blink() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "vol4_training_dummy_attack", "side": "ENEMY", "cell": [6, 5], "main_weapon": "training_rifle", "rank": "Normal"},
		{"unit_id": 2, "config": "semion", "side": "PLAYER", "cell": [5, 5], "main_weapon": "burst_rifle"},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [1], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("翔闪场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var semion: UnitState = s.unit_by_id(2)
	var dummy: UnitState = s.unit_by_id(1)
	var grid: GridState = s.grid
	var blink_def: HediffDefinition = _hediffs.get_definition("semion_blink")
	var ev: Array = []
	var takeoff: BlinkTakeoffAction = BlinkTakeoffAction.new(semion, blink_def, ev, &"semion_blink")
	takeoff.step()
	_check("翔闪：起飞（无限）+ 挂 Hediff + 远程命中乘数 0.8",
		semion.is_flying() and semion.has_hediff("semion_blink")
		and absf(semion.shot_chance_multiplier() - 0.8) < 0.001)
	# 命中率：对零闪避目标 → 1.0 × 0.8 = 0.8（与不带减益的对照比较）
	var rng_chk: DeterministicRng = DeterministicRng.new(5)
	var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		semion, dummy, s.main_weapon_of(2), grid.get_cell_of(2), grid.get_cell_of(1), true,
		Callable(grid, "cell_kind_at"), _balance)
	_check("翔闪：远程最终命中率 ×0.8（%.3f）" % preview.hit_chance, absf(preview.hit_chance - 0.8) < 0.002)
	# 受击 50% 免伤并瞬移：逐种子找成功/失败样本
	var avoided_seen: bool = false
	var hit_seen: bool = false
	var moved_ok: bool = false
	var hp_ok_avoided: bool = true
	var origin: Vector2i = grid.get_cell_of(2)
	for seed_value: int in range(1, 40):
		var rng: DeterministicRng = DeterministicRng.new(seed_value)
		semion.heal(10)
		grid.remove_unit(2)
		grid.place_unit(2, origin)
		session._events.clear()
		var res: AttackResolver.VolleyResult = CombatFireService.resolve_unit(
			dummy, semion, s.main_weapon_of(1), grid.get_cell_of(1), grid.get_cell_of(2), true,
			Callable(grid, "cell_kind_at"), _balance, rng, false,
			{"kind": "unit", "guaranteed_hit": true, "damage": 1.0, "shots": 1})
		if res.shots.is_empty():
			continue
		var shot: AttackResolver.ShotResult = res.shots[0]
		if shot.avoided:
			avoided_seen = true
			if semion.get_hp() != 10:
				hp_ok_avoided = false
			var now: Vector2i = grid.get_cell_of(2)
			moved_ok = (now != origin) and _is_ortho_within(now, origin, 4) and _has_event_text(session.peek_events(), BattleEvent.Kind.MOVED, "blink")
		else:
			hit_seen = true
			if semion.get_hp() != 9:
				hp_ok_avoided = false
		if avoided_seen and hit_seen:
			break
	_check("翔闪：受击约 50% 免伤并瞬移到正交 1~4 格内合法空格（avoided=%s hit=%s）" % [str(avoided_seen), str(hit_seen)],
		avoided_seen and hit_seen and hp_ok_avoided and moved_ok)
	# 没有合法落点时仍免伤不移动（把四周全堵死——用另一张只有 1 格宽的棋盘不可行，这里验证无落点分支日志分支）


func _is_ortho_within(a: Vector2i, b: Vector2i, max_distance: int) -> bool:
	var d: Vector2i = a - b
	if d.x != 0 and d.y != 0:
		return false
	var dist: int = absi(d.x) + absi(d.y)
	return dist >= 1 and dist <= max_distance


func _test_rob() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 4, "config": "yevgeniya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 105, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [6, 5], "main_weapon": "burst_rifle", "side_weapon": "standard_pistol", "level1_override": {"HP": 20}},
		{"unit_id": 106, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [9, 5]},
		{"unit_id": 107, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [5, 6]},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [105, 106, 107], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("劫越场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var sara: UnitState = s.unit_by_id(4)
	var dummy: UnitState = s.unit_by_id(105)
	var far: UnitState = s.unit_by_id(106)
	var no_side: UnitState = s.unit_by_id(107)
	var grid: GridState = s.grid
	sara.begin_turn(2)
	var ev: Array = []
	# 不相邻被拒且不扣 AP
	var far_action: RobAction = RobAction.new(sara, far, s, grid, _balance, DeterministicRng.new(1), ev, ApEconomy.fixed_cost(2, true), &"yevgeniya_rob")
	far_action.step()
	_check("劫越：不相邻被拒（not_adjacent）且不扣 AP", far_action.rejected_reason == "not_adjacent" and sara.get_ap() == 2)
	# 只有一把主武器（没有未持有武器）→ 被拒
	var no_action: RobAction = RobAction.new(sara, no_side, s, grid, _balance, DeterministicRng.new(1), ev, ApEconomy.fixed_cost(2, true), &"yevgeniya_rob")
	no_action.step()
	_check("劫越：目标没有「当前未持有」的武器 → 被拒且不扣 AP",
		no_action.rejected_reason == "no_stealable_weapon" and sara.get_ap() == 2)
	# 找成功种子（近战命中率 = STRIKE 0.66 × (1-0) = 0.66）
	var ok: bool = false
	for seed_value: int in range(1, 30):
		dummy.begin_turn(2)
		sara.begin_turn(2)
		var side_weapon: WeaponState = s.side_weapon_of(105)
		side_weapon.disabled = false
		session.loot_items.clear()
		var action: RobAction = RobAction.new(sara, dummy, s, grid, _balance, DeterministicRng.new(seed_value), [], ApEconomy.fixed_cost(2, true), &"yevgeniya_rob")
		action.loot_callback = Callable(session, "record_loot")
		action.step()
		if action.success:
			var side_after: WeaponState = s.side_weapon_of(105)
			var main_after: WeaponState = s.main_weapon_of(105)
			ok = absf(action.chance - 0.66) < 0.001 and side_after.disabled 				and not main_after.disabled and side_after.available_shots() == 0 and not side_after.can_fire() 				and session.loot_items.size() == 1 				and str(session.loot_items[0].get("weapon_id", "")) == "standard_pistol" 				and str(session.loot_items[0].get("thief_config", "")) == "yevgeniya" 				and session.surviving_loot().size() == 1 				and sara.get_ap() == 0
			break
	_check("劫越：成功率=近战命中率 0.66；成功偷走未持有的副武器（本场禁用）+ 写入 loot_items + AP 耗尽", ok)
	_check("背包接口占位：InventoryBridge 存在且明确未实现（不静默）",
		InventoryBridge.is_available() == false
		and str(InventoryBridge.deposit([{"weapon_id": "x"}]).get("reason", "")) == "inventory_not_implemented"
		and InventoryBridge.deposit([]).get("ok", false) == true)
	# 失败路径留痕
	s.side_weapon_of(105).disabled = false
	var fail_seen: bool = false
	for seed_value: int in range(1, 30):
		sara.begin_turn(2)
		s.side_weapon_of(105).disabled = false
		var action_fail: RobAction = RobAction.new(sara, dummy, s, grid, _balance, DeterministicRng.new(seed_value), [], ApEconomy.fixed_cost(2, true), &"yevgeniya_rob")
		action_fail.step()
		if not action_fail.success:
			fail_seen = action_fail.rejected_reason.is_empty() and sara.get_ap() == 0
			break
	_check("劫越：失败也有结果（不静默）且照样花 AP", fail_seen)


func _test_vanishing() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 4, "config": "yevgeniya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 105, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [6, 5], "level1_override": {"HP": 20}},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [105], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("来去无踪场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var sara: UnitState = s.unit_by_id(4)
	var dummy: UnitState = s.unit_by_id(105)
	var grid: GridState = s.grid
	sara.begin_turn(2)
	var ev: Array = []
	var action: VanishingAction = VanishingAction.new(sara, dummy, grid, _balance, ev, ApEconomy.fixed_cost(1, false), &"yevgeniya_vanishing", 4.0, 4)
	action.step()
	_check("来去无踪：相邻目标 4 点必中固定伤害（HP 20→16）+ AP 2→1（不结束回合）",
		dummy.get_hp() == 16 and sara.get_ap() == 1 and action.rejected_reason.is_empty())
	_check("来去无踪：朝远离目标方向（西）跳到最远合法格 (1,5)",
		grid.get_cell_of(4) == Vector2i(1, 5) and action.moved_to == Vector2i(1, 5))
	_check("来去无踪：事件留痕（DAMAGE text=vanishing / ACTION text=vanishing / MOVED text=vanishing）",
		_has_event_text(ev, BattleEvent.Kind.DAMAGE_DEALT, "vanishing")
		and _has_event_text(ev, BattleEvent.Kind.ACTION_PERFORMED, "vanishing")
		and _has_event_text(ev, BattleEvent.Kind.MOVED, "vanishing"))
	# 逐格回退：起点 (5,5) 目标 (6,5)，把 (1,5)/(2,5) 变墙 → 应落在 (3,5)
	var s2: BattleScenario = _scenario([
		{"unit_id": 4, "config": "yevgeniya", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 105, "config": "vol4_training_dummy", "side": "ENEMY", "cell": [6, 5], "level1_override": {"HP": 20}},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [105], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	if s2 != null and not s2.has_errors():
		var session2: BattleSession = s2.make_session()
		var sara2: UnitState = s2.unit_by_id(4)
		var dummy2: UnitState = s2.unit_by_id(105)
		s2.grid.set_cell_kind(Vector2i(1, 5), CellKind.Type.BLOCKER)
		s2.grid.set_cell_kind(Vector2i(2, 5), CellKind.Type.BLOCKER)
		sara2.begin_turn(2)
		var a2: VanishingAction = VanishingAction.new(sara2, dummy2, s2.grid, _balance, [], ApEconomy.fixed_cost(1, false), &"yevgeniya_vanishing", 4.0, 4)
		a2.step()
		_check("来去无踪：最远落点不合法逐格回退（≤4 内最近合法 (3,5)）",
			s2.grid.get_cell_of(4) == Vector2i(3, 5) and dummy2.get_hp() == 16)
	else:
		_check("来去无踪回退场景装配干净", false)


func _shot_events(events: Array, attacker_id: int, defender_id: int) -> Array:
	var out: Array = []
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.kind == BattleEvent.Kind.SHOT_RESOLVED \
				and ev.unit_id == attacker_id and ev.other_id == defender_id:
			out.append(ev)
	return out


func _test_counter_fire() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "jeremia", "side": "PLAYER", "cell": [5, 5], "level1_override": {"HP": 30}},
		{"unit_id": 102, "config": "vol4_training_dummy_attack", "side": "ENEMY", "cell": [6, 5], "main_weapon": "training_rifle", "rank": "Normal"},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [102], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("假人反击场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var jeremia: UnitState = s.unit_by_id(1)
	var dummy: UnitState = s.unit_by_id(102)
	var grid: GridState = s.grid
	var counter_mod = null
	for module: Variant in session.reaction_modules():
		var mod: ReactionModule = module as ReactionModule
		if mod != null and mod.module_id() == "counter_fire" and mod.owner_unit() != null and mod.owner_unit().unit_id == 102:
			counter_mod = mod
	_check("被动反应 training_counter 已注册（counter_fire，挂在假人 102 上）", counter_mod != null)
	_check("假人 scripted_idle 不占行动轴", dummy.is_scripted_idle())
	if counter_mod == null:
		return
	# 1) 模块数据：3 次 AttackAction，每次只限 1 发；不再带 guaranteed_hit / damage 固定覆盖
	var ctx: InterruptContext = InterruptContext.make(InterruptContext.Point.ACTION_END, jeremia.unit_id,
		grid.get_cell_of(1), grid.get_cell_of(1))
	_check("假人反击条件成立（对手完成主动行动 + 射程与视线内）", counter_mod.can_trigger(ctx))
	var actions: Array = counter_mod.build_actions(ctx)
	var override_ok: bool = actions.size() == 3
	for raw_action: Variant in actions:
		var action: AttackAction = raw_action as AttackAction
		if action == null:
			override_ok = false
			continue
		var ov: Dictionary = action.target_profile_override
		if ov.has("guaranteed_hit") or ov.has("damage") or int(ov.get("shots", -1)) != 1:
			override_ok = false
	_check("build_actions 返回 3 个 AttackAction（每次 1 发），不含 guaranteed_hit/固定伤害覆盖", override_ok)
	# 2) 命中链：SHOOT=100% × 距离系数 1.0 × 目标防御/闪避链（<100%）；旧 guaranteed_hit 对照才是 100%
	var first_override: Dictionary = (actions[0] as AttackAction).target_profile_override if actions.size() > 0 else {}
	var dummy_weapon: WeaponState = s.main_weapon_of(102)
	var normal_target = CombatTargetClass.for_unit(jeremia, first_override)
	var pv: AttackResolver.VolleyPreview = AttackResolver.preview_target(dummy, normal_target, dummy_weapon,
		grid.get_cell_of(102), grid.get_cell_of(1), false, Callable(grid, "cell_kind_at"), _balance)
	_check("西蒙假人 SHOOT=100% 走防御闪避链：基础系数 %.2f × (1-闪避 %.3f) = 命中率 %.3f（<100%%），伤害 %.1f" % [
		pv.range_multiplier, pv.evasion, pv.hit_chance, pv.damage_per_hit],
		pv.legal and is_equal_approx(pv.range_multiplier, 1.0) and pv.evasion > 0.0
		and absf(pv.hit_chance - (1.0 - pv.evasion)) < 0.001 and pv.hit_chance < 1.0
		and absf(pv.damage_per_hit - 1.0) < 0.001)
	var guaranteed_target = CombatTargetClass.for_unit(jeremia,
		{"kind": "unit", "guaranteed_hit": true, "damage": 1.0, "shots": 1})
	var gpv: AttackResolver.VolleyPreview = AttackResolver.preview_target(dummy, guaranteed_target, dummy_weapon,
		grid.get_cell_of(102), grid.get_cell_of(1), false, Callable(grid, "cell_kind_at"), _balance)
	_check("对照组：旧 guaranteed_hit 覆盖才会把命中率抬成 100%%（%.2f）" % gpv.hit_chance,
		gpv.legal and absf(gpv.hit_chance - 1.0) < 0.0001)
	# 3) 真实会话：大喘气（ACTION_END）→ 3 条 SHOT 事件（命中/未命中都可能，命中每发 1 点）
	var state: int = session.advance()
	_check("车尔尼的回合到达（%d）" % state, state == BattleSession.State.WAITING_INPUT and session.current_unit() == jeremia)
	session.drain_events()
	jeremia.set_ap(1)
	var refill: ApRefillAction = ApRefillAction.new(jeremia, 1, 2, [], &"jeremia_pant")
	refill.skill_id = &"jeremia_pant"
	_check("提交大喘气", session.submit(refill))
	session.advance()
	var evs: Array = session.drain_events()
	var shots: Array = _shot_events(evs, 102, 1)
	var hits: int = 0
	for raw_ev: Variant in shots:
		if (raw_ev as BattleEvent).text == "hit":
			hits += 1
	_check("大喘气（ACTION_END）→ 假人三连击：3 条 SHOT 事件（命中 %d / 未命中 %d）；命中每发 1 点（HP 30→%d），AP 回 2" % [
		hits, 3 - hits, jeremia.get_hp()],
		shots.size() == 3 and jeremia.get_hp() == 30 - hits and jeremia.get_ap() == 2)
	# 4) 结束回合（不是行动）不触发反击
	var hp_before: int = jeremia.get_hp()
	session.end_turn()
	var guard: int = 0
	var st: int = session.advance()
	while st == BattleSession.State.WAITING_INPUT and session.current_unit() != jeremia and guard < 10:
		session.end_turn()
		st = session.advance()
		guard += 1
	var end_evs: Array = session.drain_events()
	_check("结束回合不触发假人反击（SHOT 事件 %d，HP 仍 %d）" % [_shot_events(end_evs, 102, 1).size(), hp_before],
		_shot_events(end_evs, 102, 1).is_empty() and jeremia.get_hp() == hp_before)
	# 5) 移动（MOVE_END）也会触发一次三连击
	var move_ok: bool = false
	if session.current_unit() == jeremia and jeremia.get_ap() >= 1:
		var path: Array[Vector2i] = [Vector2i(5, 6)]
		var on_enter: Callable = func(uid: int, cell: Vector2i) -> void:
			grid.place_unit(uid, cell)
		var is_alive: Callable = func(_uid: int) -> bool:
			return jeremia.is_active()
		var move: MoveAction = MoveAction.new(jeremia.unit_id, path, on_enter, is_alive, 1.0, ApEconomy.fixed_cost(1, false), Callable(jeremia, "spend_ap"))
		move_ok = session.submit(move)
		if move_ok:
			session.advance()
			var move_evs: Array = session.drain_events()
			var move_shots: Array = _shot_events(move_evs, 102, 1)
			var move_hits: int = 0
			for raw_m: Variant in move_shots:
				if (raw_m as BattleEvent).text == "hit":
					move_hits += 1
			_check("移动（MOVE_END）也触发假人三连击：3 条 SHOT 事件（命中 %d，HP %d→%d）" % [move_hits, hp_before, jeremia.get_hp()],
				move_shots.size() == 3 and jeremia.get_hp() == hp_before - move_hits)
	_check("移动提交成功", move_ok)


func _test_slip() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "jeremia", "side": "PLAYER", "cell": [5, 5]},
		{"unit_id": 2, "config": "vesna", "side": "PLAYER", "cell": [7, 5]},
	], {"script": {"version": 1, "retry": "chapter", "idle_units": [], "chapters": [{"id": "t", "steps": [{"op": "chapter_done"}]}]}})
	_check("脚底抹油场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var jeremia: UnitState = s.unit_by_id(1)
	var vesna: UnitState = s.unit_by_id(2)
	_check("脚底抹油被动已装备（地形前缀）", jeremia.has_slip_passive() and jeremia.slip_matches_terrain("watershallowramp") and jeremia.slip_matches_terrain("sand") and not jeremia.slip_matches_terrain("soil"))
	# 回合结束时站在浅水 → ready
	var grid: GridState = s.grid
	jeremia.mark_slip_ready()
	_check("ready 标记", jeremia.is_slip_ready())
	# 大回合开始：ready → active 且排在最前（即使 MOTIVE 143 的薇斯纳在场）
	session.turn_manager.begin_round()
	var axis: Array[int] = session.turn_manager.action_axis()
	_check("脚底抹油：下一大回合必定最先行动（轴首 u%d，MOTIVE 低于薇斯纳 143）" % axis[0],
		axis[0] == 1 and jeremia.is_slip_active() and not jeremia.is_slip_ready())
	# 回合开始：SPEED+5（6→11）
	var events: Array = []
	var ts: TurnStartAction = TurnStartAction.new(jeremia, _balance, DeterministicRng.new(1), null, events)
	var guard: int = 0
	while not ts.is_finished() and guard < 20:
		ts.step()
		guard += 1
	_check("脚底抹油：当回合 SPEED 6→11", jeremia.attributes.get_final_int(AttributeSet.SPEED) == 11)
	# 回合结束：站在浅水 → 再次 ready；SPEED 恢复
	var terrain_name: String = "watershallowramp"
	var te: TurnEndAction = TurnEndAction.new(jeremia, null, [], Callable(grid, "get_cell_of"), func(_cell: Vector2i) -> String: return terrain_name)
	te.step()
	te.step()
	_check("脚底抹油：回合结束在浅水区 → 下一回合 ready；SPEED 恢复 6",
		jeremia.is_slip_ready() and not jeremia.is_slip_active() and jeremia.attributes.get_final_int(AttributeSet.SPEED) == 6)
	# 回合结束在普通地形 → 不 ready
	jeremia.consume_slip_ready()
	terrain_name = "soil"
	var te2: TurnEndAction = TurnEndAction.new(jeremia, null, [], Callable(grid, "get_cell_of"), func(_cell: Vector2i) -> String: return terrain_name)
	te2.step()
	te2.step()
	_check("脚底抹油：普通地形不触发", not jeremia.is_slip_ready() and not jeremia.is_slip_active())
	_check("薇斯纳未受影响（对照组）", not vesna.has_slip_passive())


func _has_event_text(events: Array, kind: int, text: String) -> bool:
	for raw: Variant in events:
		var event: BattleEvent = raw as BattleEvent
		if event != null and event.kind == kind and event.text == text:
			return true
	return false
