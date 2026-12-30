extends SceneTree
## vol5 政委【征服】：自身 SPEED +8 持续 3 回合，CD6，AP0，不结束自身回合。
## 纯数据（self_hediff + Hediff），不新建 buff 系统。依据 新增敌人单位（小型）.md 第 69 行 + 模块清单 §3.9。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

const SKILL_ID: String = "fatui_commissar_conquest"
const HEDIFF_ID: String = "commissar_conquest"
const UNIT_ID: String = "fatui_commissar"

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
	print("=== vol5 征服（自身 SPEED +8，3 回合）===")
	_test_data()
	_test_hediff_effect()
	_test_ai_real_session()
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


func _commissar() -> UnitState:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	u.set_ap(2)
	return u


func _test_data() -> void:
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/hediffs/%s.json" % HEDIFF_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("征服数据：self_hediff / AP0 / 不结束回合 / CD6（%s）" % str(raw.get("effect", "")),
		str(raw.get("effect", "")) == "self_hediff" and int(raw.get("ap", -1)) == 0
		and not bool(raw.get("end_turn", true)) and int(raw.get("cd", 0)) == 6
		and str(raw.get("hediff", "")) == HEDIFF_ID)
	var h: Dictionary = ConfigLoader.read_json("res://data/hediffs/%s.json" % HEDIFF_ID)
	_check("征服 Hediff：SPEED +8 / 3 回合 / 增益（%s）" % str(h.get("flat_per_stack", {})),
		int((h.get("flat_per_stack", {}) as Dictionary).get("SPEED", 0)) == 8
		and int(h.get("duration_turns", 0)) == 3 and not bool(h.get("is_debuff", true)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("政委挂上【征服】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


func _test_hediff_effect() -> void:
	var u: UnitState = _commissar()
	var base: float = u.attributes.get_final(AttributeSet.SPEED)
	var definition: HediffDefinition = _hediffs.get_definition(HEDIFF_ID)
	_check("Hediff 定义可查（%s）" % str(definition.id if definition != null else "null"), definition != null)
	if definition == null:
		return
	u.apply_hediff(definition)
	_check("贴上征服后 SPEED %d → %d（+8）" % [int(base), int(u.attributes.get_final(AttributeSet.SPEED))],
		is_equal_approx(u.attributes.get_final(AttributeSet.SPEED), base + 8.0))


## 真实入口：AI 政委会放征服 → SPEED +8、CD6、AP 不减少。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_conquest_case", "grid_size": [14, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [3, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [11, 5], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var actor: UnitState = s.unit_by_id(1)
	var base_speed: float = actor.attributes.get_final(AttributeSet.SPEED)
	var cast_seen: bool = false
	var ap_at_cast: int = -1
	for step: int in 60:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.text == SKILL_ID:
				cast_seen = true
				ap_at_cast = actor.get_ap()
		if cast_seen:
			break
		if state == BattleSession.State.BATTLE_OVER or state != BattleSession.State.WAITING_INPUT:
			break
		var current: UnitState = session.current_unit()
		if current == null:
			break
		if current.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("AI 真的放了征服（SKILL_USED=%s）" % str(cast_seen), cast_seen)
	_check("放完 SPEED %d → %d（+8）" % [int(base_speed), int(actor.attributes.get_final(AttributeSet.SPEED))],
		is_equal_approx(actor.attributes.get_final(AttributeSet.SPEED), base_speed + 8.0))
	_check("AP 不减少（AP0 技能，施放时 AP = %d）" % ap_at_cast, ap_at_cast == 2)
	_check("技能进入 CD6（get_skill_cd = %d）" % actor.get_skill_cd(SKILL_ID), actor.get_skill_cd(SKILL_ID) == 6)
