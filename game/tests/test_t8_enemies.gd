extends SceneTree
## T8 敌方角色：4 个新敌人 + 军事演习/迷茫等 Hediff + 新公用动作 + AI 策略/profile 行为。
## 先写断言（实现前应红）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const TargetState = preload("res://scripts/core/target_state.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatDamage = preload("res://scripts/systems/combat/damage.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const HediffSelfAction = preload("res://scripts/core/hediff_self_action.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const AiDecision = preload("res://scripts/core/ai/ai_decision.gd")
const AiBrain = preload("res://scripts/core/ai/ai_brain.gd")
const AiWeights = preload("res://scripts/core/ai/ai_weights.gd")
const AiDriver = preload("res://scripts/core/ai/ai_driver.gd")
const AiSkillActions = preload("res://scripts/core/ai/ai_skill_actions.gd")
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")
const CharacterSkill = preload("res://scripts/systems/skills/character_skill.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const HediffDefinition = preload("res://scripts/systems/combat/hediff_definition.gd")

const P_AREA_CAST = "res://scripts/core/area_strike_cast_action.gd"
const P_BASH = "res://scripts/core/shield_bash_action.gd"
const P_ROCKET = "res://scripts/core/rocket_burst_action.gd"
const P_SHIELD = "res://scripts/core/self_shield_action.gd"
const P_STYLE_ART = "res://scripts/core/ai/styles/ai_style_artillery.gd"
const P_STYLE_TOWER = "res://scripts/core/ai/styles/ai_style_towerguard.gd"
const P_STYLE_GHOST = "res://scripts/core/ai/styles/ai_style_ghost.gd"
const P_STYLE_MUTANT = "res://scripts/core/ai/styles/ai_style_mutant.gd"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	print("=== T8 敌方角色 / Hediff / AI ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	var hediff_ok: bool = _hediffs.load_all()
	_check("HediffRegistry 加载全部定义", hediff_ok)
	_test_files()
	_test_data_and_profiles()
	_test_military_exercise()
	_test_ghost_data()
	_test_area_strike_cast()
	_test_shield_bash()
	_test_tower_buffs_and_confusion()
	_test_mutant_shield_and_rocket()
	_test_ai_decisions()
	_test_ai_driver_flows()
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


func _load_script(path: String) -> GDScript:
	return load(path) as GDScript


func _unit(p_id: int, p_side: int, hp: int = 10, extra: Dictionary = {}) -> UnitState:
	var config: Dictionary = {
		"id": "t8_unit_%d" % p_id,
		"level1": {"HP": hp, "SPEED": 6, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "ARMOR": 0, "SHIELD": 0, "DMGMUL": 0, "DMGPLUS": 0},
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


func _scenario(units: Array, extra: Dictionary = {}) -> BattleScenario:
	var data: Dictionary = {"id": "t8_case", "grid_size": [24, 20], "seed": 17, "units": units}
	for key: String in extra.keys():
		data[key] = extra[key]
	return BattleScenario.from_dict(data, _balance, _weapons)


func _with_hediff_lookup(s: BattleScenario) -> BattleScenario:
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _test_files() -> void:
	for id: String in ["fatui_blizzard_artillery", "fatui_towerguard", "fatui_mutant", "fatui_ghost"]:
		_check("单位文件 %s.json" % id, FileAccess.file_exists("res://data/units/%s.json" % id))
	for path: String in [P_AREA_CAST, P_BASH, P_ROCKET, P_SHIELD, P_STYLE_ART, P_STYLE_TOWER, P_STYLE_GHOST, P_STYLE_MUTANT]:
		_check("实现文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	# Hediff 索引包含所需项
	var index_text: String = FileAccess.get_file_as_string("res://data/hediffs/_index.json")
	for hid: String in ["military_exercise", "confusion", "ghost_ethereal", "ghost_veil", "towerguard_mobility", "towerguard_bulwark"]:
		_check("Hediff 已登记 %s" % hid, index_text.contains(hid + ".json"))


func _test_data_and_profiles() -> void:
	var expect: Dictionary = {
		"fatui_blizzard_artillery": {"hp": 6, "speed": 3, "shoot": 0.55, "strike": 0.60, "motive": 76, "def": 6, "armor": 0, "role": "strike", "rank": "Elite"},
		"fatui_towerguard": {"hp": 4, "speed": 8, "shoot": 0.34, "strike": 0.36, "motive": 146, "def": 13, "armor": 4, "role": "shield", "rank": "Elite"},
		"fatui_mutant": {"hp": 5, "speed": 5, "shoot": 0.55, "strike": 0.55, "motive": 102, "def": 1, "armor": 0, "role": "strike", "rank": "Normal"},
		"fatui_ghost": {"hp": 3, "speed": 6, "shoot": 0.50, "strike": 0.50, "motive": 133, "def": 0, "armor": 0, "role": "support", "rank": "Elite"},
	}
	for id: String in expect.keys():
		var ex: Dictionary = expect[id]
		var s: BattleScenario = _scenario([
			{"unit_id": 1, "config": id, "side": "ENEMY", "cell": [2, 2]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
		])
		s = _with_hediff_lookup(s)
		_check("%s 装配干净（%s）" % [id, str(s.errors)], s != null and not s.has_errors())
		if s == null or s.has_errors():
			continue
		var u: UnitState = s.unit_by_id(1)
		if u == null:
			_check("%s 单位存在" % id, false)
			continue
		var attrs: AttributeSet = u.attributes
		_check("%s 属性与文档一致" % id,
			u.get_max_hp() == int(ex["hp"]) and attrs.get_final_int(AttributeSet.SPEED) == int(ex["speed"])
			and absf(attrs.get_final(AttributeSet.SHOOT) - float(ex["shoot"])) < 0.001
			and absf(attrs.get_final(AttributeSet.STRIKE) - float(ex["strike"])) < 0.001
			and int(round(attrs.get_final(AttributeSet.MOTIVE))) == int(ex["motive"])
			and absf(attrs.get_final(AttributeSet.DEF) - float(ex["def"])) < 0.001
			and absf(attrs.get_final(AttributeSet.ARMOR) - float(ex["armor"])) < 0.001
			and u.side == UnitState.Side.ENEMY)
		_check("%s 装备 主 fatui_rifle / 副 fatui_pistol" % id,
			s.main_weapon_of(1) != null and s.main_weapon_of(1).definition.id == "fatui_rifle"
			and s.side_weapon_of(1) != null and s.side_weapon_of(1).definition.id == "fatui_pistol")
		var profile: Dictionary = ContentRegistryClass.load_ai_profile(str(s._ai_profile_ids.get(1, "")))
		_check("%s AI 有独立 profile+style" % id, not profile.is_empty() and not str(profile.get("style", "")).is_empty())
		var style: String = str(s.ai_style_of(1))
		_check("%s AI style 已加载（%s）" % [id, style], style != "" and AiStyleRegistry.by_id(StringName(style)) != null)
		var skills: Array = s.character_skills_of(1)
		var implemented: bool = true
		for raw: Variant in skills:
			var skill: CharacterSkill = raw as CharacterSkill
			if not skill.is_passive() and not skill.implemented:
				implemented = false
		_check("%s 全部主动技能已实现（%d 个技能）" % [id, skills.size()], skills.size() >= 1 and implemented)

	# 初始护盾
	var st: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [2, 2]},
		{"unit_id": 2, "config": "fatui_mutant", "side": "ENEMY", "cell": [4, 2]},
		{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
	]))
	_check("护盾装配场景干净（%s）" % str(st.errors), st != null and not st.has_errors())
	if st != null and not st.has_errors():
		var tower: UnitState = st.unit_by_id(1)
		var mutant: UnitState = st.unit_by_id(2)
		_check("塔卫入场护盾 12/12", absf(tower.get_shield() - 12.0) < 0.001 and absf(tower.skill_shield_cap() - 12.0) < 0.001)
		_check("异变者入场护盾 1，上限 10", absf(mutant.get_shield() - 1.0) < 0.001 and absf(mutant.skill_shield_cap() - 10.0) < 0.001)


func _test_military_exercise() -> void:
	var s: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [2, 2], "start_hediffs": ["military_exercise"]},
		{"unit_id": 2, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [4, 2], "start_hediffs": ["military_exercise"]},
		{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
	]))
	_check("军事演习场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null:
		return
	var session: BattleSession = s.make_session()
	var line: UnitState = s.unit_by_id(1)
	var artillery: UnitState = s.unit_by_id(2)
	_check("军事演习：线列军 SHOOT 0.5 × 0.7 = 0.35 / DMGPLUS -1",
		line.has_hediff("military_exercise") and absf(line.attributes.get_final(AttributeSet.SHOOT) - 0.35) < 0.001
		and absf(line.attributes.get_final(AttributeSet.DMGPLUS) + 1.0) < 0.001)
	_check("军事演习：炮手 SHOOT 0.55 × 0.7 = 0.385 / DMGPLUS -1",
		absf(artillery.attributes.get_final(AttributeSet.SHOOT) - 0.385) < 0.001
		and absf(artillery.attributes.get_final(AttributeSet.DMGPLUS) + 1.0) < 0.001)
	var def: HediffDefinition = _hediffs.get_definition("military_exercise")
	_check("军事演习定义：SHOOT 百分比 -0.3 / DMGPLUS flat -1 / 不随回合衰减",
		def != null and absf(float(def.percent_per_stack.get("SHOOT", 0.0)) + 0.3) < 0.001
		and absf(float(def.flat_per_stack.get("DMGPLUS", 0.0)) + 1.0) < 0.001 and not def.advance_on_turn)


func _test_ghost_data() -> void:
	var s: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_ghost", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [15, 15]},
	]))
	_check("幽灵装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	s.make_session()
	var ghost: UnitState = s.unit_by_id(1)
	_check("幽灵入场：无实体固定伤害 1（incoming_damage_fixed=1）",
		ghost.has_hediff("ghost_ethereal") and ghost.incoming_damage_fixed() == 1)
	_check("幽灵入场：幽灵隐现激活 → 不可被攻击 / 不可选中",
		ghost.has_hediff("ghost_veil") and ghost.is_untargetable() and not ghost.can_be_targeted())
	var hp_before: int = ghost.get_hp()
	ghost.apply_damage(9.0)
	_check("隐现中任何伤害都影响不到它（HP 不变）", ghost.get_hp() == hp_before)
	ghost.remove_hediff("ghost_veil")
	ghost.apply_damage(9.0)
	_check("显形后无实体：9 点伤害固定只掉 1", ghost.get_hp() == hp_before - 1 and ghost.can_be_targeted())


func _test_area_strike_cast() -> void:
	var cls: GDScript = _load_script(P_AREA_CAST)
	_check("AreaStrikeCastAction 存在", cls != null)
	if cls == null:
		return
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 16))
	var caster: UnitState = _unit(1, UnitState.Side.ENEMY, 6)
	var player: UnitState = _unit(2, UnitState.Side.PLAYER, 10)
	grid.place_unit(1, Vector2i(15, 8))
	grid.place_unit(2, Vector2i(5, 8))
	caster.begin_turn(2)
	var events: Array = []
	var action = cls.new(caster, [Vector2i(5, 8)], grid, [caster, player], events, ApEconomy.fixed_cost(2, true), "fatui_artillery_burning_wings", 12, 2, 0)
	action.skill_id = &"fatui_artillery_burning_wings"
	action.step()
	var strike: Dictionary = caster.area_strikes()[0]
	_check("燃烧羽翼：设置 21 格预警区域 / 12 伤害 / 无 CD；AP 2 → 0",
		caster.has_area_strike() and (strike.get("cells", []) as Array).size() == 21
		and int(strike.get("damage", 0)) == 12 and str(strike.get("label", "")) == "fatui_artillery_burning_wings"
		and caster.get_ap() == 0 and action.rejected_reason.is_empty())
	# 中心必须在我方单位格（不能是空格）
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(20, 16))
	var caster2: UnitState = _unit(11, UnitState.Side.ENEMY, 6)
	var player2: UnitState = _unit(12, UnitState.Side.PLAYER, 10)
	grid2.place_unit(11, Vector2i(15, 8))
	grid2.place_unit(12, Vector2i(5, 8))
	caster2.begin_turn(2)
	var empty_ev: Array = []
	var bad = cls.new(caster2, [Vector2i(3, 3)], grid2, [caster2, player2], empty_ev, ApEconomy.fixed_cost(2, true), "fatui_artillery_burning_wings", 12, 2, 0)
	bad.step()
	_check("燃烧羽翼：非我方单位格作为中心被拒（%s）且不扣 AP" % bad.rejected_reason,
		bad.rejected_reason == "no_target_center" and caster2.get_ap() == 2 and not caster2.has_area_strike())


