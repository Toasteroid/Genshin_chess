class_name BattleFxDirector
extends RefCounted
## 表现层：战斗里的**持续型特效**（飞行/起飞等）与技能一次性特效（从 BattleScene 拆出的模块 2）。
##
## 为什么单独一类：这些特效要「跟着人持续播放、逐帧跟位置、人没了要停」，属于有状态的表现层组件；
## 塞在场景里会和输入/存档/剧本混在一起（AGENTS §8.6）。
##
## 依赖方向：ui/battle（表现）→ core（UnitState/GridState/scenario 只读）。不改任何战斗状态。

## uid -> 循环特效节点（Node；飞行/起飞）
var loop_effects: Dictionary = {}
## "uid:effect_id" -> 状态常驻特效节点（例：护盾/护甲生效时的盾形 PNG）
var status_effects: Dictionary = {}
## uid -> 被嘲讽时持续循环的节点（数据：unit.taunt().label → skill_effects 的 persistent_taunt）
var taunt_effects: Dictionary = {}
## "uid:hediff_id" -> Hediff 持续期间挂在单位身上的循环特效（数据：skill_effects 条目的 hediff_persistent）
var hediff_effects: Dictionary = {}
## uid -> {node, expires_ms, skill_id}（大风车等「移动期间循环」的临时循环）
var travel_effects: Dictionary = {}

var _effect_layer: SkillEffectLayer = null
var _scenario: BattleScenario = null
var _grid: GridState = null
var _unit_views: BattleUnitViews = null
var _log_step: Callable = Callable()
var _warned: Dictionary = {}


func setup(effect_layer: SkillEffectLayer, scenario: BattleScenario, grid: GridState,
		unit_views: BattleUnitViews, log_step: Callable = Callable()) -> void:
	_effect_layer = effect_layer
	_scenario = scenario
	_grid = grid
	_unit_views = unit_views
	_log_step = log_step


## 装配顺序：unit_views 在场景后半段才建好，允许后绑定。
func bind_views(unit_views: BattleUnitViews) -> void:
	_unit_views = unit_views


## 入场被动特效（薇斯纳【起飞】）与状态常驻特效统一由 sync_* 维护。
func play_spawn_effects() -> void:
	sync_flying_effects()
	sync_status_effects()


## 飞行状态的特效必须「跟着人持续播放」，而不是放一次 0.75s 的帧动画。
## 数据来源：flying_on_spawn → vesna_takeoff；角色技能 effect=high_ground → 技能 id。
func flying_effect_id(unit: UnitState) -> String:
	if unit == null:
		return ""
	if unit.has_passive("flying_on_spawn"):
		return "vesna_takeoff"
	if _scenario != null:
		for skill: CharacterSkill in _scenario.character_skills_of(unit.unit_id):
			if skill.flying_effect or skill.effect == "high_ground":
				return str(skill.id)
	return ""


func sync_flying_effects() -> void:
	if _effect_layer == null or _scenario == null or _grid == null:
		return
	var alive: Dictionary = {}
	for unit: UnitState in _scenario.units:
		if unit == null or not unit.is_flying() or not _grid.has_unit(unit.unit_id):
			continue
		var effect_id: String = flying_effect_id(unit)
		if effect_id.is_empty():
			continue
		var cell: Vector2i = _grid.get_cell_of(unit.unit_id)
		var node: Node = loop_effects.get(unit.unit_id, null)
		if node == null or not is_instance_valid(node):
			node = _effect_layer.play_loop(effect_id, cell)
			if node != null:
				node.set_meta("fx_effect", effect_id)
				node.set_meta("fx_kind", "flying")
				loop_effects[unit.unit_id] = node
		if node != null and is_instance_valid(node):
			# 用视图当前动画位置，不能直接用逻辑格中心：否则走位补间时
			# 特效会先跳到目的地，看起来「特效先动、人后动」。
			var visual: Vector2 = _unit_views.visual_position(unit.unit_id) \
				if _unit_views != null else BoardInteraction.cell_center(cell)
			node.global_position = visual
			alive[unit.unit_id] = node
	for unit_id: int in loop_effects.keys():
		if not alive.has(unit_id):
			_effect_layer.stop_loop(loop_effects[unit_id])
			loop_effects.erase(unit_id)


