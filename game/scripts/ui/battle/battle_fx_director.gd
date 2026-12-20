class_name BattleFxDirector
extends RefCounted
## 表现层：战斗里的**持续型特效**（飞行/起飞等）与技能一次性特效（从 BattleScene 拆出的模块 2）。
##
## 为什么单独一类：这些特效要「跟着人持续播放、逐帧跟位置、人没了要停」，属于有状态的表现层组件；
## 塞在场景里会和输入/存档/剧本混在一起（AGENTS §8.6）。
##
## 依赖方向：ui/battle（表现）→ core（UnitState/GridState/scenario 只读）。不改任何战斗状态。

## uid -> 循环特效节点（Node）
var loop_effects: Dictionary = {}

var _effect_layer: SkillEffectLayer = null
var _scenario: BattleScenario = null
var _grid: GridState = null
var _unit_views: BattleUnitViews = null
var _log_step: Callable = Callable()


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


## 入场被动特效（薇斯纳【起飞】）：持续循环特效统一由 sync_flying_effects 维护。
func play_spawn_effects() -> void:
	sync_flying_effects()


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
func play_skill_effect(skill_id: String, cell: Vector2i, direction: Vector2i = Vector2i.ZERO) -> void:
	if skill_id == "alyosha_high_ground" or skill_id == "vesna_takeoff":
		return
	if _effect_layer != null:
		_effect_layer.play(skill_id, cell, direction)
	# 表现层断言用：玩家真的在哪一格看到了这个技能特效
	if _log_step.is_valid():
		_log_step.call("skill_fx:%s@%s" % [skill_id, str(cell)])
