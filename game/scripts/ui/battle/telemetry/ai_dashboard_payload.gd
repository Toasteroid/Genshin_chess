extends RefCounted
## P5+ 看板遥测：把 Godot 战斗/AI 决策转换成精简、只读、JSON 安全的快照与解释数据。
## 只读：不修改任何游戏状态、不触达网络（由 ai_dashboard_bridge 负责发送）。

const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")


static func _cell(cell: Vector2i) -> Variant:
	if cell.x < 0 or cell.y < 0:
		return null
	return [cell.x, cell.y]


static func _prop(obj: Variant, key: String) -> Variant:
	if obj == null or not (obj is Object):
		return null
	if not (obj as Object).get_property_list().any(func(p: Dictionary) -> bool: return str(p.get("name", "")) == key):
		return null
	return (obj as Object).get(key)


static func board_static(_scenario: Variant, grid: GridState) -> Dictionary:
	var size: Vector2i = grid.get_grid_size()
	var rows: Array = []
	for y: int in range(size.y):
		var row: String = ""
		for x: int in range(size.x):
			var k: int = grid.get_cell_kind(Vector2i(x, y))
			if k < 0 or k > 4:
				k = 0
			row += str(k)
		rows.append(row)
	var door_cells: Array[Vector2i] = grid.door_cells()
	door_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var doors: Array = []
	for cell: Vector2i in door_cells:
		doors.append({"cell": [cell.x, cell.y], "open": grid.is_door_open(cell)})
	var props: Array = []
	for y: int in range(size.y):
		for x: int in range(size.x):
			if grid.is_prop(Vector2i(x, y)):
				props.append([x, y])
	return {"width": size.x, "height": size.y, "rows": rows, "doors": doors, "props": props}


static func doors_snapshot(grid: GridState) -> Array:
	var door_cells: Array[Vector2i] = grid.door_cells()
	door_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var out: Array = []
	for cell: Vector2i in door_cells:
		out.append([cell.x, cell.y, 1 if grid.is_door_open(cell) else 0])
	return out


static func units_snapshot(scenario: BattleScenario, grid: GridState) -> Array:
	var out: Array = []
	if scenario == null or grid == null:
		return out
	for unit: UnitState in scenario.units:
		if unit == null:
			continue
		var status: String = "active"
		if unit.is_gone():
			status = "gone"
		elif unit.is_dead():
			status = "dead"
		elif unit.is_downed():
			status = "downed"
		elif unit.is_retreating():
			status = "retreating"
		if status == "gone":
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id) if grid.has_unit(unit.unit_id) else Vector2i(-1, -1)
		if cell.x < 0:
			continue
		out.append({
			"id": unit.unit_id,
			"config": str(unit.config_id),
			"name": str(scenario.name_of(unit.unit_id)),
			"side": "ENEMY" if unit.side == UnitState.Side.ENEMY else "PLAYER",
			"cell": [cell.x, cell.y],
			"hp": unit.get_hp(),
			"max_hp": unit.get_max_hp(),
			"status": status,
			"scripted_idle": unit.is_scripted_idle(),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("id", 0)) < int(b.get("id", 0)))
	return out


static func actor_summary(actor: UnitState, scenario: BattleScenario, grid: GridState) -> Dictionary:
	if actor == null:
		return {}
	var cell: Vector2i = grid.get_cell_of(actor.unit_id) if grid != null and grid.has_unit(actor.unit_id) else Vector2i(-1, -1)
	return {
		"id": actor.unit_id,
		"config": str(actor.config_id),
		"name": str(scenario.name_of(actor.unit_id)) if scenario != null else ("u%d" % actor.unit_id),
		"side": "ENEMY" if actor.side == UnitState.Side.ENEMY else "PLAYER",
		"cell": _cell(cell),
		"hp": actor.get_hp(),
		"max_hp": actor.get_max_hp(),
	}


