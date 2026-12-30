extends RefCounted
## 核心层：通用战斗状态事务快照 / 回滚（悔棋、可逆行动等底层回滚）。
##
## 设计原则（用户 2026-12-21）：**不做"移动会触发什么"的清单**。
## 这里只按状态所有者聚合各份可变状态的快照，再按所有者入口整体回滚：
##   GridState（占用/地形/门/家具）、所有 UnitState（HP/护盾/AP/Hediff/状态/技能次数/CD/延迟状态等）、
##   武器实例（弹药/成长）、TargetState、BattleSession 运行态（尸体场/RNG/结束标志/待刷敌数/回合轴）
##   以及可选波次编码器（WaveDirector/WaveSpawner 自身快照）。
## 任何由移动或行动引起的状态变化都会随快照一起返还，不需要、也不允许再按触发源逐项补。
## 约束：保持场景内既有单位对象身份；快照之后新增的单位回滚时移出场景并在报告里列出 id，供表现层清理视图。

static func capture(scenario, session, wave_director = null, wave_spawner = null) -> Dictionary:
	var snap: Dictionary = {
		"grid": null,
		"units": [],
		"weapons": [],
		"targets": {},
		"session": {},
		"waves": {},
		"ai_state": {},
	}
	if scenario == null or session == null:
		return snap
	if scenario.grid != null:
		snap["grid"] = scenario.grid.duplicate_state()
	for raw_unit: Variant in scenario.units:
		var unit: UnitState = raw_unit as UnitState
		if unit == null:
			continue
		(snap["units"] as Array).append({"unit_id": unit.unit_id, "state": unit.to_dict()})
		var weapon_entry: Dictionary = {"unit_id": unit.unit_id, "main": {}, "side": {}}
		var main_weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)
		if main_weapon != null:
			weapon_entry["main"] = main_weapon.capture_state()
		var side_weapon: WeaponState = scenario.side_weapon_of(unit.unit_id)
		if side_weapon != null:
			weapon_entry["side"] = side_weapon.capture_state()
		(snap["weapons"] as Array).append(weapon_entry)
	if scenario.targets != null:
		snap["targets"] = scenario.targets.to_snapshot()
	snap["session"] = session.capture_runtime_snapshot()
	if wave_director != null and wave_director.has_method("to_snapshot"):
		(snap["waves"] as Dictionary)["director"] = wave_director.to_snapshot()
	if wave_spawner != null and wave_spawner.has_method("to_snapshot"):
		(snap["waves"] as Dictionary)["spawner"] = wave_spawner.to_snapshot()
	if scenario.get("ai_state") != null:
		snap["ai_state"] = scenario.ai_state.to_dict()
	return snap


