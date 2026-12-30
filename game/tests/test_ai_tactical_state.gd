extends SceneTree
## P1 守卫：AiTacticalState 序列化/剪枝/签名 + 快照/事务/生命周期 + 旧快照空状态兼容。
const StateClass = preload("res://scripts/core/ai/ai_tactical_state.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const BattleTransactionClass = preload("res://scripts/core/battle_transaction.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== P1 状态层：AiTacticalState / Snapshot / Transaction / Lifecycle ===")
	_run()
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


func _run() -> void:
	_test_initial_and_roundtrip()
	_test_invalid_load_keeps_state()
	_test_prune()
	_test_signature()
	_test_snapshot_roundtrip()
	_test_transaction_roundtrip()
	_test_lifecycle()


func _test_initial_and_roundtrip() -> void:
	var st: AiTacticalState = StateClass.new()
	_check("初始状态 schema_version=1 且为空", st.schema_version == 1 and st.round == 0 and st.squads.is_empty() and st.units.is_empty() and st.tactical_provenance.is_empty())
	_check("set_tactical_provenance 接受合法来源", st.set_tactical_provenance(1, {"tags": "unit_json", "behaviors.self_preservation": "entry_override"}))
	_check("set_tactical_provenance 拒绝非法来源标签且不污染原值",
		not st.set_tactical_provenance(2, {"tags": "bogus"}) and st.tactical_provenance_of(2).is_empty())
	var prov: Dictionary = st.tactical_provenance_of(1)
	prov["tags"] = "system_default"
	_check("provenance getter 深拷贝隔离", str(st.tactical_provenance_of(1).get("tags", "")) == "unit_json")
	st.round = 4
	st.set_squad_plan(0, {"directive_id": "ESCORT", "roles": {"1": "protector", "2": "artillery"},
		"focus_target_id": 2, "protect_target_ids": [2, 1], "anchor_cells": {"1": [2, 2]}, "unknown_future": "keep"})
	st.set_unit_memory(1, {"role_id": "protector", "committed_cell": [2, 2], "hold_until_round": 4})
	var data: Dictionary = st.to_dict()
	_check("to_dict 含 schema_version/round/squads/units/tactical_provenance 且 unit 键字符串化",
		int(data.get("schema_version", 0)) == 1 and int(data.get("round", 0)) == 4
		and (data.get("units", {}) as Dictionary).has("1")
		and (data.get("tactical_provenance", {}) as Dictionary).has("1"))
	var json_text: String = JSON.stringify(data)
	var parsed: Variant = JSON.parse_string(json_text)
	var st2: AiTacticalState = StateClass.new()
	_check("to_dict→JSON→load_from_dict 往返成功", parsed is Dictionary and st2.load_from_dict(parsed))
	var roundtrip: Dictionary = st2.to_dict()
	_check("往返保留 round/units/来源/squads（含未知未来字段）",
		int(roundtrip.get("round", -1)) == 4
		and int(((roundtrip.get("units", {}) as Dictionary).get("1", {}) as Dictionary).get("hold_until_round", 0)) == 4
		and str((((roundtrip.get("tactical_provenance", {}) as Dictionary).get("1", {}) as Dictionary)).get("tags", "")) == "unit_json"
		and str((((roundtrip.get("squads", {}) as Dictionary).get("0", {}) as Dictionary)).get("directive_id", "")) == "ESCORT"
		and str((((roundtrip.get("squads", {}) as Dictionary).get("0", {}) as Dictionary)).get("unknown_future", "")) == "keep")
	_check("set_unit_memory getter 深拷贝隔离", _deep_mutate_copy(st) and str(st.unit_memory_of(1).get("role_id", "")) == "protector")


func _deep_mutate_copy(st: AiTacticalState) -> bool:
	var memory: Dictionary = st.unit_memory_of(1)
	memory["role_id"] = "mutated"
	return str(st.unit_memory_of(1).get("role_id", "")) == "protector"


func _test_invalid_load_keeps_state() -> void:
	var st: AiTacticalState = StateClass.new()
	st.round = 3
	st.set_unit_memory(1, {"role": "protector"})
	var before: Dictionary = st.to_dict()
	_check("load_from_dict 拒绝非对象", not st.load_from_dict([]))
	_check("load_from_dict 拒绝错误 schema_version", not st.load_from_dict({"schema_version": 2, "round": 0, "squads": {}, "units": {}, "tactical_provenance": {}}))
	_check("load_from_dict 拒绝非法字段类型", not st.load_from_dict({"schema_version": 1, "round": 0, "squads": [], "units": {}, "tactical_provenance": {}}))
	_check("load_from_dict 拒绝非法 provenance 来源标签", not st.load_from_dict({"schema_version": 1, "round": 0, "squads": {}, "units": {}, "tactical_provenance": {"1": {"tags": "nope"}}}))
	_check("load_from_dict 失败时保持原状态不变", st.to_dict() == before)


func _test_prune() -> void:
	var st: AiTacticalState = StateClass.new()
	st.set_unit_memory(1, {"x": 1})
	st.set_unit_memory(2, {"x": 2})
	st.set_unit_memory(99, {"x": 99})
	st.set_tactical_provenance(1, {"tags": "unit_json"})
	st.set_tactical_provenance(99, {"tags": "unit_json"})
	st.set_squad_plan(0, {"roles": {"1": "protector", "2": "artillery", "99": "flanker", "3": "anchor"},
		"anchor_cells": {"1": [1, 1], "2": [2, 2], "99": [9, 9]},
		"focus_target_id": 2, "protect_target_ids": [2, 1, 99], "keep_me": "yes"})
	st.prune([1, 3])
	_check("prune 清理 units/provenance 中离场单位", not st.units.has(2) and not st.units.has(99) and st.units.has(1) and not st.tactical_provenance.has(99))
	var plan: Dictionary = st.squad_plan_of(0)
	_check("prune 同步清理 squad roles/anchor_cells 的悬空引用",
		(plan.get("roles", {}) as Dictionary).size() == 2
		and (plan.get("roles", {}) as Dictionary).has("1")
		and (plan.get("roles", {}) as Dictionary).has("3")
		and not (plan.get("roles", {}) as Dictionary).has("2")
		and (plan.get("anchor_cells", {}) as Dictionary).size() == 1)
	_check("prune 清理 focus_target_id/protect_target_ids 并保留未知字段",
		int(plan.get("focus_target_id", 0)) == -1
		and plan.get("protect_target_ids", []) == [1]
		and str(plan.get("keep_me", "")) == "yes")
	# JSON 读回后 squad 引用键会是字符串，剪枝也必须兼容
	var st2: AiTacticalState = StateClass.new()
	st2.load_from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	st2.prune([1])
	var plan2: Dictionary = st2.squad_plan_of(0)
	_check("prune 兼容 JSON 字符串引用键", (plan2.get("roles", {}) as Dictionary).size() == 1 and (plan2.get("roles", {}) as Dictionary).has("1"))


func _test_signature() -> void:
	var a: String = AiTacticalState.build_sync_signature(3, 1, [5, 2, 9], [9, 2])
	var b: String = AiTacticalState.build_sync_signature(3, 1, [2, 9, 5, 2], [2, 9])
	var c: String = AiTacticalState.build_sync_signature(4, 1, [5, 2, 9], [9, 2])
	var d: String = AiTacticalState.build_sync_signature(3, 0, [5, 2, 9], [9, 2])
	var e: String = AiTacticalState.build_sync_signature(3, 1, [5, 2], [9, 2])
	_check("sync_signature 为 64 位十六进制", a.length() == 64)
	_check("sync_signature 与输入顺序/重复无关", a == b)
	_check("sync_signature 对 round/side/单位集合变化敏感", a != c and a != d and a != e)


func _test_snapshot_roundtrip() -> void:
	var scenario: BattleScenario = _make_scenario()
	_check("最小场景装配无错", scenario != null and not scenario.has_errors())
	scenario.ai_state.round = 2
	scenario.ai_state.set_squad_plan(0, {"directive_id": "ESCORT", "focus_target_id": 2, "roles": {"1": "protector"}})
	scenario.ai_state.set_unit_memory(1, {"role_id": "protector", "committed_cell": [2, 2]})
	var session: BattleSession = scenario.make_session()
	var snap: Dictionary = BattleSnapshot.capture(scenario, scenario.grid, null, null, "p1_state_test", session)
	_check("BattleSnapshot.capture 包含 ai_state", snap.get("ai_state", null) is Dictionary and not (snap["ai_state"] as Dictionary).is_empty())

	var hediffs: HediffRegistryClass = HediffRegistryClass.new()
	hediffs.load_all()
	var lookup: Callable = Callable(hediffs, "get_definition")
	var restored: BattleScenario = _make_scenario()
	var errors: Array[String] = BattleSnapshot.apply(snap, restored, restored.grid, null, null, lookup)
	_check("BattleSnapshot.apply 成功恢复（errors 为空）", errors.is_empty())
	_check("快照恢复 AI 状态骨架（round/squad/unit memory）",
		restored.ai_state.round == 2
		and str((restored.ai_state.squad_plan_of(0)).get("directive_id", "")) == "ESCORT"
		and int((restored.ai_state.squad_plan_of(0)).get("focus_target_id", -1)) == 2
		and str(restored.ai_state.unit_memory_of(1).get("role_id", "")) == "protector")
	_check("快照恢复 tactical_provenance 完整且与当前解析一致",
		not restored.ai_state.tactical_provenance_of(1).is_empty()
		and restored.ai_state.tactical_provenance_of(1) == restored.tactical_of(1).sources)

	# 旧快照：缺 ai_state 字段 = 空状态，不报错，来源从当前单位重建
	var old_snap: Dictionary = snap.duplicate(true)
	old_snap.erase("ai_state")
	var old_restored: BattleScenario = _make_scenario()
	var old_errors: Array[String] = BattleSnapshot.apply(old_snap, old_restored, old_restored.grid, null, null, lookup)
	_check("旧快照缺 ai_state：不报错并退化为空状态",
		old_errors.is_empty() and old_restored.ai_state.round == 0 and old_restored.ai_state.units.is_empty() and old_restored.ai_state.squads.is_empty())
	_check("旧快照读档后来源从当前单位重建", old_restored.ai_state.tactical_provenance_of(1) == old_restored.tactical_of(1).sources)

	# 非法 ai_state 类型必须报错并不残留状态
	var bad_snap: Dictionary = snap.duplicate(true)
	bad_snap["ai_state"] = "broken"
	var bad_restored: BattleScenario = _make_scenario()
	var bad_errors: Array[String] = BattleSnapshot.apply(bad_snap, bad_restored, bad_restored.grid, null, null, lookup)
	_check("非法 ai_state 类型：apply 报错并清空状态",
		not bad_errors.is_empty() and bad_errors.any(func(msg: String) -> bool: return msg.contains("ai_state"))
		and bad_restored.ai_state.round == 0 and bad_restored.ai_state.units.is_empty())


func _test_transaction_roundtrip() -> void:
	var scenario: BattleScenario = _make_scenario()
	var session: BattleSession = scenario.make_session()
	scenario.ai_state.round = 5
	scenario.ai_state.set_unit_memory(1, {"committed_target_id": 2, "hold_until_round": 5})
	scenario.ai_state.set_squad_plan(1, {"directive_id": "FOCUS", "protect_target_ids": [2]})
	var snap: Dictionary = BattleTransactionClass.capture(scenario, session)
	_check("BattleTransaction.capture 包含 ai_state", snap.get("ai_state", null) is Dictionary and not (snap["ai_state"] as Dictionary).is_empty())
	scenario.ai_state.round = 99
	scenario.ai_state.set_unit_memory(1, {"committed_target_id": 777})
	scenario.ai_state.set_squad_plan(1, {"directive_id": "RETREAT"})
	var report: Dictionary = BattleTransactionClass.restore(snap, scenario, session)
	var report_errors: Array = report.get("errors", []) as Array
	_check("BattleTransaction.restore 成功（errors 为空）", report_errors.is_empty())
	_check("事务回滚恢复 AI 状态骨架（round/unit/squad）",
		scenario.ai_state.round == 5
		and int(scenario.ai_state.unit_memory_of(1).get("committed_target_id", 0)) == 2
		and str(scenario.ai_state.squad_plan_of(1).get("directive_id", "")) == "FOCUS")
	_check("事务回滚后 provenance 与当前解析一致", scenario.ai_state.tactical_provenance_of(1) == scenario.tactical_of(1).sources)

	var old_tx: Dictionary = snap.duplicate(true)
	old_tx.erase("ai_state")
	scenario.ai_state.round = 88
	scenario.ai_state.set_unit_memory(1, {"committed_target_id": 888})
	var old_report: Dictionary = BattleTransactionClass.restore(old_tx, scenario, session)
	_check("旧事务快照缺 ai_state：不报错并清空状态、来源重建",
		(old_report.get("errors", []) as Array).is_empty()
		and scenario.ai_state.round == 0 and scenario.ai_state.units.is_empty()
		and scenario.ai_state.tactical_provenance_of(1) == scenario.tactical_of(1).sources)


func _test_lifecycle() -> void:
	var scenario: BattleScenario = _make_scenario()
	var spawned: UnitState = scenario.spawn_unit({"unit_id": 50, "side": "ENEMY", "config": "fatui_line_infantry"}, Vector2i(5, 5))
	_check("spawn_unit 成功且无新增 errors", spawned != null and scenario.errors.is_empty())
	_check("spawn_unit 写入 tactical_provenance",
		spawned != null and not scenario.ai_state.tactical_provenance_of(50).is_empty()
		and scenario.ai_state.tactical_provenance_of(50) == scenario.tactical_of(50).sources)
	scenario.ai_state.set_unit_memory(50, {"role": "vanguard"})
	_check("discard_unit 清理 provenance/unit memory", scenario.discard_unit(50)
		and scenario.ai_state.tactical_provenance_of(50).is_empty()
		and scenario.ai_state.unit_memory_of(50).is_empty())


func _make_scenario() -> BattleScenario:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return BattleScenario.from_dict({
		"id": "p1_ai_state_test", "grid_size": [12, 12], "seed": 7,
		"units": [
			{"unit_id": 1, "side": "ENEMY", "config": "fatui_line_infantry", "cell": [2, 2]},
			{"unit_id": 2, "side": "ENEMY", "config": "fatui_line_infantry", "cell": [3, 2]},
			{"unit_id": 3, "side": "PLAYER", "config": "fatui_line_infantry", "cell": [1, 1]},
		],
	}, balance, registry)
