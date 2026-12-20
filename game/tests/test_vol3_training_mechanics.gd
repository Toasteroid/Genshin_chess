extends SceneTree
## T10 机制：开场红框 StoryView、scripted_shot 统一开火链（AttackAction profile 覆盖）、近战开火靶标槽位。
## 运行：godot --headless --path game -s res://tests/test_vol3_training_mechanics.gd

const MAP_PATH: String = "res://data/maps/fairy_village_trainground.json"
const BattleScenarioClass = preload("res://scripts/core/battle_scenario.gd")
const BattleSessionClass = preload("res://scripts/core/battle_session.gd")
const CombatBalanceClass = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistryClass = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const SelectionStateClass = preload("res://scripts/ui/battle/selection_state.gd")
const StoryViewClass = preload("res://scripts/ui/battle/story_view.gd")
const StoryActionPortClass = preload("res://scripts/ui/battle/story_action_port.gd")
const BattleEventClass = preload("res://scripts/core/battle_event.gd")
const AttackActionClass = preload("res://scripts/core/attack_action.gd")
const ApEconomyClass = preload("res://scripts/core/ap_economy.gd")
const TargetShotIntentClass = preload("res://scripts/ui/battle/target_shot_intent.gd")
const StorySkipPlannerClass = preload("res://scripts/systems/script/story_skip_planner.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _weapons: WeaponRegistry = null
var _hediffs: HediffRegistry = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T10 训练机制（开场红框 / 假人射击 / 近战靶标） ===")
	AttackActionClass.verbose = false
	_balance = CombatBalanceClass.load_from()
	_weapons = WeaponRegistryClass.new()
	_weapons.load_all()
	_hediffs = HediffRegistryClass.new()
	_hediffs.load_all()
	await _test_title_card()
	_test_scripted_shot()
	_test_melee_target_fire()
	_test_action_port()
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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _test_title_card() -> void:
	var view = StoryViewClass.new()
	root.add_child(view)
	await _frames(2)
	view.show_title_card("欢迎来到至冬，雪原，以及——雪原上的人们。")
	_check("开场红框可见且文本正确", view.has_title_card()
		and view.title_card_text() == "欢迎来到至冬，雪原，以及——雪原上的人们。")
	var border: Color = view.title_card_border_color()
	_check("开场红框是红色描边（r=%.2f g=%.2f b=%.2f）" % [border.r, border.g, border.b],
		border.r > 0.5 and border.r > border.g * 2.0 and border.r > border.b * 2.0)
	_check("开场红框期间 busy（blocks_input 等价）为真", view.is_busy())
	view.advance()
	_check("开场红框期间点击不推进/不关闭", view.has_title_card() and view.is_busy())
	view.hide_title_card()
	_check("title_card_hide 后不可见且解除 busy", not view.has_title_card() and not view.is_busy())
	view.show_title_card("测试")
	view.hide_all()
	_check("hide_all（章节重启/跳过）会收掉开场红框", not view.has_title_card() and not view.is_busy())
	view.queue_free()
	await _frames(1)


func _wait_for_input(session: BattleSession) -> int:
	var guard: int = 0
	var state: int = BattleSessionClass.State.IDLE
	while guard < 300:
		guard += 1
		state = session.advance()
		if state == BattleSessionClass.State.WAITING_INPUT or state == BattleSessionClass.State.BATTLE_OVER:
			return state
	return state


func _drain_into(session: BattleSession, out: Array) -> void:
	for ev: BattleEvent in session.drain_events():
		out.append(ev)


func _test_scripted_shot() -> void:
	var s: BattleScenario = BattleScenarioClass.from_json(MAP_PATH, _balance, _weapons)
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	_spawn_chapter_units(s, "vol3_5_prasatige")
	_check("scripted_shot 场景装配无错（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	_wait_for_input(session)
	var prasatige: UnitState = s.unit_by_id(4)
	var shooters: Array[UnitState] = []
	for uid: int in [105, 106, 107, 108]:
		shooters.append(s.unit_by_id(uid))
	_check("初始：Prasatige 护盾 15 / HP 7；4 个射击假人 HP4", prasatige != null
		and is_equal_approx(prasatige.get_shield(), 15.0) and prasatige.get_hp() == 7
		and shooters.all(func(u: UnitState) -> bool: return u != null and u.get_max_hp() == 4))
	if prasatige == null:
		return
	var events: Array = []
	var shot_resolved: int = 0
	for i: int in 4:
		var attacker: UnitState = shooters[i]
		var weapon: WeaponState = s.main_weapon_of(attacker.unit_id)
		var profile: Dictionary = {"kind": "unit", "guaranteed_hit": true, "damage": 1.0, "shots": 1}
		var action: AttackAction = AttackActionClass.new(
			attacker, prasatige, weapon,
			s.grid.get_cell_of(attacker.unit_id), s.grid.get_cell_of(prasatige.unit_id), true,
			Callable(s.grid, "cell_kind_at"), _balance, session.rng, session.event_sink(),
			ApEconomyClass.free_action(), false, profile)
		_check("假人 u%d 以 0 AP 提交统一开火行动" % attacker.unit_id, session.submit(action))
		_wait_for_input(session)
		_drain_into(session, events)
		_wait_for_input(session)
		_drain_into(session, events)
	for ev: BattleEvent in events:
		if ev.kind == BattleEventClass.Kind.SHOT_RESOLVED \
				and ev.unit_id >= 105 and ev.unit_id <= 108 and ev.other_id == 4:
			shot_resolved += 1
	_check("4 次必中 1 伤害射击后 Prasatige 护盾 15→11、HP 仍 7（统一伤害链 shield 先承伤）",
		is_equal_approx(prasatige.get_shield(), 11.0) and prasatige.get_hp() == 7)
	var attack_events: int = 0
	var retaliate_events: int = 0
	var retaliate_victims: Dictionary = {}
	for ev: BattleEvent in events:
		if ev.kind == BattleEventClass.Kind.ACTION_PERFORMED and ev.text == "attack" \
				and ev.unit_id >= 105 and ev.unit_id <= 108 and ev.other_id == 4:
			attack_events += 1
		if ev.kind == BattleEventClass.Kind.DAMAGE_DEALT and ev.unit_id == 4 and ev.text == "retaliate":
			retaliate_events += 1
			retaliate_victims[ev.other_id] = true
	_check("4 个射击假人各发出一次 ACTION attack（实际 %d）" % attack_events, attack_events == 4)
	_check("【以牙还牙】反击事件 ≥4 且覆盖 2×2 全部 4 个假人（实际 %d 条 / 受害者 %d）" % [retaliate_events, retaliate_victims.size()],
		retaliate_events >= 4 and retaliate_victims.size() == 4)
	_check("假人射击走 SHOT_RESOLVED（每发一次，实际 %d）" % shot_resolved, shot_resolved == 4)
	var all_dead: bool = shooters.all(func(u: UnitState) -> bool: return u != null and u.is_gone())
	_check("4 个 HP4 射击假人各吃 4 次反击后全部倒下", all_dead)


func _test_melee_target_fire() -> void:
	var s: BattleScenario = BattleScenarioClass.from_json(MAP_PATH, _balance, _weapons)
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	# 靶子按章由剧本 spawn_targets 生成：这里按同一份数据给安妮西娅训练补上 T1
	var t1_err: String = s.targets.add(Vector2i(29, 74), 1)
	_check("安妮西娅 T1 靶子可由训练数据生成（%s）" % t1_err, t1_err.is_empty() and s.targets.has(Vector2i(29, 74)))
	if s == null or s.has_errors():
		_check("melee 场景装配", false)
		return
	var session: BattleSession = s.make_session()
	_wait_for_input(session)
	var guard: int = 0
	while session.current_unit() != null and session.current_unit().config_id != "anisya" and guard < 12:
		guard += 1
		session.end_turn()
		_wait_for_input(session)
	var an: UnitState = session.current_unit()
	_check("推进到安妮西娅回合（%s）" % (an.config_id if an != null else "null"),
		an != null and an.config_id == "anisya")
	if an == null or an.config_id != "anisya":
		return
	var selection = SelectionStateClass.new()
	selection.selected_unit_id = an.unit_id
	var target_cell: Vector2i = Vector2i(29, 74)
	var melee_weapon: WeaponState = TargetShotIntentClass.weapon_of_slot(s, an, "melee")
	_check("槽位→武器：安妮西娅 melee = 主手剑（is_melee）",
		melee_weapon != null and melee_weapon.definition != null and melee_weapon.definition.is_melee())
	var plan: Dictionary = TargetShotIntentClass.plan(session, s, selection, target_cell, session.event_sink(), false, "melee")
	var action: TargetShotAction = plan.get("action") as TargetShotAction
	_check("TargetShotIntent.plan(slot=melee) 合法（ok=%s reason=%s）" % [str(plan.get("ok")), str(plan.get("reason"))],
		bool(plan.get("ok", false)) and action != null)
	if action == null:
		return
	_check("计划生成的 TargetShotAction.slot == melee（不是 main）", action.slot == "melee")
	_check("目标 T1 (29,74) 存在且可被近战打掉",
		s.targets != null and s.targets.has(target_cell) and action.validate().is_empty())
	var events: Array = []
	session.submit(action)
	_wait_for_input(session)
	_drain_into(session, events)
	_wait_for_input(session)
	_drain_into(session, events)
	var tag_ok: bool = false
	for ev: BattleEvent in events:
		if ev.kind == BattleEventClass.Kind.TARGET_DESTROYED and ev.unit_id == an.unit_id \
				and ev.tag == "melee":
			tag_ok = true
	_check("真实动作结算发出 TARGET_DESTROYED(unit=3, tag=melee)（要求1 触发源）", tag_ok)
	_check("T1 靶标被击碎", s.targets != null and not s.targets.has(target_cell))


func _test_action_port() -> void:
	var port = StoryActionPortClass.new()
	var emissions: Array = []
	port.scripted_shots_requested.connect(func(shots: Array, flag: String) -> void:
		emissions.append({"shots": shots, "flag": flag}))
	var bad_empty: Dictionary = port.scripted_shots([], "")
	_check("port.scripted_shots 拒绝空 shots（%s）" % str(bad_empty.get("reason", "")),
		not bool(bad_empty.get("ok", true)))
	var bad_entry: Dictionary = port.scripted_shots(["x"], "")
	_check("port.scripted_shots 拒绝非对象条目", not bool(bad_entry.get("ok", true)))
	var bad_id: Dictionary = port.scripted_shots([{"unit": 1}], "")
	_check("port.scripted_shots 拒绝缺少 target", not bool(bad_id.get("ok", true)))
	var ok: Dictionary = port.scripted_shots([{"unit": 10, "target": 4, "damage": 1}], "flag_x")
	_check("port.scripted_shots 合法时发信号（1 次）且携带 flag",
		bool(ok.get("ok", false)) and emissions.size() == 1
		and str((emissions[0] as Dictionary).get("flag", "")) == "flag_x")
	_check("剧本新动作在 skip planner 中已分类（title_card/title_card_hide/scripted_shot → DROP）",
		StorySkipPlannerClass.is_classified("title_card") and StorySkipPlannerClass.is_classified("title_card_hide")
		and StorySkipPlannerClass.is_classified("scripted_shot")
		and StorySkipPlannerClass.policy_of("title_card") == StorySkipPlannerClass.Policy.DROP
		and StorySkipPlannerClass.policy_of("scripted_shot") == StorySkipPlannerClass.Policy.DROP)


## 按剧本数据把某一训练章生成的假人生成到场景里（同一份数据源：spawn_unit.entry）。
func _spawn_chapter_units(s: BattleScenario, chapter_id: String) -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)) as Dictionary
	for ch: Variant in ((level.get("script", {}) as Dictionary).get("chapters", []) as Array):
		if not (ch is Dictionary) or str((ch as Dictionary).get("id", "")) != chapter_id:
			continue
		for raw: Variant in ((ch as Dictionary).get("steps", []) as Array):
			if not (raw is Dictionary):
				continue
			var st: Dictionary = raw as Dictionary
			if str(st.get("op", "")) != "spawn_unit":
				continue
			var entry: Dictionary = (st.get("entry", {}) as Dictionary).duplicate(true)
			var c: Array = entry.get("cell", [0, 0]) as Array
			s.spawn_unit(entry, Vector2i(int(c[0]), int(c[1])))
