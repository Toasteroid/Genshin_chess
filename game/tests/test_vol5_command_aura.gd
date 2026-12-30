extends SceneTree
## vol5 指挥官【指挥】：被动，自身在场时为所有友方单位添加指挥光环（命中 +20%、速度 +1）。
## 依据 新增敌人单位（小型）.md 第 32 行 + 模块清单 §3.9（在场光环：在场即生效、离场/死亡即移除）。
## 实现：PassiveSkills(aura) → UnitState.aura_hediff_id() → core/aura_field.gd 在每次回合开始同步 Hediff。

const AuraFieldClass = preload("res://scripts/core/aura_field.gd")

const SKILL_ID: String = "fatui_commander_command"
const HEDIFF_ID: String = "commander_command_aura"
const UNIT_ID: String = "fatui_commander"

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
	print("=== vol5 指挥光环（在场即生效、离场即移除）===")
	_test_data()
	_test_passive()
	_test_real_session()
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
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/hediffs/%s.json" % HEDIFF_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("指挥数据：passive / effect=aura / aura_hediff=%s" % HEDIFF_ID,
		str(raw.get("kind", "")) == "passive" and str(raw.get("effect", "")) == "aura"
		and str(raw.get("aura_hediff", "")) == HEDIFF_ID)
	var h: Dictionary = ConfigLoader.read_json("res://data/hediffs/%s.json" % HEDIFF_ID)
	_check("光环 Hediff：命中 +20%% / 速度 +1（%s / %s）" % [str(h.get("percent_per_stack", {})), str(h.get("flat_per_stack", {}))],
		is_equal_approx(float((h.get("percent_per_stack", {}) as Dictionary).get("SHOOT", 0.0)), 0.2)
		and int((h.get("flat_per_stack", {}) as Dictionary).get("SPEED", 0)) == 1)
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("指挥官挂上【指挥】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


func _test_passive() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	_check("未应用被动时光环 id 为空（'%s'）" % u.aura_hediff_id(), u.aura_hediff_id().is_empty())
	PassiveSkills.apply(u, cfg)
	_check("【指挥】应用后 aura_hediff_id = %s 且带 aura 标记" % u.aura_hediff_id(),
		u.aura_hediff_id() == HEDIFF_ID and u.has_passive("aura"))
	var saved: Dictionary = u.to_dict()
	_check("快照写出 aura_hediff_id", str(saved.get("aura_hediff_id", "")) == HEDIFF_ID)


## 真实入口：回合开始同步 → 同阵营（含自己）带光环、命中 +20%、速度 +1；敌方不带；源死后摘掉。
func _test_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_command_aura_case", "grid_size": [14, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [3, 5]},
			{"unit_id": 2, "config": "fatui_psychics", "side": "ENEMY", "cell": [4, 5]},
			{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [11, 5], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var commander: UnitState = s.unit_by_id(1)
	var ally: UnitState = s.unit_by_id(2)
	var player: UnitState = s.unit_by_id(3)
	var ally_shoot_before: float = ally.attributes.get_final(AttributeSet.SHOOT)
	var ally_speed_before: float = ally.attributes.get_final(AttributeSet.SPEED)
	# 推进到第一个回合开始（AuraField.sync 在这一刻跑）
	session.advance()
	_check("友军带上指挥光环（u2 has_hediff=%s）" % str(ally.has_hediff(HEDIFF_ID)), ally.has_hediff(HEDIFF_ID))
	_check("指挥官自己也带光环（u1 has_hediff=%s）" % str(commander.has_hediff(HEDIFF_ID)), commander.has_hediff(HEDIFF_ID))
	_check("我方单位不带敌方光环（u3 has_hediff=%s）" % str(player.has_hediff(HEDIFF_ID)), not player.has_hediff(HEDIFF_ID))
	var ally_shoot_after: float = ally.attributes.get_final(AttributeSet.SHOOT)
	var ally_speed_after: float = ally.attributes.get_final(AttributeSet.SPEED)
	_check("友军命中 +20%%（%.2f → %.2f）" % [ally_shoot_before, ally_shoot_after],
		ally_shoot_after > ally_shoot_before)
	_check("友军速度 +1（%.1f → %.1f）" % [ally_speed_before, ally_speed_after],
		is_equal_approx(ally_speed_after, ally_speed_before + 1.0))
	# 重复同步不叠加（max_stacks 1 + AuraField 幂等）
	AuraFieldClass.sync(session.units, session.hediff_lookup, [])
	_check("再同步一次不叠加（速度仍 %.1f）" % ally.attributes.get_final(AttributeSet.SPEED),
		is_equal_approx(ally.attributes.get_final(AttributeSet.SPEED), ally_speed_before + 1.0))
	# 源死亡 → 下一个回合开始摘掉
	commander.apply_damage(999.0)
	for i: int in 8:
		var state: int = session.advance()
		if state != BattleSession.State.WAITING_INPUT:
			break
		session.end_turn()
	_check("指挥官死亡后光环被摘掉（u2 has_hediff=%s，记名=%s）" % [str(ally.has_hediff(HEDIFF_ID)), str(ally.aura_hediff_ids())],
		not ally.has_hediff(HEDIFF_ID) or not ally.aura_hediff_ids().has(HEDIFF_ID))
	_check("摘掉后速度回落（%.1f）" % ally.attributes.get_final(AttributeSet.SPEED),
		ally.attributes.get_final(AttributeSet.SPEED) < ally_speed_after)