func _test_shield_bash() -> void:
	var cls: GDScript = _load_script(P_BASH)
	_check("ShieldBashAction 存在", cls != null)
	if cls == null:
		return
	var confusion: HediffDefinition = _hediffs.get_definition("confusion")
	_check("迷茫定义：AP 上限 -1 / 持续 1 回合 / 不可叠加",
		confusion != null and confusion.ap_max_delta == -1 and confusion.duration_turns == 1 and confusion.max_stacks == 1)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(16, 12))
	var tower: UnitState = _unit(1, UnitState.Side.ENEMY, 4)
	var target: UnitState = _unit(2, UnitState.Side.PLAYER, 10)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(6, 5))
	tower.begin_turn(2)
	var events: Array = []
	var action = cls.new(tower, target, grid, confusion, [tower, target], ApEconomy.fixed_cost(2, true), events, &"fatui_towerguard_steel_bash", 3)
	action.skill_id = &"fatui_towerguard_steel_bash"
	action.step()
	_check("盾击：正交相邻目标沿塔卫→目标方向击退 6 格（(6,5)→(12,5)），无伤害（HP 10）",
		grid.get_cell_of(2) == Vector2i(12, 5) and target.get_hp() == 10 and action.rejected_reason.is_empty())
	_check("盾击：命中即附加迷茫；AP 2 → 0；CD 3",
		target.has_hediff("confusion") and tower.get_ap() == 0 and tower.get_skill_cd(&"fatui_towerguard_steel_bash") == 3)
	var saw_bash: bool = false
	var saw_moved: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "shield_bash" and e.tag == "fatui_towerguard_steel_bash":
			saw_bash = true
		if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 2:
			saw_moved = true
	_check("事件：MOVED(target) + shield_bash（tag=skill_id）", saw_bash and saw_moved)
	# 斜向被拒
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(16, 12))
	var tower2: UnitState = _unit(11, UnitState.Side.ENEMY, 4)
	var target2: UnitState = _unit(12, UnitState.Side.PLAYER, 10)
	grid2.place_unit(11, Vector2i(5, 5))
	grid2.place_unit(12, Vector2i(6, 6))
	tower2.begin_turn(2)
	var diag = cls.new(tower2, target2, grid2, confusion, [tower2, target2], ApEconomy.fixed_cost(2, true), [], &"fatui_towerguard_steel_bash", 3)
	diag.step()
	_check("盾击：斜向相邻被拒（%s）且不扣 AP" % diag.rejected_reason,
		diag.rejected_reason == "not_adjacent" and tower2.get_ap() == 2)
	# 被挡也上迷茫
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(16, 12))
	var tower3: UnitState = _unit(21, UnitState.Side.ENEMY, 4)
	var target3: UnitState = _unit(22, UnitState.Side.PLAYER, 10)
	var blocker: UnitState = _unit(23, UnitState.Side.ENEMY, 4)
	grid3.place_unit(21, Vector2i(5, 5))
	grid3.place_unit(22, Vector2i(6, 5))
	grid3.place_unit(23, Vector2i(7, 5))
	tower3.begin_turn(2)
	var blocked = cls.new(tower3, target3, grid3, confusion, [tower3, target3, blocker], ApEconomy.fixed_cost(2, true), [], &"fatui_towerguard_steel_bash", 3)
	blocked.step()
	_check("盾击：完全被挡（仍在 (6,5)）仍附加迷茫",
		grid3.get_cell_of(22) == Vector2i(6, 5) and target3.has_hediff("confusion"))


