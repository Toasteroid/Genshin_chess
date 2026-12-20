class_name AiBrain
extends RefCounted
## 逻辑层：AI 决策入口 —— 自 v2 起**只是 TacticalAi 的门面**。
##
## 为什么保留这个类：
##   1. 既有调用方（AiDriver / 对拍工具 / 测试）都用这个签名，换实现不该改调用面。
##   2. v1 的「能打就打 → 换弹 → 走位 → 监视」优先级链已**整体删除**（用户 2026-12-05：
##      旧代码可以直接推翻重构），现在的目标函数在 TacticalPosition + data/ai/weights.json。
##
## 想改 AI 行为：改 weights.json 的权重；想加机制：改 TacticalAi / TacticalPosition。

static func decide(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	pathfinder: BattlePathfinder,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights,
	allies: Array = [],
	skills: Array = [],
	style_id: StringName = &"",
	danger: AiDangerMap = null,
	intent_mult: Dictionary = {},
	field: AiPathField = null,
	scenario: BattleScenario = null
) -> AiDecision:
	return TacticalAi.decide(actor, actor_cell, weapon, pathfinder, targets, grid,
		cell_kind_of, balance, weights, allies, skills, style_id, danger, intent_mult, field, scenario)


## 治疗类授予技能的查询（AiDriver 用它构造 HealAction）。
static func heal_skill_of(unit: UnitState) -> Dictionary:
	return AiSkillPicker.heal_skill_of(unit)
