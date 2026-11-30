extends SceneTree
## 尸体 + 沃雅妮莎控制链守卫（第一批）：
## 尸体：死亡留尸、撤场不留；控制：成功率/位阶门槛/补满/加冕；与海为敌：自杀留尸/不算击杀/刷新 CD/清易伤。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 尸体 + 心控（沃雅妮莎）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())

	# 成功率公式
	_check("WILL 0 → 115%（上限 100%）", absf(ControlFormula.success_chance(0.0) - 1.0) < 0.001)
	_check("WILL 15 → 100%", absf(ControlFormula.success_chance(15.0) - 1.0) < 0.001)
	_check("WILL 50 → 65%", absf(ControlFormula.success_chance(50.0) - 0.65) < 0.001)
	_check("Normal/Elite 可控、Inscribed/BOSS 不可控",
		ControlFormula.can_control("Normal") and ControlFormula.can_control("Elite")
		and not ControlFormula.can_control("Inscribed") and not ControlFormula.can_control("BOSS"))

	# 尸体：死亡留尸 / 撤场不留
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "corpse_test", "grid_size": [12, 10], "seed": 3,
		"units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2], "main_weapon": "burst_rifle"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 5], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [7, 7], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var session: BattleSession = scenario.make_session()
	session.set_victory_enabled(false)
	session.begin()
	var enemy: UnitState = session.units[1]
	var leave_enemy: UnitState = session.units[2]
	var dead_cell: Vector2i = scenario.grid.get_cell_of(enemy.unit_id)
	enemy.apply_direct_hp_loss(enemy.get_hp() + 999)
	leave_enemy.leave_battle()
	session.advance()
	_check("死亡原地留尸（%s）" % str(dead_cell), session.corpses.has(dead_cell))
	_check("撤场不留尸（%s）" % str(scenario.grid.get_cell_of(leave_enemy.unit_id)),
		not session.corpses.has(scenario.grid.get_cell_of(leave_enemy.unit_id)))
	_check("尸体数 1（实际 %d）" % session.corpses.count(), session.corpses.count() == 1)

	# 控制：成功率 100% 的情形（WILL 归零），加冕补满 + DMGPLUS +3 + 自身易伤
	var scenario2: BattleScenario = BattleScenario.from_dict({
		"id": "control_test", "grid_size": [12, 10], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2], "main_weapon": "burst_rifle"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 6], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var session2: BattleSession = scenario2.make_session()
	var caster: UnitState = scenario2.unit_by_id(1)
	var target: UnitState = scenario2.unit_by_id(2)
	target.attributes.set_modifier("test:will", {"WILL": 0.0}, {}, {})
	target.apply_direct_hp_loss(target.get_hp() - 1)   # 掉到 1 血，验证补满
	var hp_before: int = target.get_hp()
	caster.set_ap(2)
	var servant: HediffDefinition = hediffs.get_definition("control_servant")
	var crown: HediffDefinition = hediffs.get_definition("control_crown")
	var dmg_before: float = target.attributes.get_final(AttributeSet.DMGPLUS)
	var control: ControlAction = ControlAction.new(
		caster, [target], balance, session2.rng, servant, crown, [])
	control.step()
	_check("控制成功（%s）" % str(control.controlled_ids), control.controlled_ids.size() == 1)
	_check("目标转为玩家侧（side=%d）" % target.side, target.side == UnitState.Side.PLAYER and target.is_controlled())
	_check("控制时补满 HP（%d → %d）" % [hp_before, target.get_hp()], target.get_hp() == target.get_max_hp())
	_check("仆从 DMGPLUS +3（%.0f → %.0f）" % [dmg_before, target.attributes.get_final(AttributeSet.DMGPLUS)],
		absf(target.attributes.get_final(AttributeSet.DMGPLUS) - dmg_before - 3.0) < 0.001)
	_check("自身易伤 ARMOR -1（%.1f）" % caster.attributes.get_final(AttributeSet.ARMOR),
		absf(caster.attributes.get_final(AttributeSet.ARMOR) + 1.0) < 0.001)
	_check("控制名单记在施法者身上", caster.controlled_ids().has(target.unit_id))
	_check("施法结束回合（AP %d）" % caster.get_ap(), caster.get_ap() <= 0)

	# 位阶门槛：Inscribed 不可控
	var scenario3: BattleScenario = BattleScenario.from_dict({
		"id": "control_rank", "grid_size": [12, 10], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2], "main_weapon": "burst_rifle"},
			{"unit_id": 2, "config": "fatui_7thguard_captain", "side": "ENEMY", "cell": [4, 4], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var inscribed: UnitState = scenario3.unit_by_id(2)
	inscribed.rank = "Inscribed"
	inscribed.attributes.set_modifier("test:will", {"WILL": 0.0}, {}, {})
	var caster3: UnitState = scenario3.unit_by_id(1)
	caster3.set_ap(2)
	var rank_action: ControlAction = ControlAction.new(
		caster3, [inscribed], balance, DeterministicRng.new(7), servant, crown, [])
	rank_action.step()
	_check("Inscribed 不可控", rank_action.controlled_ids.is_empty() and inscribed.side == UnitState.Side.ENEMY)

	# 与海为敌：自杀留尸（不算击杀）、刷新 CD、清易伤
	caster.set_ap(2)
	caster.set_skill_cd(&"vodyanitsa_charm", 6)
	var sea: SeaSuicideAction = SeaSuicideAction.new(caster, &"vodyanitsa_charm", "control_crown", [])
	sea.units = session2.units
	sea.step()
	_check("被控敌人自杀（killed=%s）" % str(sea.killed_ids), sea.killed_ids.size() == 1 and target.is_dead())
	_check("自杀后不再受控", not target.is_controlled())
	_check("控制名单清空", caster.controlled_ids().is_empty())
	_check("伴尔共沦 CD 刷新为 0", caster.get_skill_cd(&"vodyanitsa_charm") == 0)
	_check("加冕易伤被移除", not caster.has_hediff("control_crown"))
	session2.advance()
	var suicide_cell: Vector2i = scenario2.grid.get_cell_of(target.unit_id)
	_check("自杀位置留尸（%s）" % str(suicide_cell), session2.corpses.has(suicide_cell))
	var enemy_kills: int = 0
	for unit: UnitState in session2.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_dead():
			enemy_kills += 1
	_check("自杀不计入敌人击杀（%d）" % enemy_kills, enemy_kills == 0)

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
