extends SceneTree
## vol5 愚人众战犬训练员【释放战犬】（模块清单 §3.6）：入场第一手施放（仅限一次），
## 在自身正左 / 正右两格各施放 1 条哈士奇（复用 BattleScenario.spawn_unit）。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

const SKILL_ID: String = "fatui_houndtrainer_release"
const UNIT_ID: String = "fatui_houndtrainer"
const HUSKY_ID: String = "fatui_husky"

var _counts: Array = [0, 0]
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	print("=== vol5 释放战犬（左右各 1 条哈士奇，仅一次）===")
	_test_data()
	_test_ai_summon()
	_finish()


func _test_data() -> void:
	var path: String = "res://data/skills/%s.json" % SKILL_ID
	_check("技能数据存在", FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json(path)
	_check("释放战犬数据：effect summon / summon_config fatui_husky / 两个偏移 / 每场 1 次",
		str(raw.get("effect", "")) == "summon" and str(raw.get("summon_config", "")) == HUSKY_ID
		and (raw.get("summon_offsets", []) as Array).size() == 2 and int(raw.get("uses_per_battle", 0)) == 1)
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("战犬训练员挂上【释放战犬】", (cfg.get("skills", []) as Array).has(SKILL_ID))
	var husky: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % HUSKY_ID)
	_check("哈士奇数据：HP 4 / MOTIVE 195 / SPEED 8",
		int((husky.get("level1", {}) as Dictionary).get("HP", 0)) == 4
		and int((husky.get("level1", {}) as Dictionary).get("MOTIVE", 0)) == 195
		and int((husky.get("level1", {}) as Dictionary).get("SPEED", 0)) == 8)


func _test_ai_summon() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_summon_case", "grid_size": [16, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [6, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [13, 5], "level1_override": {"HP": 60}},
		]}, _balance, _weapons)
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var cast_seen: bool = false
	for step: int in 80:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and str(ev.text) == SKILL_ID:
				cast_seen = true
		if cast_seen:
			break
		if state == BattleSession.State.BATTLE_OVER or state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("AI 战犬训练员施放【释放战犬】（cast=%s）" % str(cast_seen), cast_seen)
	var huskies: Array = []
	for raw2: Variant in s.units:
		var u: UnitState = raw2 as UnitState
		if u != null and u.config_id == HUSKY_ID:
			huskies.append(u)
	_check("场上多了 2 条哈士奇（%d）" % huskies.size(), huskies.size() == 2)
	var cells: Array = []
	for h: Variant in huskies:
		cells.append(s.grid.get_cell_of((h as UnitState).unit_id))
	cells.sort()
	_check("哈士奇落在训练员正左 (5,5) 与正右 (7,5)：%s" % str(cells),
		cells == [Vector2i(5, 5), Vector2i(7, 5)])
	_check("哈士奇 HP = 4（来自单位数据）", huskies.size() == 2 and (huskies[0] as UnitState).get_hp() == 4)
	_check("释放战犬每场只有 1 次（剩余次数 0）",
		s.unit_by_id(1).skill_uses_left(StringName(SKILL_ID)) == 0)
	# 用户 2026-12-30 bug 7：召唤物必须登记进会话 / 行动轴（旧代码只调 scenario.spawn_unit →
	# 哈士奇进了棋盘与视图，但不在 TurnManager 单位表里，行动条上永远没有它）
	var husky_ids: Array[int] = []
	for h2: Variant in huskies:
		husky_ids.append((h2 as UnitState).unit_id)
	var all_in_turn_manager: bool = husky_ids.size() == 2
	for hid: int in husky_ids:
		if session.turn_manager.get_unit(hid) == null:
			all_in_turn_manager = false
	_check("哈士奇登记进 TurnManager 单位表（%s）" % str(husky_ids), all_in_turn_manager)
	var all_in_session: bool = husky_ids.size() == 2
	for hid2: int in husky_ids:
		var found: bool = false
		for su: UnitState in session.units:
			if su.unit_id == hid2:
				found = true
		if not found:
			all_in_session = false
	_check("哈士奇登记进 session.units（与波次刷怪同一套运行时入场登记）", all_in_session)
	# 召唤当回合 AP=0、不占轴（add_unit_late 语义）；下一个大回合行动轴必须出现哈士奇
	var round_before: int = session.round_number()
	for step2: int in 200:
		var st2: int = session.advance()
		if session.round_number() > round_before:
			break
		if st2 == BattleSession.State.WAITING_INPUT:
			session.end_turn()
	var display: Array[int] = session.turn_manager.action_axis_display()
	var axis_after: bool = husky_ids.size() == 2 and display.has(husky_ids[0]) and display.has(husky_ids[1])
	_check("下个大回合行动条显示 2 条哈士奇（display=%s / round %d→%d）" % [
		str(display), round_before, session.round_number()], axis_after)
	var ap_after: int = (s.unit_by_id(husky_ids[0]) as UnitState).get_ap() if husky_ids.size() == 2 else -1
	_check("哈士奇次回合 AP = 2（进场当回合 AP=0，次回合正常行动）", ap_after == 2)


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
