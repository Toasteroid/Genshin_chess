extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 8 守卫：薇斯纳 Alter 的固定 4 回合循环必须从「她自己的第 1 次行动」开始数
## （翔风剑 → 视差轰炸 → 偏差打击 → 暴风），不能跟着全局大回合号错位。
## 旧代码：index = (session.round_number() - 1) % 4 —— BOSS 晚入场/前面波次多打了几回合时，
## 第一回合放成别的技能（例如暴风 = 全场瞬移），翔风剑被推到第 2 回合，整体错位一回合。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const EXPECTED: Array = ["vesna_alter_wind_sword", "vesna_alter_parallax", "vesna_alter_slash", "vesna_alter_storm"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== BOSS 固定循环：按自己的行动次数计数，与全局回合号无关（bug 8）===")
	_test_late_entry_cycle()
	_test_cursor_snapshot()
	_finish()


func _test_late_entry_cycle() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "boss_cycle_late", "grid_size": [20, 24], "seed": 17, "units": [
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [8, 6], "level1_override": {"HP": 999}},
		]}, balance, weapons)
	if s != null:
		s.hediff_lookup = Callable(hediffs, "get_definition")
	_check("场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	# 让玩家先走 2 个大回合：等到大回合号 = 3 再把 BOSS 晚入场（模拟 wave6 在波次清空后才刷出）
	for step: int in 60:
		if session.round_number() >= 3:
			break
		var st: int = session.advance()
		if st == BattleSession.State.WAITING_INPUT:
			session.end_turn()
	_check("BOSS 入场前大回合已到 3（round=%d）" % session.round_number(), session.round_number() == 3)
	var boss: UnitState = s.spawn_unit({"config": "Vesna_alter", "side": "ENEMY"}, Vector2i(2, 2))
	if boss != null:
		session.turn_manager.add_unit_late(boss)
		if not session.units.has(boss):
			session.units.append(boss)
	_check("BOSS 晚入场成功（u%s @ round=%d）" % [str(boss.unit_id) if boss != null else "null", session.round_number()],
		boss != null)
	if boss == null:
		return
	var driver: AiDriver = AiDriverClass.new(balance, AiWeightsClass.load_from())
	var pf: BattlePathfinder = s.make_pathfinder()
	var casts: Array = []
	for step: int in 400:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.unit_id == boss.unit_id:
				casts.append([str(ev.text), session.round_number()])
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
		var d: AiDecision = driver.submit_one(session, s, pf)
		if d.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	var got: Array = []
	for pair in casts:
		got.append(str((pair as Array)[0]))
	var round_txt: Array = []
	for pair2 in casts:
		round_txt.append("r" + str((pair2 as Array)[1]))
	_check("晚入场 BOSS 的 4 手循环顺序 = 翔风剑→视差→偏差打击→暴风（实际 %s @ %s；旧代码首手是错位的技能）" % [
		str(got), str(round_txt)], got == EXPECTED)
	_check("首手施放的大回合号不是 1（证明确实与全局回合号解耦：%s）" % str(round_txt),
		casts.size() >= 4 and int((casts[0] as Array)[1]) > 1)


func _test_cursor_snapshot() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/Vesna_alter.json")
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	u.advance_action_cycle()
	u.advance_action_cycle()
	var data: Dictionary = u.to_dict()
	_check("to_dict 记录 action_cycle_cursor=2（%s）" % str(data.get("action_cycle_cursor", null)),
		int(data.get("action_cycle_cursor", -1)) == 2)
	var u2: UnitState = UnitState.new()
	u2.setup(1, UnitState.Side.ENEMY, cfg)
	var ok: bool = u2.load_from_dict(data, Callable())
	_check("load_from_dict 还原 action_cycle_cursor=2（%d / ok=%s）" % [u2.action_cycle_cursor, str(ok)],
		ok and u2.action_cycle_cursor == 2)
	# 普通单位不写这个键（to_dict 形状不变）
	var plain_cfg: Dictionary = ConfigLoader.read_json("res://data/units/anisya.json")
	var p: UnitState = UnitState.new()
	p.setup(2, UnitState.Side.PLAYER, plain_cfg)
	_check("普通单位 to_dict 不出现 action_cycle_cursor 键", not p.to_dict().has("action_cycle_cursor"))


func _finish() -> void:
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
