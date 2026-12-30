extends SceneTree
## vol5【心灵的终结】的 AI 决策链：灵能士兵（fatui_psychics）的 AI 必须真的会施放这个技能
##（AiSkillPicker 的 control 分支 + AiSkillActions.submit_control → 与玩家侧伴尔共沦共用 ControlAction）。
## 依据：doc/关卡说明/复仇者们/新增敌人单位（小型）.md「愚人众灵能士兵」段。

const AiDriver = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeights = preload("res://scripts/core/ai/ai_weights.gd")
const AiDecision = preload("res://scripts/core/ai/ai_decision.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")

const SKILL_ID: String = "fatui_psychics_mind_end"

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
	print("=== vol5【心灵的终结】AI 决策链 ===")
	_test_data()
	_test_ai_casts_control()
	_test_ai_skips_immune_target()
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


func _scenario(units: Array) -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict(
		{"id": "vol5_psychic_ai", "grid_size": [16, 10], "seed": 17, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _test_data() -> void:
	var path: String = "res://data/skills/%s.json" % SKILL_ID
	_check("技能文件 %s.json 存在" % SKILL_ID, FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json(path)
	_check("心灵的终结：control / 90%% 基础 / 1 回合 / 不补血 / CD7 / 结束回合（%s）" % str(raw.get("effect", "")),
		str(raw.get("effect", "")) == "control" and absf(float(raw.get("chance_base", 0.0)) - 0.90) < 0.001
		and int(raw.get("duration_turns", -1)) == 1 and raw.get("heal_to_full", true) == false
		and int(raw.get("cd", -1)) == 7 and bool(raw.get("end_turn", false)))
	var unit: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics.json")
	_check("灵能士兵的 skills 里挂着心灵的终结（%s）" % str(unit.get("skills", [])),
		(unit.get("skills", []) as Array).has(SKILL_ID))


## 真流程：AiDriver 决策 → BattleSession 提交 → 我方单位被敌方心控 → 玩家点不到它 → 1 回合后到期。
func _test_ai_casts_control() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_psychics", "side": "ENEMY", "cell": [6, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5],
			"level1_override": {"HP": 30, "WILL": 5}},
	])
	_check("场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	var pf = s.make_pathfinder()
	var player: UnitState = s.unit_by_id(2)
	var flags: Dictionary = {}
	for step: int in 160:
		var state: int = session.advance()
		_drain(session.drain_events(), flags)
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			if player.is_enemy_controlled():
				flags["enemy_controlled"] = true
				flags["player_locked_out"] = flags.get("player_locked_out", false) \
					or not session.is_player_controlled(2)
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("灵能士兵的 AI 真的施放了【心灵的终结】（control:ok=%s）" % str(flags.get("control_ok", false)),
		bool(flags.get("control_ok", false)))
	_check("我方单位被敌方心控（enemy_controlled=%s / side 仍是我方=%s）" % [
		str(flags.get("enemy_controlled", false)), str(player.side == UnitState.Side.PLAYER)],
		bool(flags.get("enemy_controlled", false)) and player.side == UnitState.Side.PLAYER)
	_check("被心控期间玩家不能操作它（is_player_controlled=false）", bool(flags.get("player_locked_out", false)))
	_check("控制 1 回合后到期（control:expired=%s）" % str(flags.get("control_expired", false)),
		bool(flags.get("control_expired", false)))


## 控制免疫（意志如钢）：AI 不该把 CD 浪费在免疫目标上（不掷骰、不发 control 事件）。
func _test_ai_skips_immune_target() -> void:
	var s: BattleScenario = _scenario([
		{"unit_id": 1, "config": "fatui_psychics", "side": "ENEMY", "cell": [6, 5]},
		{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5],
			"level1_override": {"HP": 30, "WILL": 5}},
	])
	if s == null or s.has_errors():
		_check("免疫场景装配干净", false)
		return
	s.unit_by_id(2).add_passive("control_immune")
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	var pf = s.make_pathfinder()
	var flags: Dictionary = {}
	for step: int in 120:
		var state: int = session.advance()
		_drain(session.drain_events(), flags)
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
	_check("控制免疫目标：AI 不浪费 CD（没有任何 control 事件，也从未被控）",
		not bool(flags.get("any_control", false)) and not bool(flags.get("enemy_controlled", false)))


func _drain(events: Array, flags: Dictionary) -> void:
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev == null:
			continue
		if ev.text == "control:ok":
			flags["control_ok"] = true
			flags["any_control"] = true
		elif ev.text == "control:fail":
			flags["any_control"] = true
		elif ev.text == "control:immune":
			flags["any_control"] = true
		elif ev.text == "control:expired":
			flags["control_expired"] = true
