extends SceneTree
## 剩余角色技能守卫：阿廖莎（地形/居高临下）、帕拉萨提（双翼/血脉/以牙还牙）、薇斯纳（起飞/意志如钢/冬之凯风）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 阿廖莎 / 帕拉萨提 / 薇斯纳 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())

	# 入场被动
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "rest", "grid_size": [14, 12], "seed": 21,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "rifle_01"},
			{"unit_id": 2, "config": "prasatige", "side": "PLAYER", "cell": [2, 4], "main_weapon": "sword_01"},
			{"unit_id": 3, "config": "vesna", "side": "PLAYER", "cell": [2, 6], "main_weapon": "sword_01"},
			{"unit_id": 4, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var pras: UnitState = scenario.unit_by_id(2)
	var vesna: UnitState = scenario.unit_by_id(3)
	_check("帕拉萨提双翼：15 盾（实际 %.0f）" % pras.get_shield(), absf(pras.get_shield() - 15.0) < 0.001)
	_check("帕拉萨提双翼：ARMOR+3（实际 %.0f）" % pras.attributes.get_final(AttributeSet.ARMOR),
		absf(pras.attributes.get_final(AttributeSet.ARMOR) - 3.0) < 0.001)
	_check("薇斯纳起飞：入场即在飞行", vesna.is_flying())
	_check("薇斯纳意志如钢：控制免疫标记", vesna.has_passive("control_immune"))

	# 地形战术：方向右，击退 1~6 格，每格 2 点
	var alyosha: UnitState = scenario.unit_by_id(1)
	var enemy: UnitState = scenario.unit_by_id(4)
	var enemy_cell_before: Vector2i = scenario.grid.get_cell_of(4)
	alyosha.set_ap(2)
	var terrain: TerrainTacticAction = TerrainTacticAction.new(
		alyosha, Vector2i(1, 0), scenario.grid, scenario.units, DeterministicRng.new(9), [],
		null, 6, 2)
	terrain.step()
	_check("地形战术有命中（%d 个）" % terrain.pushed.size(), terrain.pushed.size() == 1)
	if terrain.pushed.size() == 1:
		var info: Dictionary = terrain.pushed[0]
		var tiles: int = int(info["tiles"])
		_check("击退 1~6 格（%d）" % tiles, tiles >= 1 and tiles <= 6)
		_check("伤害 = 2×格数（%d = %d）" % [int(info["damage"]), tiles * 2], int(info["damage"]) == tiles * 2)
		_check("敌人位置改变", scenario.grid.get_cell_of(4) != enemy_cell_before)
	_check("地形战术不耗 AP（%d）" % alyosha.get_ap(), alyosha.get_ap() == 2)

	# 居高临下：3 次开火后落地
	alyosha.set_ap(2)
	var hg: HighGroundAction = HighGroundAction.new(alyosha, [], 3)
	hg.step()
	_check("进入飞行", alyosha.is_flying())
	_check("可开火次数 3（%d）" % alyosha.flying_shots_left(), alyosha.flying_shots_left() == 3)
	alyosha.consume_flying_shot()
	alyosha.consume_flying_shot()
	_check("两次开火后仍在飞", alyosha.is_flying())
	alyosha.consume_flying_shot()
	_check("三次开火后落地", not alyosha.is_flying())

	# 飞行对命中的影响：地面打飞行 -50%
	var shooter: UnitState = scenario.unit_by_id(4)
	var rifle: WeaponState = scenario.main_weapon_of(4)
	var grid: GridState = scenario.grid
	var vesna_cell: Vector2i = grid.get_cell_of(3)
	var vs_flying: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		shooter, vesna, rifle, grid.get_cell_of(4), vesna_cell, false,
		Callable(grid, "cell_kind_at"), balance, DeterministicRng.new(3), false)
	vesna.set_flying(-1)  # 临时取消飞行再算一次
	vesna._flying = false
	var vs_ground: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		shooter, vesna, rifle, grid.get_cell_of(4), vesna_cell, false,
		Callable(grid, "cell_kind_at"), balance, DeterministicRng.new(3), false)
	if vs_flying.chain != null and vs_ground.chain != null:
		var flying_chance: float = vs_flying.chain.shot_chance
		var ground_chance: float = vs_ground.chain.shot_chance
		_check("地面打飞行命中 -50%%（%.2f vs %.2f）" % [flying_chance, ground_chance],
			absf(flying_chance - ground_chance * 0.5) < 0.001)

	# 以牙还牙：攻击者周围 8 格所有单位吃 1 点（不分敌我）
	var ret_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "ret", "grid_size": [10, 10], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 4], "main_weapon": "fatui_rifle"},
			{"unit_id": 3, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 5], "main_weapon": "fatui_rifle"},
			{"unit_id": 4, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 6], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var ret_pras: UnitState = ret_scenario.unit_by_id(1)
	var near: UnitState = ret_scenario.unit_by_id(2)
	var far: UnitState = ret_scenario.unit_by_id(4)
	var hp_before: int = near.get_hp()
	var ret: RetaliateAction = RetaliateAction.new(
		ret_pras, ret_scenario.grid.get_cell_of(2), ret_scenario.grid, ret_scenario.units, [])
	ret.step()
	_check("以牙还牙命中攻击者（HP %d → %d）" % [hp_before, near.get_hp()], near.get_hp() == hp_before - 1)
	_check("范围外单位不受伤", far.get_hp() == far.get_max_hp())

	# 血脉相连：救人不耗 AP
	var rescue_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "rescue", "grid_size": [10, 8], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [3, 2], "main_weapon": "rifle_01"},
		],
	}, balance, registry)
	var helper: UnitState = rescue_scenario.unit_by_id(1)
	var downed: UnitState = rescue_scenario.unit_by_id(2)
	downed.apply_direct_hp_loss(downed.get_hp() + 999)
	downed.enter_downed(4)
	var ap_before_rescue: int = helper.get_ap()
	var retreat: AssistRetreatAction = AssistRetreatAction.new(
		helper, downed, rescue_scenario.grid.get_cell_of(1), rescue_scenario.grid.get_cell_of(2),
		[], ApEconomy.free_action())
	retreat.step()
	_check("血脉相连：救人成功", retreat.evacuated)
	_check("血脉相连：不耗 AP（%d → %d）" % [ap_before_rescue, helper.get_ap()], helper.get_ap() == ap_before_rescue)

	# 意志如钢：免疫心控
	var vody: UnitState = scenario.unit_by_id(1)
	# 换一个干净场景，避免阿廖莎已被消耗
	var ctrl_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "ctrl", "grid_size": [10, 8], "seed": 5,
		"units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2], "main_weapon": "burst_rifle"},
			{"unit_id": 2, "config": "vesna", "side": "ENEMY", "cell": [4, 4], "main_weapon": "sword_01"},
		],
	}, balance, registry)
	var caster: UnitState = ctrl_scenario.unit_by_id(1)
	var immune_target: UnitState = ctrl_scenario.unit_by_id(2)
	immune_target.element = "anemo"
	immune_target.attributes.set_modifier("test:will", {"WILL": 0.0}, {}, {})
	caster.set_ap(2)
	var control: ControlAction = ControlAction.new(
		caster, [immune_target], balance, DeterministicRng.new(1),
		hediffs.get_definition("control_servant"), hediffs.get_definition("control_crown"), [])
	control.step()
	_check("意志如钢：心控失败", control.controlled_ids.is_empty() and not immune_target.is_controlled())

	# 飞行移动：穿人不穿墙
	var mv_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "fly_move", "grid_size": [10, 8], "seed": 2,
		"units": [
			{"unit_id": 1, "config": "vesna", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [3, 2], "main_weapon": "rifle_01"},
		],
	}, balance, registry)
	var flyer: UnitState = mv_scenario.unit_by_id(1)
	var blocker: UnitState = mv_scenario.unit_by_id(2)
	var mv_pathfinder: BattlePathfinder = mv_scenario.make_pathfinder()
	var ground_range: MoveRange = MoveRange.compute(
		mv_pathfinder, Vector2i(2, 2), 7, 2, false, mv_scenario.grid)
	var fly_range: MoveRange = MoveRange.compute(
		mv_pathfinder, Vector2i(2, 2), 7, 2, true, mv_scenario.grid)
	_check("飞行移动可穿过单位（4,2 可达）", fly_range.is_reachable(Vector2i(4, 2)))
	_check("飞行不能停在单位格（3,2）", not fly_range.is_reachable(Vector2i(3, 2)))
	var fly_path: Array[Vector2i] = mv_pathfinder.find_path(Vector2i(2, 2), Vector2i(4, 2), true)
	var ground_path: Array[Vector2i] = mv_pathfinder.find_path(Vector2i(2, 2), Vector2i(4, 2), false)
	_check("飞行寻路穿过被占格（3,2）", fly_path.has(Vector2i(3, 2)))
	_check("地面寻路绕开被占格（3,2）", not ground_path.has(Vector2i(3, 2)))

	# 以牙还牙：会话级触发（玩家/AI 攻击都走这里）
	var ret_session_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "ret_session", "grid_size": [10, 8], "seed": 4,
		"units": [
			{"unit_id": 1, "config": "prasatige", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	var ret_session: BattleSession = ret_session_scenario.make_session()
	ret_session.set_victory_enabled(false)
	ret_session.begin()
	var ret_defender: UnitState = ret_session_scenario.unit_by_id(1)
	var ret_attacker: UnitState = ret_session_scenario.unit_by_id(2)
	var ret_hp_before: int = ret_attacker.get_hp()
	ret_attacker.set_ap(2)
	var foe_weapon: WeaponState = ret_session_scenario.main_weapon_of(2)
	var foe_attack: AttackAction = AttackAction.new(
		ret_attacker, ret_defender, foe_weapon,
		ret_session_scenario.grid.get_cell_of(2), ret_session_scenario.grid.get_cell_of(1), false,
		Callable(ret_session_scenario.grid, "cell_kind_at"), balance, ret_session.rng, ret_session.event_sink())
	ret_session.director.push(foe_attack)
	ret_session.advance()
	_check("会话级以牙还牙被触发（攻击者 HP %d → %d）" % [ret_hp_before, ret_attacker.get_hp()],
		ret_attacker.get_hp() < ret_hp_before)

	# 冬之凯风：最近两次非等待行动包含冰+风友方
	var cryo_ally: UnitState = ctrl_scenario.unit_by_id(1)
	var anemo_ally: UnitState = ctrl_scenario.unit_by_id(2)
	var ww_unit: UnitState = scenario.unit_by_id(3)  # 薇斯纳
	cryo_ally.element = "cryo"
	anemo_ally.element = "anemo"
	anemo_ally.side = UnitState.Side.PLAYER
	_check("冬之凯风：冰+风 → 激活", WinterWind.should_activate(ww_unit, [cryo_ally, anemo_ally]))
	_check("冬之凯风：顺序无关", WinterWind.should_activate(ww_unit, [anemo_ally, cryo_ally]))
	_check("冬之凯风：只有冰 → 不激活", not WinterWind.should_activate(ww_unit, [cryo_ally]))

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
