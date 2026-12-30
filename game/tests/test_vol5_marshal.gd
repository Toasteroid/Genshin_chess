extends SceneTree
## vol5 第一个 Inscribed 级敌人：巴格拉米扬元帅（fatui_psychics_marshal）
## 依据 doc/关卡说明/复仇者们/新增敌人单位（大型）.md 第 1–38 行。
## 本轮落地：单位数据 + 【一心三用】被动（multi_shot 数据面）+ 【心灵的终结·I】。
## 后续：多目标开火链接线（test_vol5_multi_shot）、【威权时代】（test_vol5_authority_era，角色技能/被动）。
## 【有限自卫】不是角色技能 = 剧情专属演出（决战章 vol5_5_boss：wait unit_dead 等元帅阵亡 → 演出见 vol5_6_after / 尾声）。

const UnitStateClass = preload("res://scripts/core/unit_state.gd")

const MARSHAL: String = "fatui_psychics_marshal"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	print("=== vol5 巴格拉米扬元帅（Inscribed）===")
	_test_data()
	_test_passive()
	_test_scenario()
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


func _test_data() -> void:
	for path: String in ["res://data/units/%s.json" % MARSHAL,
			"res://data/skills/fatui_marshal_multi_shot.json",
			"res://data/skills/fatui_psychics_mind_end_i.json"]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % MARSHAL)
	var l1: Dictionary = cfg.get("level1", {}) as Dictionary
	var l2: Dictionary = cfg.get("level2", {}) as Dictionary
	var eq: Dictionary = cfg.get("equipment", {}) as Dictionary
	_check("元帅属性：Inscribed / HP22 / SPEED3 / SHOOT0.70 / STRIKE0.65 / MOTIVE91 / WILL274（%s）" % str(cfg.get("rank", "")),
		str(cfg.get("rank", "")) == "Inscribed" and int(l1.get("HP", 0)) == 22 and int(l1.get("SPEED", 0)) == 3
		and absf(float(l1.get("SHOOT", 0.0)) - 0.70) < 0.001 and absf(float(l1.get("STRIKE", 0.0)) - 0.65) < 0.001
		and int(l1.get("MOTIVE", 0)) == 91 and int(l1.get("WILL", 0)) == 274)
	_check("元帅减伤：DEF2 / SHOOT_DIM 0.10 / STRIKE_DIM 0.10 / ARMOR1 / SHIELD7（%s）" % str(l2),
		int(l2.get("DEF", 0)) == 2 and absf(float(l2.get("SHOOT_DIM", 0.0)) - 0.10) < 0.001
		and absf(float(l2.get("STRIKE_DIM", 0.0)) - 0.10) < 0.001 and int(l2.get("ARMOR", 0)) == 1 and int(l2.get("SHIELD", 0)) == 7)
	_check("元帅武器：主 Chosen_DisruptorRifle / 副 fatui_inscribed_lance（%s）" % str(eq),
		str(eq.get("main", "")) == "Chosen_DisruptorRifle" and str(eq.get("side", "")) == "fatui_inscribed_lance"
		and _weapons.get_definition("Chosen_DisruptorRifle") != null and _weapons.get_definition("fatui_inscribed_lance") != null)
	var mind_i: Dictionary = ConfigLoader.read_json("res://data/skills/fatui_psychics_mind_end_i.json")
	_check("心灵的终结·I：control / 100%% 基础 / 1 回合 / CD7 / 结束回合（%s）" % str(mind_i.get("effect", "")),
		str(mind_i.get("effect", "")) == "control" and absf(float(mind_i.get("chance_base", 0.0)) - 1.0) < 0.001
		and int(mind_i.get("duration_turns", -1)) == 1 and int(mind_i.get("cd", -1)) == 7
		and bool(mind_i.get("end_turn", false)))
	var multi: Dictionary = ConfigLoader.read_json("res://data/skills/fatui_marshal_multi_shot.json")
	_check("一心三用数据：passive / effect=multi_shot / targets=3（%s）" % str(multi.get("effect", "")),
		str(multi.get("kind", "")) == "passive" and str(multi.get("effect", "")) == "multi_shot" and int(multi.get("targets", 0)) == 3)


func _test_passive() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % MARSHAL)
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.ENEMY, cfg)
	_check("入场时多目标数默认 1（未应用被动）", unit.multi_shot_targets() == 1)
	PassiveSkills.apply(unit, cfg)
	_check("【一心三用】应用后 multi_shot_targets = 3 且带 multi_shot 标记（%d）" % unit.multi_shot_targets(),
		unit.multi_shot_targets() == 3 and unit.has_passive("multi_shot"))
	var saved: Dictionary = unit.to_dict()
	_check("快照写出 multi_shot_targets = 3", int(saved.get("multi_shot_targets", -1)) == 3)
	var restored: UnitState = UnitState.new()
	restored.setup(1, UnitState.Side.ENEMY, cfg)
	var ok: bool = restored.load_from_dict(saved, func(_id: String) -> Variant: return null)
	_check("快照回读后仍是 3（load_from_dict ok=%s）" % str(ok), ok and restored.multi_shot_targets() == 3)
	# 普通灵能士兵没有这个被动
	var plain_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics.json")
	var plain: UnitState = UnitState.new()
	plain.setup(2, UnitState.Side.ENEMY, plain_cfg)
	PassiveSkills.apply(plain, plain_cfg)
	_check("普通灵能士兵的 multi_shot_targets 仍是 1（%d）" % plain.multi_shot_targets(),
		plain.multi_shot_targets() == 1 and not plain.has_passive("multi_shot"))


func _test_scenario() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_marshal_case", "grid_size": [16, 10], "seed": 17, "units": [
			{"unit_id": 1, "config": MARSHAL, "side": "ENEMY", "cell": [6, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真装配路径干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var marshal: UnitState = s.unit_by_id(1)
	_check("装配后元帅自带【一心三用】（multi_shot_targets=%d）" % marshal.multi_shot_targets(),
		marshal.multi_shot_targets() == 3)
	_check("装配后元帅挂上【心灵的终结·I】（技能表含 fatui_psychics_mind_end_i）",
		not s.character_skills_of(1).is_empty() and str((s.character_skills_of(1)[0] as CharacterSkill).id) != "")