func _test_tower_buffs_and_confusion() -> void:
	var speed_def: HediffDefinition = _hediffs.get_definition("towerguard_mobility")
	var wall_def: HediffDefinition = _hediffs.get_definition("towerguard_bulwark")
	_check("如流星一般 Hediff：SPEED +3 / 持续 1 回合", speed_def != null
		and absf(float(speed_def.flat_per_stack.get("SPEED", 0.0)) - 3.0) < 0.001 and speed_def.duration_turns == 1)
	_check("如磐石一般 Hediff：SHOOT_DIM/STRIKE_DIM +0.30（绝对值）/ 持续 1 回合", wall_def != null
		and absf(float(wall_def.flat_per_stack.get("SHOOT_DIM", 0.0)) - 0.30) < 0.001
		and absf(float(wall_def.flat_per_stack.get("STRIKE_DIM", 0.0)) - 0.30) < 0.001 and wall_def.duration_turns == 1)
	var s: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [2, 2]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
	]))
	if s == null or s.has_errors():
		_check("塔卫场景装配干净", false)
		return
	s.make_session()
	var tower: UnitState = s.unit_by_id(1)
	tower.begin_turn(2)
	var ev: Array = []
	var a1: HediffSelfAction = HediffSelfAction.new(tower, speed_def, ev, ApEconomy.fixed_cost(0, false))
	a1.step()
	var a2: HediffSelfAction = HediffSelfAction.new(tower, wall_def, ev, ApEconomy.fixed_cost(0, false))
	a2.step()
	_check("塔卫 0 AP 双增益：SPEED 8 → 11 / SHOOT_DIM 0.2 → 0.5 / STRIKE_DIM 0.2 → 0.5 / AP 仍 2",
		tower.attributes.get_final_int(AttributeSet.SPEED) == 11
		and absf(tower.attributes.get_final(AttributeSet.SHOOT_DIM) - 0.5) < 0.001
		and absf(tower.attributes.get_final(AttributeSet.STRIKE_DIM) - 0.5) < 0.001 and tower.get_ap() == 2)
	_check("双增益均已挂上", tower.has_hediff("towerguard_mobility") and tower.has_hediff("towerguard_bulwark"))


