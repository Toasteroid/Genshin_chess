extends SceneTree
## P5 守卫：新敌人只靠数据接入（测试夹具注入、不必新增生产 GDScript / data/units 文件）。
## 运行：godot --headless --path game -s res://tests/test_ai_new_enemy_onboarding.gd

const FIXTURE_PATH: String = "res://tests/fixtures/ai_new_enemy_probe.json"
const Validator = preload("res://scripts/systems/assembly/content_validator.gd")
const Registry = preload("res://scripts/systems/assembly/content_registry.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

var _checks: int = 0
var _failures: int = 0
var _fixture: Dictionary = {}
var _probe_unit: Dictionary = {}
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== P5 新敌人零特例接入守卫 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeightsClass.load_from()
	_fixture = ConfigLoader.read_json(FIXTURE_PATH)
	_probe_unit = _fixture.get("probe_unit", {}) as Dictionary
	_check("探针夹具可解析且含新敌人配置与场景", not _fixture.is_empty() and str(_probe_unit.get("id", "")) == "ai_probe_warden" and not (_fixture.get("units", []) as Array).is_empty())
	_test_validator_accepts_and_rejects()
	_test_registry_override_and_isolation()
	await _test_real_scene_and_onboarding()
	_test_real_ai_action()
	Registry.clear_unit_overrides_for_test()
	_check("测试结束清理注入后不再有虚拟单位覆盖", not Registry.has_unit_override_for_test("ai_probe_warden"))
	if _scene != null:
		_scene.queue_free()
		await _frames(2)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _has_forbidden(text: String) -> bool:
	return text.contains("·") or text.contains("|")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _errors_text(errors: Array[String]) -> String:
	return " | ".join(errors)


func _validate_bad(label: String, mutate: Callable, expect_parts: Array[String]) -> void:
	var bad: Dictionary = _probe_unit.duplicate(true)
	mutate.call(bad)
	var errors: Array[String] = Validator.validate_unit_fixture("ai_probe_warden.json", bad)
	var text: String = _errors_text(errors)
	var ok: bool = not errors.is_empty()
	for part: String in expect_parts:
		if not text.contains(part):
			ok = false
	_check("反向守卫：%s 报错且点名原因（%s）" % [label, text.left(120)], ok)


func _test_validator_accepts_and_rejects() -> void:
	var valid_errors: Array[String] = Validator.validate_unit_fixture("ai_probe_warden.json", _probe_unit)
	_check("ContentValidator 接受仅数据定义的新敌人（0 错误：%s）" % _errors_text(valid_errors), valid_errors.is_empty())
	var all_errors: Array[String] = Validator.validate_all()
	_check("全量内容校验仍无错误（%s）" % _errors_text(all_errors), all_errors.is_empty())
	_check("新敌人只存在于测试夹具，不在生产 data/units", not FileAccess.file_exists("res://data/units/ai_probe_warden.json"))
	_validate_bad("非法角色引用", func(d: Dictionary) -> void: (d["tactical"] as Dictionary)["role_fit"]["not_a_role"] = 1.0, ["role_fit", "not_a_role"])
	_validate_bad("未知 behavior 键", func(d: Dictionary) -> void: (d["tactical"] as Dictionary)["behaviors"]["not_a_behavior"] = 0.5, ["behaviors", "not_a_behavior"])
	_validate_bad("越界 protect_priority", func(d: Dictionary) -> void: (d["tactical"] as Dictionary)["behaviors"]["protect_priority"] = 5.0, ["protect_priority"])
	_validate_bad("未知 tactical 标签", func(d: Dictionary) -> void: ((d["tactical"] as Dictionary)["tags"] as Array).append("probe_unknown"), ["未知标签", "probe_unknown"])
	_validate_bad("敌方缺少 tactical 块", func(d: Dictionary) -> void: d.erase("tactical"), ["敌方单位", "tactical"])
	_validate_bad("敌方 tactical 为空对象", func(d: Dictionary) -> void: d["tactical"] = {}, ["敌方单位", "tactical"])
	_validate_bad("缺少 pressure", func(d: Dictionary) -> void: d.erase("pressure"), ["pressure"])
	_validate_bad("缺少 volume 归属", func(d: Dictionary) -> void: d.erase("volume"), ["volume", "归属"])
	# 玩家角色不强制 tactical（当前 15 个玩家角色都没有）
	var maxim: Dictionary = ConfigLoader.read_json("res://data/units/maxim.json")
	var player_errors: Array[String] = Validator.validate_unit_fixture("maxim.json", maxim)
	_check("玩家角色缺 tactical 不报错（只强制敌方）：%s" % _errors_text(player_errors), not maxim.has("tactical") and player_errors.is_empty())


func _test_registry_override_and_isolation() -> void:
	Registry.clear_unit_overrides_for_test()
	_check("注入前没有 ai_probe_warden 覆盖", not Registry.has_unit_override_for_test("ai_probe_warden"))
	var empty_ok: bool = Registry.register_unit_override_for_test({})
	_check("空 id 的注入被拒绝且不静默（返回 false）", not empty_ok and not Registry.has_unit_override_for_test(""))
	var reg_ok: bool = Registry.register_unit_override_for_test(_probe_unit)
	var loaded: Dictionary = Registry.load_unit_config("ai_probe_warden")
	_check("测试注入后可读取新敌人配置且保留 tactical/volume", reg_ok and str(loaded.get("id", "")) == "ai_probe_warden" and str(loaded.get("volume", "")) == "shared" and not ((loaded.get("tactical", {}) as Dictionary).is_empty()))
	_check("测试注入的 virtual 单位归属查询返回 shared", Registry.volume_of("units", "ai_probe_warden") == "shared")


func _test_real_scene_and_onboarding() -> void:
	_scene = load("res://scenes/battle/battle.tscn").instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	_scene.scenario_path = FIXTURE_PATH
	_scene.map_path = "res://data/maps/fairy_village_01.json"
	_scene.volume_owners_override = {"units": {"ai_probe_warden": "shared"}}
	root.add_child(_scene)
	await _frames(8)
	if _scene.session == null:
		_check("真实 BattleScene 用测试夹具建立会话（新敌人被场景接纳）", false)
		_check("真实场景自动角色/协同（会话缺失，后续失败）", false)
		return
	_scene.session.set_victory_enabled(false)
	if not _scene.session.is_over():
		await _scene._advance_until_player_turn()
	await _frames(6)
	_scene._refresh_enemy_intent_icons()
	await _frames(4)
	_scene._ensure_intent_detail_panel()
	var snap3: Dictionary = _scene.intent_presenter.intent_of(3)
	var snap4: Dictionary = _scene.intent_presenter.intent_of(4)
	_check("真实场景新敌人 u3 被协调器自动分配为 protector、短标签「护卫」",
		str(snap3.get("role_id", "")) == "protector" and bool(snap3.get("is_protector", false)) 		and str(snap3.get("short_label", "")) == "护卫" and (snap3.get("protect_target_ids", []) as Array).has(4))
	_check("既有炮兵 u4 自动为 artillery 且被新护卫保护「炮兵 被护卫」",
		str(snap4.get("role_id", "")) == "artillery" and bool(snap4.get("is_protected_hvt", false)) 		and str(snap4.get("short_label", "")) == "炮兵 被护卫")
	var roles: Dictionary = {}
	var labels_ok: bool = true
	var focus_ok: bool = false
	var bad_text: bool = false
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		var snap: Dictionary = _scene.intent_presenter.intent_of(unit.unit_id)
		if snap.is_empty():
			labels_ok = false
			continue
		roles[str(snap.get("role_id", ""))] = true
		if int(snap.get("focus_target_id", -1)) in [1, 2]:
			focus_ok = true
		var view: UnitView = _scene.unit_views.views.get(unit.unit_id, null)
		if view == null or view.intent_badge_label().text != str(snap.get("short_label", "")) or not view.intent_badge_label().visible:
			labels_ok = false
		for text: String in [str(snap.get("short_label", "")), str(snap.get("action_text", "")), str(snap.get("role_display", "")), str(snap.get("directive_display", "")), str(snap.get("reason_text", ""))]:
			if _has_forbidden(text):
				bad_text = true
	_check("真实场景同时出现既有角色与新护卫（锚点/火力支援/先锋/护卫/炮兵）", roles.has("anchor") and roles.has("fire_support") and roles.has("vanguard") and roles.has("protector") and roles.has("artillery"))
	_check("真实场景全部敌人标签与快照一致可见、集火目标有效、无点号竖线", labels_ok and focus_ok and not bad_text)
	# 详情：新敌人作为护卫显示护卫对象（既有炮兵 u4）
	_scene.selection.set_hover(_scene.scenario.grid.get_cell_of(3))
	_scene._sync_enemy_intent_detail()
	await _frames(2)
	_scene.enemy_intent_detail.show_for_unit(3, true)
	await _frames(2)
	var p = _scene.enemy_intent_detail
	var detail_text: String = "  ".join([str(p.role_label.text), str(p.next_label.text), str(p.reason_label.text), str(p.collab_label.text), str(p.score_label.text)])
	_check("新敌人详情显示「角色：护卫」「指令：护送」与护卫对象 u4", detail_text.contains("角色：护卫") and detail_text.contains("指令：护送") and detail_text.contains("护卫对象：") and detail_text.contains("u4"))
	_check("新敌人详情文案无点号竖线", not _has_forbidden(detail_text))
	# 预览与提交使用同一新敌人（不写日志/不改 AP）
	var unit3: UnitState = _scene.scenario.unit_by_id(3)
	var driver: AiDriver = _scene.ai_source.driver
	var log_before: int = _scene.scenario.ai_decision_log.size()
	var ap_before: int = unit3.get_ap()
	var built: Dictionary = driver.preview_decision(_scene.session, _scene.scenario, unit3, _scene.pathfinder)
	var previewed: AiDecision = built.get("decision", null) as AiDecision
	_check("新敌人 preview_decision 成功且角色=protector、无副作用",
		bool(built.get("ok", false)) and previewed != null and previewed.role_id == "protector" 		and _scene.scenario.ai_decision_log.size() == log_before and unit3.get_ap() == ap_before)


func _test_real_ai_action() -> void:
	var fixture_copy: Dictionary = _fixture.duplicate(true)
	var s: BattleScenario = BattleScenario.from_dict(fixture_copy, _balance, _weapons)
	_check("独立场景装配（新敌人配置来自测试注入）无错误", s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	var session: BattleSession = s.make_session()
	var pf: BattlePathfinder = s.make_pathfinder()
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	var actor: UnitState = null
	for step: int in 80:
		var state: int = session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var current: UnitState = session.current_unit()
		if current == null:
			break
		if current.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		if current.unit_id == 3:
			actor = current
			break
		# 其他敌人由真实 AI 走完，保留回合推进
		var other_decision: AiDecision = driver.submit_one(session, s, pf)
		if other_decision == null or other_decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("真实回合推进到新敌人 u3 自己的行动", actor != null and actor.unit_id == 3)
	if actor == null:
		return
	var before_log: int = s.ai_decision_log.size()
	var built: Dictionary = driver.preview_decision(session, s, actor, pf)
	var previewed: AiDecision = built.get("decision", null) as AiDecision
	_check("新敌人真实回合 preview 成功且角色=protector", bool(built.get("ok", false)) and previewed != null and previewed.role_id == "protector")
	var submitted: AiDecision = driver.submit_one(session, s, pf)
	_check("新敌人真实回合 submit_one 可执行合法决策（kind=%d 已提交=%s）" % [submitted.kind if submitted != null else -1, str(driver.last_submitted)],
		submitted != null and submitted.role_id == "protector" and driver.last_submitted and s.ai_decision_log.size() == before_log + 1)
