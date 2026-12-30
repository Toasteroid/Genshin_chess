extends SceneTree
## P0：AI 行为基线体检器（离线只读，不改任何生产逻辑/数据）。
## 口径与覆盖边界见 AI升级执行文档/P0_基线测量与护栏_修改思路.md：
##   真实关卡名单（按 volume_digest 同口径压平波次、去 script/targets）+ 真实战斗逻辑 + 固定 seed 的无 UI 确定性对局；
##   双方均由同一 AiDriver/AiBrain 决策，仅统计 ENEMY 方指标；每关默认跑两遍以校验确定性。
## 用法：
##   godot --headless --path game -s res://tools/ai_audit/ai_behavior_report.gd -- --seed=20261206 --levels=fairy_village_01,winter_palace_01 --out=<abs json>

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const ContentRegistry = preload("res://scripts/systems/assembly/content_registry.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const CellKindClass = preload("res://scripts/shared/cell_kind.gd")
const MetricsClass = preload("res://tools/ai_audit/ai_behavior_metrics.gd")
const DEFAULT_LEVELS: Array[String] = ["fairy_village_01", "winter_palace_01"]
const DEFAULT_SEED: int = 20261206
const DEFAULT_MAX_STEPS: int = 4000
const COVERAGE_NOTE: String = "Real level roster (waves flattened, script/targets removed, same as volume_digest) + real battle logic + fixed seed deterministic AI-vs-AI simulation; enemy-side metrics only; no UI/story/wave triggers; complements, not replaces, real BattleScene/full_flow tests and manual play."


func _initialize() -> void:
	var opts: Dictionary = _parse_args()
	var levels: Array = opts.get("levels", DEFAULT_LEVELS) as Array
	var seed_value: int = int(opts.get("seed", DEFAULT_SEED))
	var max_steps: int = int(opts.get("max_steps", DEFAULT_MAX_STEPS))
	var repro: bool = bool(opts.get("repro", true))
	var out_path: String = str(opts.get("out", ""))
	var report_levels: Dictionary = {}
	var exit_code: int = 0
	print("[AI-AUDIT] seed=%d max_steps=%d levels=%s repro=%s" % [seed_value, max_steps, str(levels), str(repro)])
	for raw_level: Variant in levels:
		var level_id: String = str(raw_level)
		var result: Dictionary = _run_level(level_id, seed_value, max_steps, repro)
		report_levels[level_id] = result
		_print_level_summary(level_id, result)
		if not bool(result.get("ok", false)):
			exit_code = 1
	var report: Dictionary = {
		"schema_version": 1,
		"tool": "ai_behavior_report.gd",
		"purpose": "P0 AI behavior baseline (read-only)",
		"coverage": COVERAGE_NOTE,
		"seed": seed_value,
		"max_steps": max_steps,
		"repro": repro,
		"levels": report_levels,
	}
	if not out_path.is_empty():
		var file: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			push_error("ai_behavior_report: 无法写报告：%s" % out_path)
			exit_code = 2
		else:
			file.store_string(JSON.stringify(report, "  ") + "\n")
			file.close()
			print("[AI-AUDIT] report saved: %s" % out_path)
	print("[AI-AUDIT] %s" % ("FAIL" if exit_code != 0 else "OK"))
	quit(exit_code)


func _parse_args() -> Dictionary:
	var levels: Array[String] = []
	levels.assign(DEFAULT_LEVELS)
	var opts: Dictionary = {"levels": levels, "seed": DEFAULT_SEED, "max_steps": DEFAULT_MAX_STEPS, "repro": true, "out": ""}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--levels="):
			levels.clear()
			for token: String in arg.substr(9).split(",", false):
				var name: String = token.strip_edges()
				if not name.is_empty():
					levels.append(name)
			opts["levels"] = levels
		elif arg.begins_with("--seed="):
			opts["seed"] = int(arg.substr(7))
		elif arg.begins_with("--max-steps="):
			opts["max_steps"] = maxi(1, int(arg.substr(12)))
		elif arg.begins_with("--out="):
			opts["out"] = arg.substr(6)
		elif arg == "--repro=0" or arg == "--no-repro":
			opts["repro"] = false
		elif arg == "--repro=1":
			opts["repro"] = true
	return opts


func _run_level(level_id: String, seed_value: int, max_steps: int, repro: bool) -> Dictionary:
	var first: Dictionary = _simulate_level(level_id, seed_value, max_steps)
	if not bool(first.get("ok", false)):
		return first
	if not repro:
		first["reproducible"] = true
		first["repro_runs"] = 1
		return first
	var second: Dictionary = _simulate_level(level_id, seed_value, max_steps)
	var match_ok: bool = bool(second.get("ok", false)) and str(first.get("decision_digest", "")) == str(second.get("decision_digest", "")) and str(first.get("final_digest", "")) == str(second.get("final_digest", ""))
	first["reproducible"] = match_ok
	first["repro_runs"] = 2
	if not match_ok:
		first["ok"] = false
		first["error"] = "determinism mismatch between two runs (decision_digest/final_digest differ)"
		first["repro_check"] = {
			"run1_decision": first.get("decision_digest", ""),
			"run2_decision": second.get("decision_digest", ""),
			"run1_final": first.get("final_digest", ""),
			"run2_final": second.get("final_digest", ""),
		}
	return first


func _simulate_level(level_id: String, seed_value: int, max_steps: int) -> Dictionary:
	var path: String = "res://data/maps/%s.json" % level_id
	if not FileAccess.file_exists(path):
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "level json missing: %s" % path}
	var level_data: Dictionary = ContentRegistry.load_level_json(path)
	var data: Dictionary = _roster_data(level_data)
	data["seed"] = seed_value
	var map_data: MapData = ContentRegistry.load_map_data(path)
	var real_grid: GridState = MapLoader.load_grid(map_data)
	if real_grid == null:
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "MapLoader.load_grid failed: %s" % path}
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict(data, balance, registry)
	if scenario == null or scenario.has_errors():
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "scenario assembly failed: %s" % str(scenario.errors if scenario != null else "null")}
	# 与真实 BattleScene 同口径：始终绑定 HediffRegistry（否则所有治疗/防御/瞄准等 Hediff 技能会被拒，基线失真）。
	var hediffs: HediffRegistryClass = HediffRegistryClass.new()
	if not hediffs.load_all():
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "HediffRegistry load failed"}
	scenario.hediff_lookup = Callable(hediffs, "get_definition")
	# 与真实 BattleScene 同口径：MapLoader 构建含地形/墙体/家具掩体/门语义的 GridState，再由 scenario.adopt_grid 落位。
	if not scenario.adopt_grid(real_grid):
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "adopt_grid failed: %s" % str(scenario.errors)}
	var session: BattleSession = scenario.make_session()
	if scenario.has_errors():
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "initial state failed: %s" % str(scenario.errors)}
	var finder: BattlePathfinder = scenario.make_pathfinder()
	var driver: AiDriver = AiDriver.new(balance, AiWeights.load_from())
	if session == null or finder == null or driver == null:
		return {"ok": false, "level_id": level_id, "seed": seed_value, "error": "session/pathfinder/driver init failed"}

	var grid: GridState = scenario.grid
	var initial_enemy_units: int = _enemy_unit_count(scenario)
	var env: Dictionary = _grid_environment(grid)
	var hvt_configs: Array[String] = _hvt_config_ids(scenario)
	var unit_counts: Dictionary = {}
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.ENEMY:
			unit_counts[unit.config_id] = int(unit_counts.get(unit.config_id, 0)) + 1
	var by_config: Dictionary = {}
	for cfg_id: Variant in unit_counts.keys():
		by_config[str(cfg_id)] = _new_stats(int(unit_counts[cfg_id]))
	var overall: Dictionary = _new_stats(initial_enemy_units)
	overall["consecutive_backtracks"] = 0
	overall["cross_round_backtracks"] = 0
	var last_moves: Dictionary = {}
	var visited_by_unit: Dictionary = {}
	var decision_lines: Array[String] = []
	var protection: Dictionary = {"available": not hvt_configs.is_empty(), "hvt_config_ids": hvt_configs, "hvt_present_decisions": 0, "ally_decisions_while_hvt": 0, "ally_near_hvt_count": 0, "ally_hvt_distance_sum": 0.0}
	if hvt_configs.is_empty():
		protection["reason"] = "no fragile_high_value tactical tags in current roster (placeholder until P1/P3)"
	var steps: int = 0
	var round_number: int = 0
	while not session.is_over() and steps < max_steps:
		steps += 1
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		round_number = session.round_number()
		var is_enemy: bool = actor.side == UnitState.Side.ENEMY
		var config_id: String = actor.config_id
		var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
		var ap_before: int = actor.get_ap()
		var nearest_enemy: int = _nearest_hostile_distance(actor, scenario)
		var decision: AiDecision = driver.submit_one(session, scenario, finder)
		var submitted: bool = driver.last_submitted
		var kind_name: String = AiDecision.kind_name(decision.kind)
		decision_lines.append("%d|%d|%s|%s|%d|%s|%s|%s|%.3f|%s|%s" % [
			round_number, actor.unit_id, config_id, kind_name, decision.target_unit_id,
			str(decision.dest_cell), str(decision.skill_id), str(submitted), decision.score,
			decision.reason, "E" if is_enemy else "P"])
		if is_enemy:
			var raw_stats: Variant = by_config.get(config_id, null)
			var stats: Dictionary
			if raw_stats is Dictionary:
				stats = raw_stats as Dictionary
			else:
				stats = _new_stats(1)
				by_config[config_id] = stats
			_record_enemy_decision(scenario, session, actor, actor_cell, ap_before, round_number,
				decision, submitted, nearest_enemy, stats, overall, last_moves, visited_by_unit,
				hvt_configs, protection, grid)
		if decision.kind == AiDecision.Kind.END_TURN or not submitted:
			session.end_turn()
	var over: bool = session.is_over()
	var final_parts: Array[String] = []
	for unit: UnitState in scenario.units:
		final_parts.append("%d:%d:%d:%.2f:%d:%s:%s" % [unit.unit_id, unit.side, unit.get_hp(),
			unit.get_shield(), unit.get_ap(), str(grid.get_cell_of(unit.unit_id)),
			str(unit.is_gone())])
	var final_digest: String = MetricsClass.decision_digest(final_parts)
	var ok: bool = over and steps < max_steps
	var error: String = ""
	if not over:
		error = "battle did not finish within max_steps=%d (rounds=%d)" % [max_steps, round_number]
	elif steps >= max_steps:
		error = "max_steps reached (steps=%d)" % steps
	_finalize_stats(overall)
	for cfg_key: Variant in by_config.keys():
		_finalize_stats(by_config[cfg_key] as Dictionary)
	by_config = _sorted_dict(by_config)
	if int(protection.get("ally_decisions_while_hvt", 0)) > 0:
		protection["ally_near_hvt_ratio"] = MetricsClass.round3(float(protection.get("ally_near_hvt_count", 0)) / float(protection.get("ally_decisions_while_hvt", 1)))
		protection["ally_avg_distance_to_hvt"] = MetricsClass.round3(float(protection.get("ally_hvt_distance_sum", 0.0)) / float(protection.get("ally_decisions_while_hvt", 1)))
	else:
		protection["ally_near_hvt_ratio"] = 0.0
		protection["ally_avg_distance_to_hvt"] = 0.0
	protection.erase("ally_hvt_distance_sum")
	return {
		"ok": ok,
		"error": error,
		"level_id": level_id,
		"seed": seed_value,
		"steps": steps,
		"over": over,
		"rounds": round_number,
		"enemy_units": initial_enemy_units,
		"enemy_survivors": _enemy_unit_count(scenario),
		"enemy_decisions": int(overall.get("decisions", 0)),
		"decision_digest": MetricsClass.decision_digest(decision_lines),
		"final_digest": final_digest,
		"environment": env,
		"metrics": overall,
		"by_config": by_config,
		"protection": protection,
	}