## 技能施放的表现入口（只做播特效，不改战斗状态）。
## 飞行类技能由 sync_flying_effects 维持循环，不再播一次性闪帧。
## effect 配置字段：loop_only（交给 sync_flying）、skip_cast（交给事件规则）、
## travel_loop（移动期间循环，actor_id 提供跟随对象）。
func play_skill_effect(skill_id: String, cell: Vector2i, direction: Vector2i = Vector2i.ZERO,
		actor_id: int = -1) -> void:
	if skill_id == "alyosha_high_ground" or skill_id == "vesna_takeoff":
		return
	if _effect_layer == null:
		return
	var effect: Dictionary = _effect_layer.effect_of(skill_id)
	if bool(effect.get("loop_only", false)) or bool(effect.get("skip_cast", false)):
		return
	if bool(effect.get("travel_loop", false)) and actor_id >= 0:
		_start_travel_loop(skill_id, actor_id, effect)
		return
	_effect_layer.play(skill_id, cell, direction)
	# 表现层断言用：玩家真的在哪一格看到了这个技能特效
	if _log_step.is_valid():
		_log_step.call("skill_fx:%s@%s" % [skill_id, str(cell)])


# ---------------------------------------------------------------- 状态/嘲讽/移动循环（每帧 sync）

func _visual_pos(unit_id: int, fallback_cell: Vector2i) -> Vector2:
	if _unit_views != null:
		return _unit_views.visual_position(unit_id)
	return BoardInteraction.cell_center(fallback_cell)


## 持续状态特效：
##  - 被嘲讽单位：unit.taunt().label 对应 effect.persistent_taunt → play_loop，嘲讽解除（下一个回合
##    开始 TauntMoveAction 清掉）后清掉；
##  - 护盾/护甲：单位技能对应的 effect.persistent_condition == "shield_or_armor" →
##    spawn_persistent，条件不成立（两者都 0）即清掉；
##  - 移动循环（travel_effects）：跟随视图位置，到期或 stop_travel_loop 时清理。
func sync_status_effects() -> void:
	if _effect_layer == null or _scenario == null or _grid == null:
		return
	var alive_taunt: Dictionary = {}
	for unit: UnitState in _scenario.units:
		if unit == null or not unit.is_active() or not unit.has_taunt():
			continue
		var label: String = str(unit.taunt().get("label", ""))
		if label.is_empty():
			continue
		var effect: Dictionary = _effect_layer.effect_of(label)
		if effect.is_empty() or not bool(effect.get("persistent_taunt", false)):
			continue
		var cell: Vector2i = _grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var node: Node = taunt_effects.get(unit.unit_id, null)
		if node == null or not is_instance_valid(node):
			node = _effect_layer.play_loop(label, cell)
			if node != null:
				node.set_meta("fx_effect", label)
				node.set_meta("fx_kind", "taunt")
				taunt_effects[unit.unit_id] = node
		if node != null and is_instance_valid(node):
			node.global_position = _visual_pos(unit.unit_id, cell)
			alive_taunt[unit.unit_id] = node
	for uid: int in taunt_effects.keys():
		if not alive_taunt.has(uid):
			_effect_layer.stop_loop(taunt_effects[uid])
			taunt_effects.erase(uid)

	var alive_status: Dictionary = {}
	for unit: UnitState in _scenario.units:
		if unit == null or not unit.is_active():
			continue
		for skill: CharacterSkill in _scenario.character_skills_of(unit.unit_id):
			var eid: String = str(skill.id)
			var effect: Dictionary = _effect_layer.effect_of(eid)
			if effect.is_empty() or str(effect.get("persistent_condition", "")) != "shield_or_armor":
				continue
			var has_guard: bool = unit.get_shield() > 0.0 \
					or unit.attributes.get_final(AttributeSet.ARMOR) > 0.0
			if not has_guard:
				continue
			var cell: Vector2i = _grid.get_cell_of(unit.unit_id)
			if cell.x < 0:
				continue
			var key: String = "%d:%s" % [unit.unit_id, eid]
			var node: Node = status_effects.get(key, null)
			if node == null or not is_instance_valid(node):
				node = _effect_layer.spawn_persistent(eid, _visual_pos(unit.unit_id, cell))
				if node != null:
					node.set_meta("fx_effect", eid)
					node.set_meta("fx_kind", "status")
					status_effects[key] = node
			if node != null and is_instance_valid(node):
				node.global_position = _visual_pos(unit.unit_id, cell)
				alive_status[key] = node
	for key: String in status_effects.keys():
		if not alive_status.has(key):
			_effect_layer.stop_loop(status_effects[key])
			status_effects.erase(key)

	# Hediff 持续状态特效（中毒·III / 燃烧·III / 旧燃烧）：Hediff 存在期间循环播放并跟随小人，
	# 移除后（到期 / 蹲伏 / 同族被新 Hediff 顶掉）在下一次 sync 自动收掉。数据在 skill_effects.json。
	var alive_hediff: Dictionary = {}
	for unit: UnitState in _scenario.units:
		if unit == null or not unit.is_active():
			continue
		var cell: Vector2i = _grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		for raw_hediff: Variant in unit.get_hediffs():
			var hediff: HediffInstance = raw_hediff as HediffInstance
			if hediff == null or hediff.definition == null:
				continue
			var hid: String = str(hediff.definition.id)
			var effect: Dictionary = _effect_layer.effect_of(hid)
			if effect.is_empty() or not bool(effect.get("hediff_persistent", false)):
				continue
			var key: String = "%d:%s" % [unit.unit_id, hid]
			var node: Node = hediff_effects.get(key, null)
			if node == null or not is_instance_valid(node):
				node = _effect_layer.spawn_persistent(hid, _visual_pos(unit.unit_id, cell))
				if node != null:
					node.set_meta("fx_effect", hid)
					node.set_meta("fx_kind", "hediff")
					hediff_effects[key] = node
			if node != null and is_instance_valid(node):
				node.global_position = _visual_pos(unit.unit_id, cell)
				alive_hediff[key] = node
	for key: String in hediff_effects.keys():
		if not alive_hediff.has(key):
			_effect_layer.stop_loop(hediff_effects[key])
			hediff_effects.erase(key)

	var now: int = Time.get_ticks_msec()
	for uid: int in travel_effects.keys():
		var entry: Dictionary = travel_effects[uid] as Dictionary
		var node: Node = entry.get("node", null)
		if node == null or not is_instance_valid(node) or now >= int(entry.get("expires_ms", 0)):
			if node != null and is_instance_valid(node):
				_effect_layer.stop_loop(node)
			travel_effects.erase(uid)
			continue
		var cell: Vector2i = _grid.get_cell_of(uid)
		if cell.x >= 0:
			node.global_position = _visual_pos(uid, cell)