## 整体回滚。返回 report：{errors: Array[String], removed_unit_ids: Array[int]}。
## 所有状态都只经各所有者已有入口写回（GridState.load_from_dict / UnitState.load_from_dict /
## WeaponState.restore_state / TargetState.restore_snapshot / BattleSession.restore_runtime_snapshot）。
static func restore(snapshot: Dictionary, scenario, session, pathfinder = null,
		wave_director = null, wave_spawner = null) -> Dictionary:
	var report: Dictionary = {"errors": [], "removed_unit_ids": []}
	if snapshot == null or snapshot.is_empty() or scenario == null or session == null:
		(report["errors"] as Array).append("empty_snapshot_or_context")
		return report
	var wanted: Dictionary = {}
	for raw_entry: Variant in (snapshot.get("units", []) as Array):
		var entry: Dictionary = raw_entry as Dictionary
		wanted[int(entry.get("unit_id", -1))] = true

	# 1) 快照之后新增的单位（如波次刷新/剧本生成）整体移出场景；表现层按 removed_unit_ids 清理视图。
	#    必须走「整条单位记录回收」：scenario.discard_unit 清掉 _by_id/武器表等 + session 的单位表/行动轴/反应源，
	#    否则下一波按 max_id+1 重新分配 id 时会撞上陈旧 _by_id → 报「unit_id 重复」永远刷不出来
	#    （用户 2026-12-31 bug 1），固定 id 的剧本单位也会被旧记录/旧视图冒名（bug 3）。
	var removed_ids: Array = report["removed_unit_ids"] as Array
	var index: int = scenario.units.size() - 1
	while index >= 0:
		var unit: UnitState = scenario.units[index] as UnitState
		if unit == null or not wanted.has(unit.unit_id):
			if unit != null:
				var removed_id: int = unit.unit_id
				removed_ids.append(removed_id)
				if session != null:
					if session.turn_manager != null:
						session.turn_manager.remove_unit(removed_id)
					session.units.erase(unit)
					if session.has_method("unregister_reactions_of"):
						session.unregister_reactions_of(removed_id)
				scenario.discard_unit(removed_id)
		index -= 1

	# 2) 网格整体恢复（占用/地形/门/家具）——由 GridState 所有者入口写回。
	var grid_snapshot: Variant = snapshot.get("grid", null)
	if scenario.grid != null and grid_snapshot is GridState:
		scenario.grid.load_from_dict((grid_snapshot as GridState).to_dict())

	# 3) 所有既有单位的状态（对象身份不变）。
	var lookup: Callable = Callable()
	var raw_lookup: Variant = scenario.get("hediff_lookup")
	if raw_lookup is Callable:
		lookup = raw_lookup as Callable
	for raw_entry: Variant in (snapshot.get("units", []) as Array):
		var entry: Dictionary = raw_entry as Dictionary
		var unit_id: int = int(entry.get("unit_id", -1))
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit == null:
			(report["errors"] as Array).append("missing_unit:%d" % unit_id)
			continue
		var state: Dictionary = entry.get("state", {}) as Dictionary
		if not unit.load_from_dict(state, lookup):
			(report["errors"] as Array).append("unit_restore_failed:%d" % unit_id)

	# 4) 武器实例状态（弹药/成长）。
	for raw_entry: Variant in (snapshot.get("weapons", []) as Array):
		var entry: Dictionary = raw_entry as Dictionary
		var unit_id: int = int(entry.get("unit_id", -1))
		var main_data: Dictionary = entry.get("main", {}) as Dictionary
		if not main_data.is_empty():
			var main_weapon: WeaponState = scenario.main_weapon_of(unit_id)
			if main_weapon != null:
				main_weapon.restore_state(main_data)
		var side_data: Dictionary = entry.get("side", {}) as Dictionary
		if not side_data.is_empty():
			var side_weapon: WeaponState = scenario.side_weapon_of(unit_id)
			if side_weapon != null:
				side_weapon.restore_state(side_data)

	# 5) 靶标状态。
	if scenario.targets != null and snapshot.get("targets", null) is Dictionary:
		scenario.targets.restore_snapshot(snapshot.get("targets", {}) as Dictionary)

	# 6) 会话运行态（尸体/RNG/结束标志/待刷敌数/回合轴）。
	if session.has_method("restore_runtime_snapshot"):
		session.restore_runtime_snapshot(snapshot.get("session", {}) as Dictionary)

	# 7) 波次编码器（若提供）。
	var waves: Dictionary = snapshot.get("waves", {}) as Dictionary
	if wave_director != null and wave_director.has_method("restore_snapshot") \
			and waves.get("director", null) is Dictionary:
		wave_director.restore_snapshot(waves["director"] as Dictionary)
	if wave_spawner != null and wave_spawner.has_method("restore_snapshot") \
			and waves.get("spawner", null) is Dictionary:
		wave_spawner.restore_snapshot(waves["spawner"] as Dictionary)

	# 8) P1：AI 持久状态骨架恢复（旧快照缺 ai_state = 空状态）。
	if scenario.get("ai_state") != null:
		var raw_ai: Variant = snapshot.get("ai_state", null)
		if raw_ai is Dictionary and not (raw_ai as Dictionary).is_empty():
			if not scenario.ai_state.load_from_dict(raw_ai):
				(report["errors"] as Array).append("ai_state_restore_failed")
				scenario.ai_state.clear()
		elif raw_ai == null or (raw_ai is Dictionary and (raw_ai as Dictionary).is_empty()):
			scenario.ai_state.clear()
		else:
			(report["errors"] as Array).append("ai_state_invalid")
			scenario.ai_state.clear()
		if scenario.has_method("sync_tactical_provenance"):
			scenario.sync_tactical_provenance()

	# 9) 寻路拓扑重建（GridState 已整体恢复）。
	if pathfinder != null and pathfinder.has_method("rebuild"):
		pathfinder.rebuild()
	return report