func _record_enemy_decision(scenario: BattleScenario, session: BattleSession, actor: UnitState,
		actor_cell: Vector2i, ap_before: int, round_number: int, decision: AiDecision,
		submitted: bool, nearest_enemy: int, stats: Dictionary, overall: Dictionary,
		last_moves: Dictionary, visited_by_unit: Dictionary, hvt_configs: Array[String],
		protection: Dictionary, grid: GridState) -> void:
	var kind: int = decision.kind
	_bump(stats, "decisions")
	_bump(overall, "decisions")
	if nearest_enemy >= 0:
		_bump_float(stats, "nearest_sum", float(nearest_enemy))
		_bump(stats, "nearest_count")
		_bump_float(overall, "nearest_sum", float(nearest_enemy))
		_bump(overall, "nearest_count")
	if kind == AiDecision.Kind.ATTACK:
		_bump(stats, "attacks"); _bump(overall, "attacks")
	elif kind == AiDecision.Kind.COMBO:
		_bump(stats, "combos"); _bump(overall, "combos")
	elif kind == AiDecision.Kind.RELOAD:
		_bump(stats, "reloads"); _bump(overall, "reloads")
	elif kind == AiDecision.Kind.OVERWATCH:
		_bump(stats, "overwatch"); _bump(overall, "overwatch")
	elif kind == AiDecision.Kind.HEAL:
		_bump(stats, "heals"); _bump(overall, "heals")
	elif kind == AiDecision.Kind.OPEN_DOOR:
		_bump(stats, "open_doors"); _bump(overall, "open_doors")
	elif kind == AiDecision.Kind.END_TURN:
		_bump(stats, "end_turns"); _bump(overall, "end_turns")
		var cls: Dictionary = MetricsClass.classify_end_turn(ap_before, decision.reason)
		if bool(cls.get("ap_positive_end_turn", false)):
			_bump(stats, "end_turns_with_ap"); _bump(overall, "end_turns_with_ap")
		if bool(cls.get("empty_reason", false)):
			_bump(stats, "end_turn_empty_reason"); _bump(overall, "end_turn_empty_reason")
		var reason_key: String = str(cls.get("reason_class", "other"))
		_bump_dict(stats, "end_turn_reasons", reason_key)
		_bump_dict(overall, "end_turn_reasons", reason_key)
	elif str(AiDecision.kind_name(kind)).begins_with("SKILL_"):
		_bump(stats, "skills"); _bump(overall, "skills")
		var skill_key: String = str(decision.skill_id) if not str(decision.skill_id).is_empty() else str(AiDecision.kind_name(kind))
		_bump_dict(stats, "skill_uses", skill_key)
		_bump_dict(overall, "skill_uses", skill_key)
	if kind != AiDecision.Kind.END_TURN and not submitted:
		_bump(stats, "rejected"); _bump(overall, "rejected")
	if kind == AiDecision.Kind.ATTACK or kind == AiDecision.Kind.COMBO or str(AiDecision.kind_name(kind)).begins_with("SKILL_"):
		if nearest_enemy >= 0:
			_bump_float(stats, "attack_skill_nearest_sum", float(nearest_enemy))
			_bump(stats, "attack_skill_nearest_count")
			_bump_float(overall, "attack_skill_nearest_sum", float(nearest_enemy))
			_bump(overall, "attack_skill_nearest_count")
	if kind == AiDecision.Kind.MOVE and submitted:
		var from_cell: Vector2i = actor_cell
		var to_cell: Vector2i = decision.dest_cell
		if to_cell.x < 0 or to_cell.y < 0:
			to_cell = grid.get_cell_of(actor.unit_id)
		if from_cell != to_cell and to_cell.x >= 0 and to_cell.y >= 0:
			_bump(stats, "moves"); _bump(overall, "moves")
			_bump(stats, "move_steps", decision.path.size())
			_bump(overall, "move_steps", decision.path.size())
			var visited: Dictionary = visited_by_unit.get(actor.unit_id, {}) as Dictionary
			if visited.has(to_cell):
				_bump(stats, "revisit_moves"); _bump(overall, "revisit_moves")
			else:
				visited[to_cell] = true
				visited_by_unit[actor.unit_id] = visited
			var last: Dictionary = last_moves.get(actor.unit_id, {}) as Dictionary
			if not last.is_empty():
				var prev_from: Vector2i = last.get("from", Vector2i(-1, -1)) as Vector2i
				var prev_to: Vector2i = last.get("to", Vector2i(-1, -1)) as Vector2i
				if MetricsClass.is_backtrack(prev_from, prev_to, from_cell, to_cell):
					_bump(overall, "consecutive_backtracks")
					if int(last.get("round", round_number)) != round_number:
						_bump(overall, "cross_round_backtracks")
			last_moves[actor.unit_id] = {"from": from_cell, "to": to_cell, "round": round_number}
			if MetricsClass.is_cover_adjacent(to_cell, Callable(grid, "cell_kind_at")):
				_bump(stats, "cover_moves"); _bump(overall, "cover_moves")
	if not hvt_configs.is_empty():
		var alive_hvt: Array[UnitState] = _alive_hvt_units(scenario, hvt_configs)
		if not alive_hvt.is_empty():
			_bump(protection, "hvt_present_decisions")
			var is_hvt: bool = hvt_configs.has(actor.config_id)
			if not is_hvt:
				_bump(protection, "ally_decisions_while_hvt")
				var dist: int = _nearest_unit_distance(actor_cell, alive_hvt, scenario)
				if dist >= 0:
					_bump_float(protection, "ally_hvt_distance_sum", float(dist))
					if dist <= 4:
						_bump(protection, "ally_near_hvt_count")