func _start_travel_loop(skill_id: String, unit_id: int, effect: Dictionary) -> void:
	if _effect_layer == null or _grid == null:
		return
	if travel_effects.has(unit_id):
		stop_travel_loop(unit_id)
	var cell: Vector2i = _grid.get_cell_of(unit_id)
	if cell.x < 0:
		return
	var node: Node = _effect_layer.play_loop(skill_id, cell)
	if node == null:
		_warn_once("travel:" + skill_id, "移动循环特效创建失败（%s）" % skill_id)
		return
	node.set_meta("fx_effect", skill_id)
	node.set_meta("fx_kind", "travel")
	node.global_position = _visual_pos(unit_id, cell)
	var ttl_ms: int = int(float(effect.get("travel_ttl", 1.2)) * 1000.0)
	travel_effects[unit_id] = {
		"node": node, "expires_ms": Time.get_ticks_msec() + ttl_ms, "skill_id": skill_id}
	if _log_step.is_valid():
		_log_step.call("skill_fx_loop:%s@u%d" % [skill_id, unit_id])


func stop_travel_loop(unit_id: int) -> void:
	if not travel_effects.has(unit_id):
		return
	var entry: Dictionary = travel_effects[unit_id] as Dictionary
	var node: Node = entry.get("node", null)
	if node != null and is_instance_valid(node):
		_effect_layer.stop_loop(node)
	travel_effects.erase(unit_id)
	if _log_step.is_valid():
		_log_step.call("skill_fx_loop_end:u%d" % unit_id)


# ---------------------------------------------------------------- 事件 → 特效规则（数据在 skill_effects.json）

## 表现层消费战斗事件（只读）：按 _event_rules 生成一次性/飞行/连接/区域特效。
func present_event(event: BattleEvent) -> void:
	if _effect_layer == null or event == null:
		return
	for raw_rule: Variant in _effect_layer.event_rules():
		if not (raw_rule is Dictionary):
			continue
		var rule: Dictionary = raw_rule as Dictionary
		if _rule_matches(rule, event):
			_apply_event_rule(rule, event)


func _rule_matches(rule: Dictionary, event: BattleEvent) -> bool:
	var kind: String = str(rule.get("kind", ""))
	if not kind.is_empty() and BattleEvent.kind_name(event.kind) != kind:
		return false
	if rule.has("text") and event.text != str(rule.get("text", "")):
		return false
	if rule.has("text_prefix") and not event.text.begins_with(str(rule.get("text_prefix", ""))):
		return false
	if rule.has("tag") and event.tag != str(rule.get("tag", "")):
		return false
	return true


