extends SceneTree
## 2026-12-31 用户报障守卫：第五章波次敌人被写成 main_weapon=""，导致全队无主武器、
## 被小队协调器排除（role 空白）、被误判 outnumbered → 固守，只会来回走位不开枪。
## 覆盖：
##   1) 全地图静态守卫：条目 main_weapon 显式空串/null 不得覆盖单位配置的非空 equipment.main
##   2) winter_palace_01 波次真实条目：每个敌人 main_weapon == 单位配置 equipment.main
##   3) 真实 spawn_unit（含旧档/旧数据传空 main_weapon）回落配置主武器
##   4) 修复后 8v8 小队：线列军被纳入 squad、分配到角色、指令不再误判 HOLD
##   5) 真实 1v1 AI 对局：线列军在射程内每回合都选择开火而非只走位（主武器开火按 R-27 收全部 AP 并结束回合）

const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const LEVEL_PATH: String = "res://data/maps/winter_palace_01.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeights.load_from()
	print("=== 波次敌人武器与攻击欲望守卫（winter_palace_01 根因） ===")
	_test_map_entries()
	_test_spawn_fallback()
	_test_snapshot_restore_empty_weapon()
	_test_squad_directive_and_roles()
	_test_line_infantry_fires_twice()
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


func _load_json(path: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw as Dictionary if raw is Dictionary else {}


func _unit_main(config_id: String) -> String:
	var d: Dictionary = _load_json("res://data/units/%s.json" % config_id)
	var eq: Dictionary = d.get("equipment", {}) as Dictionary
	return str(eq.get("main", "")) if eq.get("main", null) != null else ""


func _iter_entries(level: Dictionary, callback: Callable) -> void:
	for raw: Variant in (level.get("units", []) as Array):
		if raw is Dictionary:
			callback.call(raw as Dictionary, "units")
	var waves_raw: Variant = level.get("waves", null)
	if waves_raw is Array:
		for w: Variant in (waves_raw as Array):
			if w is Dictionary:
				for raw_u: Variant in ((w as Dictionary).get("units", []) as Array):
					if raw_u is Dictionary:
						callback.call(raw_u as Dictionary, "waves")
	elif waves_raw is Dictionary:
		for key: Variant in (waves_raw as Dictionary).keys():
			var w: Variant = (waves_raw as Dictionary)[key]
			var arr: Array = (w as Array) if w is Array else ((w as Dictionary).get("units", []) as Array if w is Dictionary else [])
			for raw_u2: Variant in arr:
				if raw_u2 is Dictionary:
					callback.call(raw_u2 as Dictionary, "waves")


func _test_map_entries() -> void:
	var map_dir: DirAccess = DirAccess.open("res://data/maps")
	var bad: Array[String] = []
	var maps: int = 0
	if map_dir != null:
		map_dir.list_dir_begin()
		var fname: String = map_dir.get_next()
		while not fname.is_empty():
			if not map_dir.current_is_dir() and fname.ends_with(".json"):
				var level: Dictionary = _load_json("res://data/maps/" + fname)
				if not level.is_empty() and (level.has("units") or level.has("waves")):
					maps += 1
					_iter_entries(level, func(entry: Dictionary, where: String) -> void:
						var cid: String = str(entry.get("config", ""))
						if cid.is_empty():
							return
						var cfg_main: String = _unit_main(cid)
						if cfg_main.is_empty():
							return
						var has_key: bool = entry.has("main_weapon")
						var raw: Variant = entry.get("main_weapon", null)
						var override_id: String = "" if raw == null else str(raw).strip_edges()
						if has_key and override_id.is_empty():
							bad.append("%s %s %s(配置=%s)" % [fname, where, cid, cfg_main]))
			fname = map_dir.get_next()
		map_dir.list_dir_end()
	_check("全地图 %d 张：波次/单位条目不得用空 main_weapon 覆盖配置主武器（违规 %d：%s）" % [maps, bad.size(), str(bad.slice(0, 4))],
		maps >= 10 and bad.is_empty())
	var level: Dictionary = _load_json(LEVEL_PATH)
	var wave_entries: Array[Dictionary] = []
	for wraw: Variant in (level.get("waves", []) as Array):
		if not (wraw is Dictionary):
			continue
		for uraw: Variant in ((wraw as Dictionary).get("units", []) as Array):
			if uraw is Dictionary:
				wave_entries.append(uraw as Dictionary)
	var bad_wave: Array[String] = []
	for entry: Dictionary in wave_entries:
		var cid: String = str(entry.get("config", ""))
		var cfg_main: String = _unit_main(cid)
		var got: String = str(entry.get("main_weapon", ""))
		if cfg_main.is_empty() or got != cfg_main:
			bad_wave.append("%s got=%s want=%s" % [cid, got, cfg_main])
	_check("winter_palace_01 波次 %d 个敌人的 main_weapon 与配置一致（异常 %s）" % [wave_entries.size(), str(bad_wave.slice(0, 4))],
		wave_entries.size() == 32 and bad_wave.is_empty())


func _make_scenario(entries: Array, grid_size: Vector2i = Vector2i(20, 14)) -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict({"id": "enemy_wave_weapons_probe", "grid_size": [grid_size.x, grid_size.y], "seed": 9, "units": entries}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _test_spawn_fallback() -> void:
	var s: BattleScenario = _make_scenario([{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [10, 10], "level1_override": {"HP": 999}}])
	_check("基础场景装配", s != null and not s.has_errors())
	if s == null:
		return
	var level: Dictionary = _load_json(LEVEL_PATH)
	var wave_entry: Dictionary = {}
	for wraw: Variant in (level.get("waves", []) as Array):
		if int((wraw as Dictionary).get("id", 0)) != 3:
			continue
		for uraw: Variant in ((wraw as Dictionary).get("units", []) as Array):
			if str((uraw as Dictionary).get("config", "")) == "fatui_line_infantry":
				wave_entry = (uraw as Dictionary).duplicate(true)
				break
	_check("取到 winter_palace 第 3 波线列军真实条目", not wave_entry.is_empty())
	# 旧存档/旧数据路径：显式传空 main_weapon（BattleSnapshot 重新 spawn 正是这样传）
	var old_entry: Dictionary = wave_entry.duplicate(true)
	old_entry["main_weapon"] = ""
	old_entry["cell"] = [4, 6]
	var spawned: UnitState = s.spawn_unit(old_entry, Vector2i(4, 6))
	_check("空 main_weapon 旧条目重新 spawn 成功（errors=%s）" % str(s.errors), spawned != null and not s.has_errors())
	if spawned != null:
		_check("旧条目回落配置主武器 fatui_rifle（main_weapon_of=%s / id=%s）" % [
			str(s.main_weapon_of(spawned.unit_id) != null), spawned.main_weapon_id()],
			s.main_weapon_of(spawned.unit_id) != null and spawned.main_weapon_id() == "fatui_rifle"
			and s.main_weapon_of(spawned.unit_id).definition != null and s.main_weapon_of(spawned.unit_id).definition.max_range == 6)
	# 显式非空覆盖仍优先
	var alt: Dictionary = wave_entry.duplicate(true)
	alt["main_weapon"] = "burst_rifle"
	alt["cell"] = [6, 6]
	var alt_unit: UnitState = s.spawn_unit(alt, Vector2i(6, 6))
	_check("显式非空 main_weapon 覆盖仍生效（burst_rifle）", alt_unit != null and alt_unit.main_weapon_id() == "burst_rifle" and s.main_weapon_of(alt_unit.unit_id) != null)


func _test_snapshot_restore_empty_weapon() -> void:
	# 旧存档路径：BattleSnapshot 用 state.main_weapon 空串重新 spawn，需要同时修复 scenario 武器表与 unit.main_weapon_id。
	var s: BattleScenario = _make_scenario([{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [10, 10], "level1_override": {"HP": 999}}])
	if s == null:
		_check("旧档快照恢复场景装配", false)
		return
	var probe: UnitState = s.spawn_unit({"unit_id": 99, "config": "fatui_line_infantry", "side": "ENEMY", "main_weapon": "", "cell": [2, 2]}, Vector2i(2, 2))
	var old_state: Dictionary = probe.to_dict() if probe != null else {}
	var probe_id: int = probe.unit_id if probe != null else -1
	if probe_id >= 0:
		if s.has_method("discard_unit"):
			s.discard_unit(probe_id)
	old_state["main_weapon"] = ""
	old_state["side_weapon"] = ""
	var snapshot: Dictionary = {"units": [{"unit_id": 2, "config": "fatui_line_infantry", "side": UnitState.Side.ENEMY, "cell": [4, 6], "state": old_state}]}
	var errors: Array[String] = BattleSnapshot.apply(snapshot, s, s.grid, null, null, Callable(_hediffs, "get_definition"))
	var restored: UnitState = s.unit_by_id(2)
	_check("旧档快照找回空武器线列军：重新装配+回填成功（errors=%s）" % str(errors), errors.is_empty() and restored != null and s.main_weapon_of(2) != null)
	_check("旧档回填后 unit.main_weapon_id 与场景主武器一致（%s）" % (restored.main_weapon_id() if restored != null else "null"), restored != null and restored.main_weapon_id() == "fatui_rifle")


func _spawn_wave_entries(s: BattleScenario, level: Dictionary, wave_id: int, start_cell: Vector2i) -> Array[UnitState]:
	var out: Array[UnitState] = []
	var wave: Dictionary = {}
	for wraw: Variant in (level.get("waves", []) as Array):
		if int((wraw as Dictionary).get("id", 0)) == wave_id:
			wave = wraw as Dictionary
			break
	var index: int = 0
	for uraw: Variant in (wave.get("units", []) as Array):
		if not (uraw is Dictionary):
			continue
		var payload: Dictionary = (uraw as Dictionary).duplicate(true)
		payload.erase("unit_id")
		var cell: Vector2i = Vector2i(start_cell.x + index, start_cell.y)
		var unit: UnitState = s.spawn_unit(payload, cell)
		if unit != null:
			out.append(unit)
		index += 1
	return out


func _test_squad_directive_and_roles() -> void:
	var players: Array = []
	for i: int in 8:
		players.append({"unit_id": i + 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [3 + i, 7], "level1_override": {"HP": 999}})
	var s: BattleScenario = _make_scenario(players)
	_check("8 人我方场景装配", s != null and not s.has_errors())
	if s == null:
		return
	var level: Dictionary = _load_json(LEVEL_PATH)
	var enemies: Array[UnitState] = _spawn_wave_entries(s, level, 3, Vector2i(3, 2))
	_check("真实刷出 winter_palace 第 3 波 9 名敌人（errors=%s）" % str(s.errors), enemies.size() == 9 and not s.has_errors())
	var line_ids: Array[int] = []
	for u: UnitState in enemies:
		if u.config_id == "fatui_line_infantry":
			line_ids.append(u.unit_id)
	_check("波次含 5 名线列军且都带 fatui_rifle", line_ids.size() == 5 and line_ids.all(func(uid: int) -> bool:
		return s.main_weapon_of(uid) != null and s.unit_by_id(uid).main_weapon_id() == "fatui_rifle"))
	var plan: Dictionary = AiSquadCoordinator.ensure_plan(s, s.grid, UnitState.Side.ENEMY, 1, _balance)
	var ctx: Dictionary = plan.get("context", {}) as Dictionary
	_check("小队统计纳入全部 9 名敌人（squad_count=%s，不再只剩 2 名技能兵）" % str(ctx.get("squad_count", -1)), int(ctx.get("squad_count", -1)) == 9)
	_check("9 对 8 不再 outnumbered（%s）" % str(ctx.get("outnumbered", true)), not bool(ctx.get("outnumbered", true)))
	_check("指令不再误判固守（directive=%s / 原因=%s）" % [str(plan.get("directive", "")), str(plan.get("directive_reason", ""))],
		str(plan.get("directive", "")) != "HOLD" and not str(plan.get("directive", "")).is_empty())
	var missing_roles: Array[int] = []
	for uid: int in line_ids:
		if AiSquadCoordinator.role_id_of(plan, uid).is_empty():
			missing_roles.append(uid)
	_check("5 名线列军全部被分配角色（缺角色 %s；roles=%s）" % [str(missing_roles), str(plan.get("roles", {}))], missing_roles.is_empty())
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	var probe_unit: UnitState = s.unit_by_id(line_ids[0]) if not line_ids.is_empty() else null
	var built: Dictionary = driver.preview_decision(session, s, probe_unit, s.make_pathfinder()) if probe_unit != null else {}
	var probe_decision: AiDecision = built.get("decision", null) as AiDecision
	var planned_attack: bool = probe_decision != null and not probe_decision.planned_action.is_empty() and int(probe_decision.planned_action.get("target_unit_id", -1)) >= 0
	_check("8v8 小队中的线列军预览选择开火或移动后开火（kind=%s role=%s directive=%s planned=%s）" % [
		AiDecision.kind_name(probe_decision.kind) if probe_decision != null else "null",
		probe_decision.role_id if probe_decision != null else "",
		probe_decision.directive_id if probe_decision != null else "",
		str(planned_attack)],
		probe_decision != null and (probe_decision.kind == AiDecision.Kind.ATTACK or planned_attack) and probe_decision.directive_id != "HOLD" and not probe_decision.role_id.is_empty())


func _test_line_infantry_fires_twice() -> void:
	# 旧数据形态（main_weapon=""）也必须靠回落恢复主武器并开火；双方 AI 跑真实会话。
	var s: BattleScenario = _make_scenario([
		{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [8, 6], "level1_override": {"HP": 999}},
		{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 6], "main_weapon": "", "level1_override": {"HP": 999}},
	])
	_check("1v1 真实对局场景装配", s != null and not s.has_errors())
	if s == null:
		return
	var enemy: UnitState = s.unit_by_id(2)
	_check("旧数据空 main_weapon 线列军仍有主武器（%s）" % str(s.main_weapon_of(2) != null), s.main_weapon_of(2) != null)
	var session: BattleSession = s.make_session()
	var finder: BattlePathfinder = s.make_pathfinder()
	var driver: AiDriver = AiDriver.new(_balance, _weights)
	var enemy_attacks: int = 0
	var enemy_moves: int = 0
	var enemy_decisions: Array[AiDecision] = []
	for step: int in 80:
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.BATTLE_OVER or session.is_over():
			break
		if state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		var decision: AiDecision = driver.submit_one(session, s, finder)
		if actor.unit_id == 2:
			enemy_decisions.append(decision)
			if decision.kind == AiDecision.Kind.ATTACK:
				enemy_attacks += 1
			elif decision.kind == AiDecision.Kind.MOVE:
				enemy_moves += 1
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
		if enemy_attacks >= 2:
			break
	_check("真实会话中线列军连续两回合均在射程内选择开火（attacks=%d moves=%d decisions=%s；主武器开火 R-27 收全部 AP 结束回合）" % [enemy_attacks, enemy_moves, str(enemy_decisions.map(func(d: AiDecision) -> String: return AiDecision.kind_name(d.kind)))],
		enemy_attacks >= 2 and enemy_moves == 0)
	var first_directive: String = enemy_decisions[0].directive_id if not enemy_decisions.is_empty() else ""
	var first_role: String = enemy_decisions[0].role_id if not enemy_decisions.is_empty() else ""
	_check("线列军决策带角色且不是误判固守（role=%s directive=%s）" % [first_role, first_directive],
		not first_role.is_empty() and first_directive != "HOLD")
