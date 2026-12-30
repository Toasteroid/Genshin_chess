extends SceneTree
## vol5 政委【教条】：指定 3 名友方，3 回合内造成伤害 +2、受到伤害 -1，CD6 结束回合。
## 走 §3.13 的「友方多目标」扩展点：targets=allies + max_targets → HediffAlliesAction（不新建第二套 Hediff 系统）。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

const SKILL_ID: String = "fatui_commissar_dogma"
const HEDIFF_ID: String = "commissar_dogma"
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
	print("=== vol5 教条（3 名友方：伤害 +2 / 受伤 -1）===")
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


func _test_data() -> void:
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/hediffs/%s.json" % HEDIFF_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("教条数据：allies / max_targets 3 / ally_buff / CD6 / 结束回合",
		str(raw.get("targets", "")) == "allies" and int(raw.get("max_targets", 0)) == 3
		and str(raw.get("effect", "")) == "ally_buff" and int(raw.get("cd", 0)) == 6
		and bool(raw.get("end_turn", false)) and str(raw.get("hediff", "")) == HEDIFF_ID)
	var h: Dictionary = ConfigLoader.read_json("res://data/hediffs/%s.json" % HEDIFF_ID)
	var flat: Dictionary = h.get("flat_per_stack", {}) as Dictionary
	_check("教条 Hediff：DMGPLUS +2 / ARMOR +1 / 3 回合 / 蹲伏解除（%s）" % str(flat),
		int(flat.get("DMGPLUS", 0)) == 2 and int(flat.get("ARMOR", 0)) == 1
		and int(h.get("duration_turns", 0)) == 3 and bool(h.get("cleared_by_crouch", false)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("政委挂上【教条】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


func _test_hediff_effect() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	var plus_before: float = u.attributes.get_final(AttributeSet.DMGPLUS)
	var armor_before: float = u.attributes.get_final(AttributeSet.ARMOR)
	var definition: HediffDefinition = _hediffs.get_definition(HEDIFF_ID)
	_check("Hediff 定义可查（%s）" % str(definition.id if definition != null else "null"), definition != null)
	if definition == null:
		return
	u.apply_hediff(definition)
	_check("贴上教条：DMGPLUS %.0f → %.0f（+2）" % [plus_before, u.attributes.get_final(AttributeSet.DMGPLUS)],
		is_equal_approx(u.attributes.get_final(AttributeSet.DMGPLUS), plus_before + 2.0))
	_check("贴上教条：ARMOR %.0f → %.0f（+1 = 每段受伤 -1）" % [armor_before, u.attributes.get_final(AttributeSet.ARMOR)],
		is_equal_approx(u.attributes.get_final(AttributeSet.ARMOR), armor_before + 1.0))


## 真实入口：AI 政委放教条 → 3 名友方（含自己）带教条 → CD6。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_dogma_case", "grid_size": [16, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [3, 5]},
			{"unit_id": 2, "config": "fatui_psychics", "side": "ENEMY", "cell": [4, 5]},
			{"unit_id": 3, "config": "fatui_psychics", "side": "ENEMY", "cell": [5, 5]},
			{"unit_id": 4, "config": "anisya", "side": "PLAYER", "cell": [13, 5], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var cast_seen: bool = false
	for step: int in 60:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.text == SKILL_ID:
				cast_seen = true
		if cast_seen:
			break
		if state == BattleSession.State.BATTLE_OVER or state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("AI 真的放了教条（SKILL_USED=%s）" % str(cast_seen), cast_seen)
	var blessed: Array = []
	for uid: int in [1, 2, 3]:
		var u: UnitState = s.unit_by_id(uid)
		if u != null and u.has_hediff(HEDIFF_ID):
			blessed.append(uid)
	_check("3 名友方都带上教条（%s）" % str(blessed), blessed.size() == 3)
	var player: UnitState = s.unit_by_id(4)
	_check("我方单位没有被挂教条（has_hediff=%s）" % str(player.has_hediff(HEDIFF_ID)), not player.has_hediff(HEDIFF_ID))
	_check("教条进入 CD6（get_skill_cd = %d）" % s.unit_by_id(1).get_skill_cd(SKILL_ID),
		s.unit_by_id(1).get_skill_cd(SKILL_ID) == 6)