func _apply_event_rule(rule: Dictionary, event: BattleEvent) -> void:
	var effect_id: String = str(rule.get("effect", ""))
	if effect_id.is_empty():
		return
	var primitive: String = str(rule.get("primitive", "play"))
	var at: String = str(rule.get("at", "other_unit"))
	match primitive:
		"area":
			var cells: Array = event.cells
			if cells.is_empty():
				_warn_once("area_empty:" + effect_id, "AREA_STRIKE 事件没有 cells（%s）" % effect_id)
				return
			var made: int = _effect_layer.play_area(effect_id, cells)
			if made <= 0:
				_warn_once("area_fail:" + effect_id, "区域爆炸特效没有创建（%s）" % effect_id)
				return
			_log_fx("fx_event:area:%s:%d" % [effect_id, made])
		"line_sweep":
			# 翔风剑：cells = 若干整行 + 整列 → 每行/每列一条直线灵剑（横：左→右；纵：上→下）
			var line_cells: Array = event.cells
			if line_cells.is_empty():
				_warn_once("lines_empty:" + effect_id, "AREA_STRIKE 事件没有 cells（%s）" % effect_id)
				return
			var made_lines: int = _effect_layer.play_lines(effect_id, line_cells)
			if made_lines <= 0:
				_warn_once("lines_fail:" + effect_id, "直线特效没有创建（%s）" % effect_id)
				return
			_log_fx("fx_event:line_sweep:%s:%d" % [effect_id, made_lines])
		"ray_sweep":
			# 偏差打击（bug 2）：cells = 一条从 Boss 向外排序的 45° 射线格 → 一枚剑气从 Boss 沿射线飞出
			var ray_cells: Array = event.cells
			if ray_cells.is_empty():
				_warn_once("rays_empty:" + effect_id, "AREA_STRIKE 事件没有 cells（%s）" % effect_id)
				return
			var ray_origin: Vector2i = _grid.get_cell_of(event.unit_id) if _grid != null else Vector2i(-1, -1)
			var made_rays: int = _effect_layer.play_rays(effect_id, ray_cells, ray_origin)
			if made_rays <= 0:
				_warn_once("rays_fail:" + effect_id, "射线特效没有创建（%s）" % effect_id)
				return
			_log_fx("fx_event:ray_sweep:%s:%d" % [effect_id, made_rays])
		"projectile":
			var ends: Array = _rule_ends(event, at)
			if ends.size() < 2:
				_warn_once("proj_cell:" + effect_id, "飞行物事件找不到起点/终点（%s）" % effect_id)
				return
			var shots: Array = _effect_layer.play_projectile(effect_id, ends[0], ends[1])
			if shots.is_empty():
				_warn_once("proj_fail:" + effect_id, "飞行物特效没有创建（%s）" % effect_id)
				return
			_log_fx("fx_event:projectile:%s:%d" % [effect_id, shots.size()])
		"link":
			var ends: Array = _rule_ends(event, at)
			if ends.size() < 2:
				_warn_once("link_cell:" + effect_id, "连接特效事件找不到起点/终点（%s）" % effect_id)
				return
			var link_node: Node2D = _effect_layer.play_link(effect_id, ends[0], ends[1])
			if link_node == null:
				_warn_once("link_fail:" + effect_id, "连接特效没有创建（%s）" % effect_id)
				return
			_log_fx("fx_event:link:%s" % effect_id)
		"play":
			var cell: Vector2i = _resolve_cell(event, at)
			if cell.x < 0:
				_warn_once("play_cell:" + effect_id, "事件找不到特效落点（%s）" % effect_id)
				return
			if _effect_layer.play(effect_id, cell, Vector2i.ZERO):
				_log_fx("fx_event:play:%s@%s" % [effect_id, str(cell)])
			else:
				_warn_once("play_fail:" + effect_id, "一次性特效播放失败（%s）" % effect_id)


func _resolve_cell(event: BattleEvent, at: String) -> Vector2i:
	if at == "event_cell":
		return _parse_cell_text(event.text)
	var unit_id: int = event.other_id if at == "other_unit" else event.unit_id
	if unit_id < 0 or _grid == null:
		return Vector2i(-1, -1)
	return _grid.get_cell_of(unit_id)


func _rule_ends(event: BattleEvent, at: String) -> Array:
	if _grid == null:
		return []
	var from_id: int = event.unit_id
	var to_id: int = event.other_id
	var from_cell: Vector2i = _grid.get_cell_of(from_id)
	var to_cell: Vector2i = _parse_cell_text(event.text) if at == "event_cell" else _grid.get_cell_of(to_id)
	if from_cell.x < 0 or to_cell.x < 0:
		return []
	return [BoardInteraction.cell_center(from_cell), BoardInteraction.cell_center(to_cell)]


func _parse_cell_text(text: String) -> Vector2i:
	var marker: int = text.find("@")
	if marker < 0:
		return Vector2i(-1, -1)
	var parts: PackedStringArray = text.substr(marker + 1).split(",")
	if parts.size() < 2:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[0]), int(parts[1]))


func _log_fx(step: String) -> void:
	if _log_step.is_valid():
		_log_step.call(step)


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("BattleFxDirector[%s]：%s" % [key, message])
