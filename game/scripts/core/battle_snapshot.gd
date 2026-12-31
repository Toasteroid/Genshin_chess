class_name BattleSnapshot
extends RefCounted
## 章节快照（失败重试「当前章节」用）：单位状态/站位、靶子、波次状态。
## 只做纯数据抓取/回填；场景负责时机（章节开始抓、失败后重载并回填）。


static func capture(scenario, grid, director, spawner, chapter_id: String, session = null) -> Dictionary:
	var units: Array = []
	for unit: UnitState in scenario.units:
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		# 被抱着的单位没有棋盘格（玩法模式下他离开棋盘）：用「被抱起前那格」占位。
		# 回填时按 state 里的 carried_by 跳过 placement —— 否则读档后怀里的人会凭空消失。
		if cell.x < 0 and unit.is_carried():
			cell = unit.carried_from_cell()
		# 还没站上棋盘的（演出中/待入场）不进快照：读档时按 (-1,-1) 回填会报「站位非法」
		if cell.x < 0 or cell.y < 0:
			continue
		units.append({
			"unit_id": unit.unit_id,
			"config": unit.config_id,
			"side": unit.side,
			"state": unit.to_dict(),
			"cell": [cell.x, cell.y],
		})
	var targets: Dictionary = {}
	if scenario.targets != null:
		targets = scenario.targets.to_snapshot()
	var ai_snapshot: Dictionary = {}
	if scenario != null and scenario.get("ai_state") != null:
		ai_snapshot = scenario.ai_state.to_dict()
	return {
		"chapter": chapter_id,
		"units": units,
		"targets": targets,
		"waves": {
			"director": director.to_snapshot() if director != null else {},
			"spawner": spawner.to_snapshot() if spawner != null else {},
		},
		# 回合态（AP / 大回合数 / 行动轴）：make_session 会用 begin_round 重刷，
		# 所以回填要在 session 建好之后单独走 restore_turn_state
		"turn": session.to_turn_snapshot() if session != null and session.has_method("to_turn_snapshot") else {},
		# P1：AI 持久状态骨架（旧快照缺此字段 = 空状态，不报错）
		"ai_state": ai_snapshot,
	}


