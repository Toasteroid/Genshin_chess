class_name AiBrain
extends RefCounted
## 逻辑层：AI 决策入口 —— 自 v2 起**只是 TacticalAi 的门面**。
## P3：风格模块已退役，单位差异只由 tactical 数据 / 小队计划 / 角色 / 原语驱动。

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
	squad_plan: Dictionary = {},
	danger: AiDangerMap = null,
	intent_mult: Dictionary = {},
	field: AiPathField = null,
	scenario: BattleScenario = null
) -> AiDecision:
	return TacticalAi.decide(actor, actor_cell, weapon, pathfinder, targets, grid,
		cell_kind_of, balance, weights, allies, skills, squad_plan, danger, intent_mult, field, scenario)


## 治疗类授予技能的查询（AiDriver 用它构造 HealAction）。
static func heal_skill_of(unit: UnitState) -> Dictionary:
	return AiSkillPicker.heal_skill_of(unit)