func _new_stats(unit_count: int) -> Dictionary:
	return {
		"unit_count": unit_count,
		"decisions": 0, "moves": 0, "move_steps": 0,
		"attacks": 0, "combos": 0, "skills": 0, "skill_uses": {},
		"reloads": 0, "overwatch": 0, "heals": 0, "open_doors": 0,
		"end_turns": 0, "end_turns_with_ap": 0, "end_turn_empty_reason": 0, "end_turn_reasons": {},
		"rejected": 0,
		"nearest_sum": 0.0, "nearest_count": 0,
		"attack_skill_nearest_sum": 0.0, "attack_skill_nearest_count": 0,
		"cover_moves": 0, "revisit_moves": 0,
		"avg_nearest_enemy_distance": 0.0, "avg_attack_skill_distance": 0.0,
		"cover_adjacent_ratio": 0.0, "revisit_ratio": 0.0,
	}


func _finalize_stats(stats: Dictionary) -> void:
	var moves: int = maxi(1, int(stats.get("moves", 0)))
	stats["avg_nearest_enemy_distance"] = MetricsClass.round3(float(stats.get("nearest_sum", 0.0)) / float(maxi(1, int(stats.get("nearest_count", 0)))))
	stats["avg_attack_skill_distance"] = MetricsClass.round3(float(stats.get("attack_skill_nearest_sum", 0.0)) / float(maxi(1, int(stats.get("attack_skill_nearest_count", 0)))))
	stats["cover_adjacent_ratio"] = MetricsClass.round3(float(stats.get("cover_moves", 0)) / float(moves))
	stats["revisit_ratio"] = MetricsClass.round3(float(stats.get("revisit_moves", 0)) / float(moves))
	stats["nearest_sum"] = MetricsClass.round3(float(stats.get("nearest_sum", 0.0)))
	stats["attack_skill_nearest_sum"] = MetricsClass.round3(float(stats.get("attack_skill_nearest_sum", 0.0)))
	stats["skill_uses"] = _sorted_dict(stats.get("skill_uses", {}) as Dictionary)
	stats["end_turn_reasons"] = _sorted_dict(stats.get("end_turn_reasons", {}) as Dictionary)


