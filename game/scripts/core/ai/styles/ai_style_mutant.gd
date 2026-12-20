class_name AiStyleMutant
extends AiCombatStyle
## 异变者：普通远程 AI 的站位口径（保持步枪射程带）；特殊行为只在技能选择（龟裂皮肤/喀秋莎）。

const RangedStyle = preload("res://scripts/core/ai/styles/ai_style_ranged.gd")

static func id() -> StringName:
	return &"mutant"


static func matches(_actor: UnitState, _weapon: WeaponState) -> bool:
	return false


static func band_uses_los() -> bool:
	return true


static func band_value(cell: Vector2i, targets: Array, grid: GridState,
		weapon: WeaponState, weights: AiWeights, route_steps: int = 0) -> float:
	return RangedStyle.band_value(cell, targets, grid, weapon, weights, route_steps)


static func flee_when_revealed() -> bool:
	return false


static func move_reason() -> String:
	return "mutant_advance"


static func describe() -> String:
	return "mutant(远程射程带；喀秋莎另由 AI 技能策略处理)"