static func overlay_from_decision(decision: AiDecision, actor_cell: Vector2i, grid: GridState) -> Dictionary:
	if decision == null:
		return {}
	var path_cells: Array = []
	if actor_cell.x >= 0:
		path_cells.append([actor_cell.x, actor_cell.y])
	for c: Vector2i in decision.path:
		path_cells.append([c.x, c.y])
	var dest: Variant = _cell(decision.dest_cell)
	if dest == null and not decision.path.is_empty():
		var last_cell: Vector2i = decision.path[decision.path.size() - 1]
		dest = [last_cell.x, last_cell.y]
	var target_ids: Array = []
	if decision.target_unit_id >= 0:
		target_ids.append(decision.target_unit_id)
	for tid: int in decision.skill_target_ids:
		if not target_ids.has(tid):
			target_ids.append(tid)
	var target_cells: Array = []
	for tid_v: Variant in target_ids:
		var tid: int = int(tid_v)
		if grid != null and grid.has_unit(tid):
			var c: Vector2i = grid.get_cell_of(tid)
			if c.x >= 0:
				target_cells.append([c.x, c.y])
	return {
		"actor_cell": _cell(actor_cell),
		"path": path_cells,
		"dest_cell": dest,
		"target_unit_ids": target_ids,
		"target_cells": target_cells,
		"centers": [],
		"radius": 0,
		"direction": [decision.direction.x, decision.direction.y],
		"skill_id": str(decision.skill_id),
		"kind": AiDecision.kind_name(decision.kind),
		"action_text": Explainer.action_text(decision),
	}


static func _action_kind(action_class: String, skill_id: String) -> String:
	match action_class:
		"move_action": return "MOVE"
		"attack_action": return "ATTACK"
		"heal_action": return "HEAL"
		"reload_action": return "RELOAD"
		"turn_end_action": return "END_TURN"
		"combo_shot_action": return "COMBO"
	if not skill_id.is_empty():
		return "SKILL"
	if action_class.is_empty():
		return "ACTION"
	if action_class.ends_with("_action"):
		return action_class.substr(0, action_class.length() - 7).to_upper()
	return action_class.to_upper()


static func _collect_target_ids(action: Variant, target_ids: Array) -> void:
	for key: String in ["target_unit_id", "target_id"]:
		var v: Variant = _prop(action, key)
		if typeof(v) == TYPE_INT and int(v) >= 0 and not target_ids.has(int(v)):
			target_ids.append(int(v))
	for key: String in ["target", "defender", "ally", "unit", "attacker"]:
		var u: Variant = _prop(action, key)
		if u is UnitState:
			var uid: int = (u as UnitState).unit_id
			if uid >= 0 and not target_ids.has(uid):
				target_ids.append(uid)
	for key: String in ["extra_targets", "targets", "skill_target_ids"]:
		var arr: Variant = _prop(action, key)
		if arr is Array:
			for item: Variant in (arr as Array):
				if item is UnitState:
					var uid2: int = (item as UnitState).unit_id
					if not target_ids.has(uid2):
						target_ids.append(uid2)
				elif typeof(item) == TYPE_INT and int(item) >= 0 and not target_ids.has(int(item)):
					target_ids.append(int(item))