func _bump(stats: Dictionary, key: String, amount: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + amount


func _bump_float(stats: Dictionary, key: String, amount: float) -> void:
	stats[key] = float(stats.get(key, 0.0)) + amount


func _bump_dict(stats: Dictionary, key: String, item: String) -> void:
	var raw: Dictionary = stats.get(key, {}) as Dictionary
	raw[item] = int(raw.get(item, 0)) + 1
	stats[key] = raw


func _sorted_dict(raw: Dictionary) -> Dictionary:
	var keys: Array = raw.keys()
	keys.sort()
	var out: Dictionary = {}
	for key: Variant in keys:
		out[str(key)] = raw[key]
	return out


func _grid_environment(grid: GridState) -> Dictionary:
	var size: Vector2i = grid.get_grid_size()
	var cover_cells: int = 0
	var passable_cover: int = 0
	var impassable_cover: int = 0
	for x: int in size.x:
		for y: int in size.y:
			var kind: int = grid.cell_kind_at(Vector2i(x, y))
			if CellKindClass.is_cover(kind):
				cover_cells += 1
				if kind == CellKindClass.Type.PASSABLE_COVER:
					passable_cover += 1
				else:
					impassable_cover += 1
	return {"grid_size": [size.x, size.y], "cover_cells": cover_cells,
		"passable_cover_cells": passable_cover, "impassable_cover_cells": impassable_cover}


func _enemy_unit_count(scenario: BattleScenario) -> int:
	var count: int = 0
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_gone():
			count += 1
	return count


func _nearest_hostile_distance(actor: UnitState, scenario: BattleScenario) -> int:
	var actor_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id)
	if actor_cell.x < 0:
		return -1
	var best: int = -1
	for other: UnitState in scenario.units:
		if other.side == actor.side or not other.can_be_targeted():
			continue
		var cell: Vector2i = scenario.grid.get_cell_of(other.unit_id)
		if cell.x < 0:
			continue
		var dist: int = maxi(absi(cell.x - actor_cell.x), absi(cell.y - actor_cell.y))
		if best < 0 or dist < best:
			best = dist
	return best