func _test_mutant_shield_and_rocket() -> void:
	var shield_cls: GDScript = _load_script(P_SHIELD)
	var rocket_cls: GDScript = _load_script(P_ROCKET)
	_check("SelfShieldAction / RocketBurstAction 存在", shield_cls != null and rocket_cls != null)
	if shield_cls == null or rocket_cls == null:
		return
	# 龟裂皮肤
	var s: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_mutant", "side": "ENEMY", "cell": [2, 2]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
	]))
	_check("异变者场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	s.make_session()
	var mutant: UnitState = s.unit_by_id(1)
	mutant.begin_turn(2)
	var ev: Array = []
	var shield_act = shield_cls.new(mutant, 2.0, ApEconomy.fixed_cost(0, false), ev, &"fatui_mutant_cracked_skin", 1)
	shield_act.step()
	_check("龟裂皮肤：护盾 1 → 3，AP 仍 2，CD 1", absf(mutant.get_shield() - 3.0) < 0.001
		and mutant.get_ap() == 2 and mutant.get_skill_cd(&"fatui_mutant_cracked_skin") == 1)
	# 火箭：命中率 = 当前 SHOOT（含军事演习）= 0.385；射程 16；需要 LoS；每场 1 次
	var s2: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_mutant", "side": "ENEMY", "cell": [2, 2], "start_hediffs": ["military_exercise"]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 2], "level1_override": {"HP": 30}},
		{"unit_id": 3, "config": "vesna", "side": "PLAYER", "cell": [20, 2]},
	], {}))
	_check("异变者火箭场景装配干净（%s）" % str(s2.errors), s2 != null and not s2.has_errors())
	if s2 == null or s2.has_errors():
		return
	_check("火箭技能数据：uses_per_battle=1 / shots=2 / damage=2 / range=16",
		s2.character_skills_of(1).size() > 1)
	var rocket_skill: CharacterSkill = null
	for raw: Variant in s2.character_skills_of(1):
		if str((raw as CharacterSkill).id) == "fatui_mutant_spring_rocket":
			rocket_skill = raw as CharacterSkill
	_check("火箭技能字段：uses_per_battle=1 / shots=2 / damage=2 / range_tiles=16",
		rocket_skill != null and rocket_skill.uses_per_battle == 1 and rocket_skill.shots == 2
		and rocket_skill.damage == 2 and rocket_skill.range_tiles == "16")
	s2.make_session()
	var m2: UnitState = s2.unit_by_id(1)
	var target: UnitState = s2.unit_by_id(2)
	m2.begin_turn(2)
	var before_hp: int = target.get_hp()
	var rocket_ev: Array = []
	var rocket = rocket_cls.new(m2, target, s2.grid, 16, 2, 2, _balance, DeterministicRng.new(23), rocket_ev,
		ApEconomy.fixed_cost(2, true), &"fatui_mutant_spring_rocket", 0)
	rocket.skill_id = &"fatui_mutant_spring_rocket"
	rocket.step()
	# 预期命中数与 HP 变化（每发命中伤害 = final_damage(2, DMGMUL, DMGPLUS=-1, SHOOT_DIM=0, ARMOR=0, floor)）
	var probe_rng: DeterministicRng = DeterministicRng.new(23)
	var expected_hits: int = 0
	for i: int in 2:
		if probe_rng.roll_chance(0.385):
			expected_hits += 1
	var per_hit: float = CombatDamage.final_damage(2.0, 0.0, -1.0, 0.0, 0.0, _balance.damage_floor)
	var expected_loss: int = 0
	for i: int in expected_hits:
		expected_loss += int(floor(per_hit))
	_check("火箭：命中率 = 当前 SHOOT 0.385（%.3f），2 发独立判定，命中 %d 发" % [rocket.shot_chance, expected_hits],
		absf(rocket.shot_chance - 0.385) < 0.001 and rocket.shots_fired == 2 and rocket.hit_count == expected_hits)
	_check("火箭：每发伤害走正常伤害链（attack 2 + DMGPLUS -1 = 1；HP %d → %d）" % [before_hp, target.get_hp()],
		absf(rocket.damage_per_hit - per_hit) < 0.001 and target.get_hp() == before_hp - expected_loss)
	_check("火箭：每场一次（已用掉）且 AP 2 → 0", m2.skill_uses_left(&"fatui_mutant_spring_rocket") == 0 and m2.get_ap() == 0)
	var restored_m2: UnitState = UnitState.new()
	restored_m2.load_from_dict(m2.to_dict(), Callable(_hediffs, "get_definition"))
	_check("火箭：每场次数随存档保存（恢复后剩 %d 次）" % restored_m2.skill_uses_left(&"fatui_mutant_spring_rocket"),
		restored_m2.skill_uses_left(&"fatui_mutant_spring_rocket") == 0)
	# 伤害端：守方 SHOOT_DIM/ARMOR 生效（attack2 + DMGPLUS-1 = 1；×0.8 - 0.2 = 0.6）
	var grid_def: GridState = GridState.new()
	grid_def.set_grid_size(Vector2i(24, 20))
	var m_def: UnitState = _unit(41, UnitState.Side.ENEMY, 5, {"level1": {"SHOOT": 0.55}, "level2": {"DMGPLUS": -1}})
	var t_def: UnitState = _unit(42, UnitState.Side.PLAYER, 30, {"level2": {"SHOOT_DIM": 0.2, "ARMOR": 0.2}})
	m_def.grant_skill(&"fatui_mutant_spring_rocket", {"uses_per_battle": 1})
	grid_def.place_unit(41, Vector2i(2, 2))
	grid_def.place_unit(42, Vector2i(8, 2))
	m_def.begin_turn(2)
	var def_rocket = rocket_cls.new(m_def, t_def, grid_def, 16, 2, 2, _balance, DeterministicRng.new(5), [],
		ApEconomy.fixed_cost(2, true), &"fatui_mutant_spring_rocket", 0)
	def_rocket.step()
	_check("火箭伤害链：attack2 + DMGPLUS(-1) → SHOOT_DIM0.2 → ARMOR0.2 = 0.6（实际 %.2f）" % def_rocket.damage_per_hit,
		absf(def_rocket.damage_per_hit - 0.6) < 0.001 and def_rocket.rejected_reason.is_empty())
	var rocket_ev2: Array = []
	var rocket2 = rocket_cls.new(m2, target, s2.grid, 16, 2, 2, _balance, DeterministicRng.new(23), rocket_ev2,
		ApEconomy.fixed_cost(1, true), &"fatui_mutant_spring_rocket", 0)
	rocket2.step()
	_check("火箭：第二次使用被拒（%s）" % rocket2.rejected_reason, rocket2.rejected_reason == "no_uses_left")
	# 无 LoS / 超射程
	var grid_wall: GridState = GridState.new()
	grid_wall.set_grid_size(Vector2i(24, 20))
	var m3: UnitState = _unit(31, UnitState.Side.ENEMY, 5)
	var t3: UnitState = _unit(32, UnitState.Side.PLAYER, 30)
	m3.grant_skill(&"fatui_mutant_spring_rocket", {"uses_per_battle": 1})
	grid_wall.place_unit(31, Vector2i(2, 2))
	grid_wall.place_unit(32, Vector2i(8, 2))
	grid_wall.set_cell_kind(Vector2i(5, 2), CellKind.Type.IMPASSABLE_COVER)
	m3.begin_turn(2)
	var no_los_ev: Array = []
	var blocked_rocket = rocket_cls.new(m3, t3, grid_wall, 16, 2, 2, _balance, DeterministicRng.new(1), no_los_ev,
		ApEconomy.fixed_cost(2, true), &"fatui_mutant_spring_rocket", 0)
	blocked_rocket.step()
	_check("火箭：无视线被拒（%s）且不消耗次数/AP" % blocked_rocket.rejected_reason,
		blocked_rocket.rejected_reason == "no_line_of_sight" and m3.skill_uses_left(&"fatui_mutant_spring_rocket") == 1 and m3.get_ap() == 2)
	var t4: UnitState = _unit(33, UnitState.Side.PLAYER, 30)
	var grid_far: GridState = GridState.new()
	grid_far.set_grid_size(Vector2i(24, 20))
	var m4: UnitState = _unit(34, UnitState.Side.ENEMY, 5)
	m4.grant_skill(&"fatui_mutant_spring_rocket", {"uses_per_battle": 1})
	grid_far.place_unit(34, Vector2i(1, 1))
	grid_far.place_unit(33, Vector2i(20, 1))
	m4.begin_turn(2)
	var far_rocket = rocket_cls.new(m4, t4, grid_far, 16, 2, 2, _balance, DeterministicRng.new(1), [],
		ApEconomy.fixed_cost(2, true), &"fatui_mutant_spring_rocket", 0)
	far_rocket.step()
	_check("火箭：超射程 16 被拒（%s）" % far_rocket.rejected_reason, far_rocket.rejected_reason == "out_of_range")