## 回填单位/站位/靶子/波次；返回错误列表（空 = 成功）。
## 调用时机：场景装配完 scenario + grid、make_session 之前（session 会按回填后的单位重建）。
static func apply(snapshot: Dictionary, scenario, grid, director, spawner, hediff_lookup: Callable) -> Array[String]:
	var errors: Array[String] = []
	if snapshot.is_empty():
		errors.append("快照为空")
		return errors
	var wanted: Dictionary = {}
	for entry: Dictionary in (snapshot.get("units", []) as Array):
		var unit_id: int = int(entry.get("unit_id", -1))
		var state: Dictionary = entry.get("state", {}) as Dictionary
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit == null:
			# 剧本 spawn 出来的单位（友军）在新场景里还没入场：按 config 重新装配
			var config_id: String = str(entry.get("config", ""))
			if config_id.is_empty():
				errors.append("快照单位 %d 在关卡里不存在且没有 config" % unit_id)
				continue
			var cell_raw_spawn: Array = entry.get("cell", []) as Array
			var spawn_cell: Vector2i = Vector2i(int(cell_raw_spawn[0]), int(cell_raw_spawn[1]))
			var side_name: String = "PLAYER" if int(entry.get("side", 0)) == UnitState.Side.PLAYER else "ENEMY"
			unit = scenario.spawn_unit({
				"unit_id": unit_id,
				"config": config_id,
				"side": side_name,
				"main_weapon": str(state.get("main_weapon", "")),
				"side_weapon": str(state.get("side_weapon", "")),
				"cell": [spawn_cell.x, spawn_cell.y],
			}, spawn_cell)
			if unit == null:
				errors.append("快照单位 %d 重新装配失败（%s）：%s" % [unit_id, config_id, str(scenario.errors)])
				continue
		wanted[unit_id] = true
		# 2026-12-31 旧档修复：旧 winter_palace 快照把 main_weapon 存成空串，但重新装配已按配置回落到真实主武器；
		# 这里把空 id 同步成 scenario._main_weapons 的实际武器，避免单位自身状态与武器表不一致（INFO 面板显示空白）。
		var load_state: Dictionary = state
		var main_state: WeaponState = scenario.main_weapon_of(unit_id) if scenario != null and scenario.has_method("main_weapon_of") else null
		if main_state != null and main_state.definition != null and str(load_state.get("main_weapon", "")).strip_edges().is_empty():
			load_state = load_state.duplicate(true)
			load_state["main_weapon"] = str(main_state.definition.id)
		var side_state: WeaponState = scenario.side_weapon_of(unit_id) if scenario != null and scenario.has_method("side_weapon_of") else null
		if side_state != null and side_state.definition != null and str(load_state.get("side_weapon", "")).strip_edges().is_empty():
			if load_state == state:
				load_state = load_state.duplicate(true)
			load_state["side_weapon"] = str(side_state.definition.id)
		unit.load_from_dict(load_state, hediff_lookup)
		var cell_raw: Array = entry.get("cell", []) as Array
		var cell: Vector2i = Vector2i(int(cell_raw[0]), int(cell_raw[1]))
		grid.remove_unit(unit_id)
		# 被抱着的单位不占格：关系已经在 load_from_dict 里恢复，这里绝不能 place。
		if unit.is_carried():
			continue
		if not grid.place_unit(unit_id, cell):
			errors.append("快照单位 %d 站位非法 %s" % [unit_id, str(cell)])
	# 快照之后才刷出来的单位（例如下一波）不保留；scenario.units 是强类型数组，只能原地删
	var index: int = scenario.units.size() - 1
	while index >= 0:
		var unit: UnitState = scenario.units[index]
		if not wanted.has(unit.unit_id):
			# 走唯一回收入口：连同 scenario._by_id / 武器 / 配置等派生表一起清掉
			# （只删 units 数组会留下陈旧 id 记录 → 后续刷波「unit_id 重复」/ 固定 id 单位被旧记录冒名）
			if scenario.has_method("discard_unit"):
				scenario.discard_unit(unit.unit_id)
			else:
				grid.remove_unit(unit.unit_id)
				scenario.units.remove_at(index)
		index -= 1
	if scenario.targets != null:
		var target_snap: Variant = snapshot.get("targets", {})
		if target_snap is Dictionary and not (target_snap as Dictionary).is_empty():
			scenario.targets.restore_snapshot(target_snap as Dictionary)
	var waves: Dictionary = snapshot.get("waves", {}) as Dictionary
	if director != null and waves.has("director"):
		director.restore_snapshot(waves["director"] as Dictionary)
	if spawner != null and waves.has("spawner"):
		spawner.restore_snapshot(waves["spawner"] as Dictionary)
	if scenario != null and scenario.get("ai_state") != null:
		var raw_ai: Variant = snapshot.get("ai_state", null)
		if raw_ai is Dictionary and not (raw_ai as Dictionary).is_empty():
			if not scenario.ai_state.load_from_dict(raw_ai):
				errors.append("ai_state 恢复失败")
				scenario.ai_state.clear()
		elif raw_ai == null or (raw_ai is Dictionary and (raw_ai as Dictionary).is_empty()):
			scenario.ai_state.clear()
		else:
			errors.append("ai_state 格式非法")
			scenario.ai_state.clear()
		if scenario.has_method("sync_tactical_provenance"):
			scenario.sync_tactical_provenance()
	return errors


## make_session 之后回填「这一局进行到哪」：每个单位的 AP + 大回合数/行动轴。
## 为什么单独一步：session.make_session() 会 begin_round（重刷 AP、重建行动轴），
## 如果只走 apply()，读档回来所有人 AP 满格、行动轴从头开始 —— 玩家能白赚一次行动。
static func restore_turn_state(snapshot: Dictionary, scenario, session) -> Array[String]:
	var errors: Array[String] = []
	if snapshot.is_empty():
		return errors
	for entry: Dictionary in (snapshot.get("units", []) as Array):
		var unit_id: int = int(entry.get("unit_id", -1))
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit == null:
			continue
		var state: Dictionary = entry.get("state", {}) as Dictionary
		if state.has("ap"):
			unit.set_ap(int(state["ap"]))
		# 技能 CD 必须在 begin_round（会 tick 一次）之后补回原值：漏了这一步，
		# 每次读档 CD 都白减 1 轮（20 局随机对拍实验抓到的真 bug：5 -> 4）。
		if state.has("skill_cd"):
			unit.restore_skill_cds(state["skill_cd"] as Dictionary)
	var turn: Variant = snapshot.get("turn", {})
	if session != null and turn is Dictionary and not (turn as Dictionary).is_empty():
		session.restore_turn_snapshot(turn as Dictionary)
	return errors