func _nearest_unit_distance(origin: Vector2i, units: Array[UnitState], scenario: BattleScenario) -> int:
	var best: int = -1
	for unit: UnitState in units:
		var cell: Vector2i = scenario.grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var dist: int = maxi(absi(cell.x - origin.x), absi(cell.y - origin.y))
		if best < 0 or dist < best:
			best = dist
	return best


func _hvt_config_ids(scenario: BattleScenario) -> Array[String]:
	var found: Dictionary = {}
	for unit: UnitState in scenario.units:
		if unit.side != UnitState.Side.ENEMY or found.has(unit.config_id):
			continue
		var cfg_path: String = "res://data/units/%s.json" % unit.config_id
		if not FileAccess.file_exists(cfg_path):
			continue
		var cfg: Dictionary = ConfigLoader.read_json(cfg_path)
		var tactical: Variant = cfg.get("tactical", null)
		if not (tactical is Dictionary):
			continue
		var tags: Variant = (tactical as Dictionary).get("tags", [])
		if tags is Array and (tags as Array).has("fragile_high_value"):
			found[unit.config_id] = true
	var out: Array[String] = []
	for key: Variant in found.keys():
		out.append(str(key))
	out.sort()
	return out


func _alive_hvt_units(scenario: BattleScenario, hvt_configs: Array[String]) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for unit: UnitState in scenario.units:
		if unit.side != UnitState.Side.ENEMY or unit.is_gone() or unit.is_dead():
			continue
		if hvt_configs.has(unit.config_id):
			out.append(unit)
	return out