func _test_ai_decisions() -> void:
	# 炮手：选覆盖最多我方单位的中心（同数按低血/行优先）
	var art: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [20, 15]},
		{"unit_id": 2, "config": "fatui_towerguard", "side": "ENEMY", "cell": [20, 13]},
		{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [3, 3]},
		{"unit_id": 4, "config": "maxim", "side": "PLAYER", "cell": [3, 4]},
	]))
	_check("炮手 AI 场景装配干净（%s）" % str(art.errors), art != null and not art.has_errors())
	if art != null and not art.has_errors():
		var session: BattleSession = art.make_session()
		var pf = art.make_pathfinder()
		var dec: AiDecision = AiBrain.decide(art.unit_by_id(1), art.grid.get_cell_of(1), art.main_weapon_of(1),
			pf, [art.unit_by_id(3), art.unit_by_id(4)], art.grid, Callable(art.grid, "cell_kind_at"),
			_balance, art.ai_weights_of(1), [art.unit_by_id(2)], art.character_skills_of(1),
			art.ai_style_of(1), null, {}, null, art)
		_check("炮手在安全站位：AI 决策 SKILL_AREA（实际 %s）" % AiDecision.kind_name(dec.kind),
			AiDecision.kind_name(dec.kind) == "SKILL_AREA")
		_check("炮手选中心 (3,3)（覆盖 2 人、同数行优先 y→x；实际 %s）" % str(dec.dest_cell),
			dec.dest_cell == Vector2i(3, 3))
		_check("炮手技能 id/名称取自数据", str(dec.skill_id) == "fatui_artillery_burning_wings")
	# 塔卫：优先盾击远程目标；增益先于盾击
	var tower_sc: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [6, 5]},
		{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [4, 5]},
	]))
	_check("塔卫 AI 场景装配干净（%s）" % str(tower_sc.errors), tower_sc != null and not tower_sc.has_errors())
	if tower_sc != null and not tower_sc.has_errors():
		tower_sc.make_session()
		var tower: UnitState = tower_sc.unit_by_id(1)
		tower.begin_turn(2)
		var pf2 = tower_sc.make_pathfinder()
		var targets: Array = [tower_sc.unit_by_id(2), tower_sc.unit_by_id(3)]
		var d1: AiDecision = AiBrain.decide(tower, tower_sc.grid.get_cell_of(1), tower_sc.main_weapon_of(1),
			pf2, targets, tower_sc.grid, Callable(tower_sc.grid, "cell_kind_at"), _balance,
			tower_sc.ai_weights_of(1), [], tower_sc.character_skills_of(1), tower_sc.ai_style_of(1), null, {}, null, tower_sc)
		_check("塔卫先放 0 AP 增益（实际 %s / %s）" % [AiDecision.kind_name(d1.kind), str(d1.skill_id)],
			AiDecision.kind_name(d1.kind) == "SKILL_AIM" and str(d1.skill_id).begins_with("fatui_towerguard_"))
		tower.apply_hediff(_hediffs.get_definition("towerguard_mobility"))
		tower.apply_hediff(_hediffs.get_definition("towerguard_bulwark"))
		var d2: AiDecision = AiBrain.decide(tower, tower_sc.grid.get_cell_of(1), tower_sc.main_weapon_of(1),
			pf2, targets, tower_sc.grid, Callable(tower_sc.grid, "cell_kind_at"), _balance,
			tower_sc.ai_weights_of(1), [], tower_sc.character_skills_of(1), tower_sc.ai_style_of(1), null, {}, null, tower_sc)
		_check("塔卫增益后盾击：优先远程目标 alyosha（u2，实际 target=%d / %s）" % [d2.target_unit_id, AiDecision.kind_name(d2.kind)],
			AiDecision.kind_name(d2.kind) == "SKILL_BASH" and d2.target_unit_id == 2
			and str(d2.skill_id) == "fatui_towerguard_steel_bash")
	# 异变者：先龟裂皮肤（护盾未满）再火箭；射程内有目标 → SKILL_ROCKET
	var mut_sc: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_mutant", "side": "ENEMY", "cell": [5, 5], "start_hediffs": ["military_exercise"]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
	]))
	_check("异变者 AI 场景装配干净（%s）" % str(mut_sc.errors), mut_sc != null and not mut_sc.has_errors())
	if mut_sc != null and not mut_sc.has_errors():
		mut_sc.make_session()
		var mutant: UnitState = mut_sc.unit_by_id(1)
		mutant.begin_turn(2)
		var pf3 = mut_sc.make_pathfinder()
		var m_targets: Array = [mut_sc.unit_by_id(2)]
		var m1: AiDecision = AiBrain.decide(mutant, mut_sc.grid.get_cell_of(1), mut_sc.main_weapon_of(1),
			pf3, m_targets, mut_sc.grid, Callable(mut_sc.grid, "cell_kind_at"), _balance,
			mut_sc.ai_weights_of(1), [], mut_sc.character_skills_of(1), mut_sc.ai_style_of(1), null, {}, null, mut_sc)
		_check("异变者先龟裂皮肤（护盾 1<10；实际 %s / %s）" % [AiDecision.kind_name(m1.kind), str(m1.skill_id)],
			AiDecision.kind_name(m1.kind) == "SKILL_SHIELD" and str(m1.skill_id) == "fatui_mutant_cracked_skin")
		mutant.set_skill_cd(&"fatui_mutant_cracked_skin", 1)
		var m2: AiDecision = AiBrain.decide(mutant, mut_sc.grid.get_cell_of(1), mut_sc.main_weapon_of(1),
			pf3, m_targets, mut_sc.grid, Callable(mut_sc.grid, "cell_kind_at"), _balance,
			mut_sc.ai_weights_of(1), [], mut_sc.character_skills_of(1), mut_sc.ai_style_of(1), null, {}, null, mut_sc)
		_check("异变者射程 16 内有我方 → SKILL_ROCKET 目标 u2（实际 %s / target=%d）" % [AiDecision.kind_name(m2.kind), m2.target_unit_id],
			AiDecision.kind_name(m2.kind) == "SKILL_ROCKET" and m2.target_unit_id == 2
			and str(m2.skill_id) == "fatui_mutant_spring_rocket")
	# 幽灵：显形且安全距离 → 藏匿；相邻 → 不藏匿（先逃）
	var ghost_sc: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_ghost", "side": "ENEMY", "cell": [10, 10]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
	]))
	_check("幽灵 AI 场景装配干净（%s）" % str(ghost_sc.errors), ghost_sc != null and not ghost_sc.has_errors())
	if ghost_sc != null and not ghost_sc.has_errors():
		ghost_sc.make_session()
		var ghost: UnitState = ghost_sc.unit_by_id(1)
		ghost.begin_turn(2)
		var pf4 = ghost_sc.make_pathfinder()
		var g_targets: Array = [ghost_sc.unit_by_id(2)]
		var g0: AiDecision = AiBrain.decide(ghost, ghost_sc.grid.get_cell_of(1), ghost_sc.main_weapon_of(1),
			pf4, g_targets, ghost_sc.grid, Callable(ghost_sc.grid, "cell_kind_at"), _balance,
			ghost_sc.ai_weights_of(1), [], ghost_sc.character_skills_of(1), ghost_sc.ai_style_of(1), null, {}, null, ghost_sc)
		_check("幽灵隐现中不会用藏匿（实际 %s）" % AiDecision.kind_name(g0.kind),
			not (AiDecision.kind_name(g0.kind) == "SKILL_AIM" and str(g0.skill_id) == "fatui_ghost_hide"))
		ghost.remove_hediff("ghost_veil")
		var g1: AiDecision = AiBrain.decide(ghost, ghost_sc.grid.get_cell_of(1), ghost_sc.main_weapon_of(1),
			pf4, g_targets, ghost_sc.grid, Callable(ghost_sc.grid, "cell_kind_at"), _balance,
			ghost_sc.ai_weights_of(1), [], ghost_sc.character_skills_of(1), ghost_sc.ai_style_of(1), null, {}, null, ghost_sc)
		_check("幽灵显形且距离 5 安全、CD 就绪 → SKILL_AIM 藏匿（实际 %s / %s）" % [AiDecision.kind_name(g1.kind), str(g1.skill_id)],
			AiDecision.kind_name(g1.kind) == "SKILL_AIM" and str(g1.skill_id) == "fatui_ghost_hide")
		ghost_sc.grid.place_unit(2, Vector2i(11, 10))
		var g2: AiDecision = AiBrain.decide(ghost, ghost_sc.grid.get_cell_of(1), ghost_sc.main_weapon_of(1),
			pf4, g_targets, ghost_sc.grid, Callable(ghost_sc.grid, "cell_kind_at"), _balance,
			ghost_sc.ai_weights_of(1), [], ghost_sc.character_skills_of(1), ghost_sc.ai_style_of(1), null, {}, null, ghost_sc)
		_check("幽灵被贴身（8 格内）不浪费藏匿，先逃跑（实际 %s）" % AiDecision.kind_name(g2.kind),
			AiDecision.kind_name(g2.kind) == "MOVE")


