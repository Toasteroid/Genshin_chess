extends SceneTree
## vol5 BOSS 薇斯纳 Alter 的固定 4 回合行动循环（用户第 7 轮敲定，模块清单 §3.12）：
## 第 1 回合【翔风剑】→ 第 2 回合【视差轰炸】→ 第 3 回合【两道 45° 刀光】→ 第 4 回合【吹暴风】→ 回到第 1 回合。
## BOSS 不做自由决策：AiDriver 按 (大回合序号 - 1) % 4 从 action_cycle 取技能。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const EXPECTED: Array = ["vesna_alter_wind_sword", "vesna_alter_parallax", "vesna_alter_slash",
	"vesna_alter_storm", "vesna_alter_wind_sword"]

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== vol5 BOSS 4 回合固定行动循环 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_boss_cycle_case", "grid_size": [20, 24], "seed": 17, "units": [
			{"unit_id": 1, "config": "Vesna_alter", "side": "ENEMY", "cell": [2, 2]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [8, 6], "level1_override": {"HP": 999}},
		]}, balance, weapons)
	if s != null:
		s.hediff_lookup = Callable(hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		_finish()
		return
	_check("BOSS 带 4 项 action_cycle", s.unit_by_id(1).action_cycle.size() == 4)
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var casts: Array = []
	for step: int in 400:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.unit_id == 1:
				casts.append(str(ev.text))
		if casts.size() >= EXPECTED.size() or state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		# 不再手抢结束回合：技能 ap=2 会把 AP 用光 → 下一次 submit_one 的固定循环判断
		# 发现付不起 → 返回 END_TURN（"fixed_cycle_no_ap"）→ 这里才结束回合，回合序号自然前进。
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("BOSS 前 5 次施放都记录到（%s）" % str(casts), casts.size() >= EXPECTED.size())
	for i: int in range(mini(casts.size(), EXPECTED.size())):
		_check("第 %d 次 = %s（实际 %s）" % [i + 1, EXPECTED[i], str(casts[i])], str(casts[i]) == str(EXPECTED[i]))
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_counts[0], _counts[1]])
	quit(1 if int(_counts[1]) > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_counts[0] = int(_counts[0]) + 1
	if ok:
		print("  OK   " + label)
	else:
		_counts[1] = int(_counts[1]) + 1
		print("  FAIL " + label)