func _roster_data(level: Dictionary) -> Dictionary:
	var data: Dictionary = level.duplicate(true)
	var flat: Array = (data.get("units", []) as Array).duplicate(true)
	for wave: Variant in (data.get("waves", []) as Array):
		if wave is Dictionary:
			for unit: Variant in ((wave as Dictionary).get("units", []) as Array):
				flat.append(unit)
	data["units"] = flat
	data["waves"] = []
	data.erase("targets")
	data["script"] = {}
	return data


func _print_level_summary(level_id: String, r: Dictionary) -> void:
	if not bool(r.get("ok", false)):
		print("[AI-AUDIT] %s FAIL: %s" % [level_id, str(r.get("error", "unknown"))])
		return
	var m: Dictionary = r.get("metrics", {}) as Dictionary
	print("[AI-AUDIT] %s seed=%d steps=%d rounds=%d enemy_units=%d enemy_decisions=%d" % [
		level_id, int(r.get("seed", 0)), int(r.get("steps", 0)), int(r.get("rounds", 0)),
		int(r.get("enemy_units", 0)), int(r.get("enemy_decisions", 0))])
	print("  moves=%d steps=%d consecutive_backtracks=%d cross_round_backtracks=%d revisit_ratio=%.3f cover_ratio=%.3f" % [
		int(m.get("moves", 0)), int(m.get("move_steps", 0)), int(m.get("consecutive_backtracks", 0)),
		int(m.get("cross_round_backtracks", 0)), float(m.get("revisit_ratio", 0.0)),
		float(m.get("cover_adjacent_ratio", 0.0))])
	print("  end_turns=%d end_turns_with_ap=%d empty_reason=%d rejected=%d attacks=%d skills=%d overwatch=%d reloads=%d" % [
		int(m.get("end_turns", 0)), int(m.get("end_turns_with_ap", 0)), int(m.get("end_turn_empty_reason", 0)),
		int(m.get("rejected", 0)), int(m.get("attacks", 0)), int(m.get("skills", 0)),
		int(m.get("overwatch", 0)), int(m.get("reloads", 0))])
	print("  reproducible=%s decision_digest=%s" % [str(r.get("reproducible", false)), str(r.get("decision_digest", ""))])