func _collect(events: Array, flag: Dictionary) -> void:
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.AREA_STRIKE:
			flag["area_land"] = true
		if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 1:
			flag["enemy_moved"] = true
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "area_strike_cast":
			flag["area_cast"] = true
		if e.kind == BattleEvent.Kind.SHOT_RESOLVED:
			flag["shots"] = int(flag.get("shots", 0)) + 1
		if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "shield_bash":
			flag["bash"] = true
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT and e.text == "rocket_burst":
			flag["rocket_damage"] = true
		if e.kind == BattleEvent.Kind.UNIT_EVACUATED:
			flag["evacuated"] = true


## 真流程：AiDriver 决策 → BattleSession 提交/执行；覆盖 4 个新敌人的「移动/增益/施法/结束回合」顺序。
func _test_ai_driver_flows() -> void:
	# 1) 炮手：先远离我方移动，再放燃烧羽翼（1 AP 也能放）；下回合开始前落弹（含军事演习 -1）
	var art: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [12, 8], "start_hediffs": ["military_exercise"]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [5, 8], "level1_override": {"HP": 30}},
	]))
	_check("炮手流程场景装配干净（%s）" % str(art.errors), art != null and not art.has_errors())
	if art != null and not art.has_errors():
		var session: BattleSession = art.make_session()
		var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
		var pf = art.make_pathfinder()
		var flags: Dictionary = {}
		var start_cell: Vector2i = art.grid.get_cell_of(1)
		var player: UnitState = art.unit_by_id(2)
		var player_start_hp: int = player.get_hp()
		for step: int in 80:
			var state: int = session.advance()
			_collect(session.drain_events(), flags)
			if state == BattleSession.State.BATTLE_OVER:
				break
			if state != BattleSession.State.WAITING_INPUT:
				break
			var actor: UnitState = session.current_unit()
			if actor == null:
				break
			if actor.side == UnitState.Side.PLAYER:
				session.end_turn()
				continue
			var decision: AiDecision = driver.submit_one(session, art, pf)
			if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
				session.end_turn()
		_check("炮手流程：先移动再施放燃烧羽翼（cast=%s / moved=%s / 起点 %s → %s）" % [
			str(flags.get("area_cast", false)), str(flags.get("enemy_moved", false)), str(start_cell), str(art.grid.get_cell_of(1))],
			bool(flags.get("area_cast", false)) and bool(flags.get("enemy_moved", false))
			and art.grid.get_cell_of(1) != start_cell)
		_check("炮手流程：下个自己回合开始前落弹（AREA_STRIKE=%s）并造成伤害（HP %d → %d）" % [
			str(flags.get("area_land", false)), player_start_hp, player.get_hp()],
			bool(flags.get("area_land", false)) and player.get_hp() < player_start_hp)

	# 2) 塔卫：先双增益 → 移动贴脸 → 盾击击退 6 格 + 迷茫（目标下回合 AP 上限 1）
	var tw: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_towerguard", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [11, 5], "level1_override": {"HP": 20}},
	]))
	_check("塔卫流程场景装配干净（%s）" % str(tw.errors), tw != null and not tw.has_errors())
	if tw != null and not tw.has_errors():
		var session2: BattleSession = tw.make_session()
		var driver2: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
		var pf2 = tw.make_pathfinder()
		var flags2: Dictionary = {}
		var tower: UnitState = tw.unit_by_id(1)
		var target: UnitState = tw.unit_by_id(2)
		var target_start_cell: Vector2i = tw.grid.get_cell_of(2)
		var player_turn_ap: int = -1
		var player_turn_had_confusion: bool = false
		var saw_buffs: bool = false
		for step: int in 120:
			var state2: int = session2.advance()
			_collect(session2.drain_events(), flags2)
			if state2 == BattleSession.State.BATTLE_OVER:
				break
			if state2 != BattleSession.State.WAITING_INPUT:
				break
			var actor2: UnitState = session2.current_unit()
			if actor2 == null:
				break
			if actor2.side == UnitState.Side.PLAYER:
				if player_turn_ap < 0:
					player_turn_ap = actor2.get_ap()
					player_turn_had_confusion = actor2.has_hediff("confusion")
				if bool(flags2.get("bash", false)) and player_turn_ap >= 0:
					break
				session2.end_turn()
				continue
			if actor2.get_ap() == 2 and (actor2.has_hediff("towerguard_mobility") and actor2.has_hediff("towerguard_bulwark")):
				saw_buffs = true
			var decision2: AiDecision = driver2.submit_one(session2, tw, pf2)
			if decision2.kind == AiDecision.Kind.END_TURN or not driver2.last_submitted:
				session2.end_turn()
		_check("塔卫流程：0 AP 双增益 → 猛冲 → 盾击（bash=%s / 塔卫移动 %s → %s）" % [
			str(flags2.get("bash", false)), str(Vector2i(5, 5)), str(tw.grid.get_cell_of(1))],
			bool(flags2.get("bash", false)) and tw.grid.get_cell_of(1) != Vector2i(5, 5))
		_check("塔卫流程：增益已施放（saw_buffs=%s）" % str(saw_buffs), saw_buffs)
		_check("塔卫流程：目标被击退（%s → %s）且无伤害（HP 20）" % [str(target_start_cell), str(tw.grid.get_cell_of(2))],
			tw.grid.get_cell_of(2) != target_start_cell and target.get_hp() == 20)
		_check("塔卫流程：迷茫在目标下个回合生效（AP=1，实际 %d）并在生效后清除（had=%s / now=%s）" % [
			player_turn_ap, str(player_turn_had_confusion), str(target.has_hediff("confusion"))],
			player_turn_ap == 1 and not target.has_hediff("confusion"))

	# 3) 异变者：先龟裂皮肤（0 AP）→ 射程内立刻喀秋莎（每场 1 次、结束回合、2 发独立判定）
	var mut: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_mutant", "side": "ENEMY", "cell": [5, 5], "start_hediffs": ["military_exercise"]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 5], "level1_override": {"HP": 30}},
	]))
	_check("异变者流程场景装配干净（%s）" % str(mut.errors), mut != null and not mut.has_errors())
	if mut != null and not mut.has_errors():
		var session3: BattleSession = mut.make_session()
		var driver3: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
		var pf3 = mut.make_pathfinder()
		var flags3: Dictionary = {}
		var mutant: UnitState = mut.unit_by_id(1)
		var target3: UnitState = mut.unit_by_id(2)
		var hp3_before: int = target3.get_hp()
		for step: int in 60:
			var state3: int = session3.advance()
			_collect(session3.drain_events(), flags3)
			if state3 == BattleSession.State.BATTLE_OVER:
				break
			if state3 != BattleSession.State.WAITING_INPUT:
				break
			if mutant.skill_uses_left(&"fatui_mutant_spring_rocket") == 0:
				break
			var actor3: UnitState = session3.current_unit()
			if actor3 == null:
				break
			if actor3.side == UnitState.Side.PLAYER:
				session3.end_turn()
				continue
			var decision3: AiDecision = driver3.submit_one(session3, mut, pf3)
			if decision3.kind == AiDecision.Kind.END_TURN or not driver3.last_submitted:
				session3.end_turn()
		_check("异变者流程：先龟裂皮肤（护盾 1 → %.1f）再喀秋莎（每场剩 %d 次，AP %d）" % [
			mutant.get_shield(), mutant.skill_uses_left(&"fatui_mutant_spring_rocket"), mutant.get_ap()],
			mutant.get_shield() >= 3.0 and mutant.skill_uses_left(&"fatui_mutant_spring_rocket") == 0
			and int(flags3.get("shots", 0)) == 2)
		_check("异变者流程：喀秋莎结算完毕（2 发事件、可能伤害：HP %d → %d / rocket_damage=%s）" % [
			hp3_before, target3.get_hp(), str(flags3.get("rocket_damage", false))],
			target3.get_hp() <= hp3_before)

	# 4) 幽灵：显形且安全距离 → AI 用藏匿（结束回合、重获不可被攻击、CD4）
	var gh: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_ghost", "side": "ENEMY", "cell": [10, 10]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 4]},
	]))
	_check("幽灵流程场景装配干净（%s）" % str(gh.errors), gh != null and not gh.has_errors())
	if gh != null and not gh.has_errors():
		var session4: BattleSession = gh.make_session()
		var driver4: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
		var pf4 = gh.make_pathfinder()
		var ghost: UnitState = gh.unit_by_id(1)
		ghost.remove_hediff("ghost_veil")
		var stopped_hidden: bool = false
		for step: int in 40:
			var state4: int = session4.advance()
			session4.drain_events()
			if state4 == BattleSession.State.BATTLE_OVER:
				break
			if state4 != BattleSession.State.WAITING_INPUT:
				break
			if ghost.has_hediff("ghost_veil") and ghost.is_untargetable() \
					and ghost.get_skill_cd(&"fatui_ghost_hide") == 4:
				stopped_hidden = true
				break
			var actor4: UnitState = session4.current_unit()
			if actor4 == null:
				break
			if actor4.side == UnitState.Side.PLAYER:
				session4.end_turn()
				continue
			var decision4: AiDecision = driver4.submit_one(session4, gh, pf4)
			if decision4.kind == AiDecision.Kind.END_TURN or not driver4.last_submitted:
				session4.end_turn()
			if ghost.has_hediff("ghost_veil") and ghost.is_untargetable():
				stopped_hidden = true
				break
		_check("幽灵流程：显形后在安全距离使用藏匿（veil=%s / untargetable=%s / CD=%d / AP=%d）" % [
			str(ghost.has_hediff("ghost_veil")), str(ghost.is_untargetable()),
			ghost.get_skill_cd(&"fatui_ghost_hide"), ghost.get_ap()],
			stopped_hidden and ghost.has_hediff("ghost_veil") and ghost.is_untargetable()
			and ghost.get_skill_cd(&"fatui_ghost_hide") == 4 and ghost.get_ap() == 0)

	# 5) 结束回合类技能的 AP 口径：ap [2,1] 有 2 花 2、有 1 花 1
	var s5: BattleScenario = _with_hediff_lookup(_scenario([
		{"unit_id": 1, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [2, 2]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 12]},
	]))
	if s5 != null and not s5.has_errors():
		var artillery_skill: CharacterSkill = null
		for raw: Variant in s5.character_skills_of(1):
			if str((raw as CharacterSkill).id) == "fatui_artillery_burning_wings":
				artillery_skill = raw as CharacterSkill
		var probe: UnitState = s5.unit_by_id(1)
		probe.begin_turn(2)
		var cost2: ApEconomy.Cost = AiSkillActions.skill_cost(probe, artillery_skill)
		probe.set_ap(1)
		var cost1: ApEconomy.Cost = AiSkillActions.skill_cost(probe, artillery_skill)
		_check("结束回合技能 AP：有 2 花 2、有 1 花 1，均结束回合（ap_variable=%s）" % str(artillery_skill.ap_variable),
			artillery_skill != null and artillery_skill.ap_variable
			and cost2.ap == 2 and cost2.ends_turn and cost1.ap == 1 and cost1.ends_turn)