static func action_telemetry(action: Variant, actor: UnitState, scenario: BattleScenario,
		grid: GridState, synthetic: String = "") -> Dictionary:
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id) if (actor != null and grid != null and grid.has_unit(actor.unit_id)) else Vector2i(-1, -1)
	var kind: String = ""
	var action_class: String = ""
	var label: String = ""
	var skill_id: String = ""
	var skill_label: String = ""
	var path: Array = []
	var centers: Array = []
	var radius: int = 0
	var direction: Variant = null
	var target_ids: Array = []
	if action != null:
		var script: Script = action.get_script() as Script
		if script != null:
			action_class = script.resource_path.get_file().get_basename()
		skill_id = str(action.skill_id)
		kind = _action_kind(action_class, skill_id)
		label = str(action.label())
		var raw_skill_label: Variant = _prop(action, "skill_label")
		if raw_skill_label != null:
			skill_label = str(raw_skill_label)
		if skill_label.is_empty() and not skill_id.is_empty() and scenario != null and actor != null and scenario.has_method("character_skills_of"):
			for raw_skill: Variant in scenario.character_skills_of(actor.unit_id):
				var cs: CharacterSkill = raw_skill as CharacterSkill
				if cs != null and str(cs.id) == skill_id:
					skill_label = cs.display_name
					break
		var raw_path: Variant = _prop(action, "path")
		if raw_path is Array:
			for item: Variant in (raw_path as Array):
				if item is Vector2i and (item as Vector2i).x >= 0:
					path.append(item)
		var raw_centers: Variant = _prop(action, "centers")
		if raw_centers is Array:
			for item2: Variant in (raw_centers as Array):
				if item2 is Vector2i and (item2 as Vector2i).x >= 0:
					centers.append(item2)
		var raw_center: Variant = _prop(action, "center")
		if raw_center is Vector2i and (raw_center as Vector2i).x >= 0 and not centers.has(raw_center):
			centers.append(raw_center)
		var raw_radius: Variant = _prop(action, "radius")
		if typeof(raw_radius) == TYPE_INT or typeof(raw_radius) == TYPE_FLOAT:
			radius = int(raw_radius)
		var raw_dir: Variant = _prop(action, "direction")
		if raw_dir is Vector2i:
			direction = [(raw_dir as Vector2i).x, (raw_dir as Vector2i).y]
		_collect_target_ids(action, target_ids)
	elif synthetic == "END_TURN":
		kind = "END_TURN"
		action_class = "synthetic_end_turn"
		label = "结束回合"
	else:
		kind = synthetic if not synthetic.is_empty() else "UNKNOWN"
		label = kind
	var target_cells: Array = []
	for tid_v: Variant in target_ids:
		var tid: int = int(tid_v)
		if grid != null and grid.has_unit(tid):
			var tc: Vector2i = grid.get_cell_of(tid)
			if tc.x >= 0:
				target_cells.append([tc.x, tc.y])
	var path_cells: Array = []
	if actor_cell.x >= 0:
		path_cells.append([actor_cell.x, actor_cell.y])
	for c: Vector2i in path:
		path_cells.append([c.x, c.y])
	var dest: Variant = null
	if not path.is_empty():
		var last_cell: Vector2i = path[path.size() - 1]
		dest = [last_cell.x, last_cell.y]
	elif not centers.is_empty():
		var cc: Vector2i = centers[0]
		dest = [cc.x, cc.y]
	var centers_cells: Array = []
	for c2: Vector2i in centers:
		centers_cells.append([c2.x, c2.y])
	var overlay: Dictionary = {
		"actor_cell": _cell(actor_cell),
		"path": path_cells,
		"dest_cell": dest,
		"target_unit_ids": target_ids.duplicate(),
		"target_cells": target_cells.duplicate(),
		"centers": centers_cells,
		"radius": radius,
		"direction": direction,
		"skill_id": skill_id,
		"kind": kind,
		"action_text": label,
	}
	var summary: Dictionary = {
		"kind": kind,
		"action_class": action_class,
		"label": label,
		"skill_id": skill_id,
		"skill_label": skill_label,
		"target_unit_ids": target_ids.duplicate(),
		"target_cells": target_cells.duplicate(),
		"dest_cell": dest,
		"path": path_cells.duplicate(),
		"centers": centers_cells.duplicate(),
		"radius": radius,
		"direction": direction,
	}
	return {"action": summary, "overlay": overlay}


static func decision_telemetry(decision: AiDecision, actor: UnitState = null, scenario: BattleScenario = null) -> Dictionary:
	return Explainer.telemetry_decision(decision, actor, scenario)
