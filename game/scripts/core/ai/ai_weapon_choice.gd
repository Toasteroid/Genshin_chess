class_name AiWeaponChoice
extends RefCounted
## P2.1：主/副武器数据化选择（替代 AiDriver 中 charge_pull>=0.65 的近战副武器特例）。
##
## 评分口径：
##   总分 = 当前格对该武器的最高期望收益（AiTargetScorer / AttackResolver.preview_volley 口径）
##        + （若该武器是近战）tactical.behaviors.melee_bias × weights.melee_bias_bonus
## 并列/非法一律确定性回落：主武器优先；主武器缺失用副武器；都缺失返回 null。
## 只读，不修改任何状态；不按单位 id / 关卡写字面量。

const DEFAULT_MELEE_BIAS_BONUS: float = 18.0


static func choose(scenario: BattleScenario, actor: UnitState, actor_cell: Vector2i,
		targets: Array, grid: GridState, cell_kind_of: Callable, balance: CombatBalance,
		weights: AiWeights, tactical: Dictionary = {}) -> WeaponState:
	var detail: Dictionary = choose_detail(scenario, actor, actor_cell, targets, grid,
		cell_kind_of, balance, weights, tactical)
	return detail.get("weapon", null) as WeaponState


static func choose_detail(scenario: BattleScenario, actor: UnitState, actor_cell: Vector2i,
		targets: Array, grid: GridState, cell_kind_of: Callable, balance: CombatBalance,
		weights: AiWeights, tactical: Dictionary = {}) -> Dictionary:
	if scenario == null or actor == null or grid == null:
		return {"weapon": null, "score": -INF, "breakdown": {}, "error": "invalid_context",
			"main": null, "side": null}
	var main_weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var side_weapon: WeaponState = scenario.side_weapon_of(actor.unit_id)
	var main_score: float = -INF
	var side_score: float = -INF
	var main_breakdown: Dictionary = {}
	var side_breakdown: Dictionary = {}
	if main_weapon != null:
		main_breakdown = score_of(main_weapon, actor, actor_cell, targets, grid, cell_kind_of,
			balance, weights, tactical)
		main_score = float(main_breakdown.get("score", -INF))
	if side_weapon != null and side_weapon != main_weapon:
		side_breakdown = score_of(side_weapon, actor, actor_cell, targets, grid, cell_kind_of,
			balance, weights, tactical)
		side_score = float(side_breakdown.get("score", -INF))
	var chosen: WeaponState = main_weapon
	var chosen_score: float = main_score
	var chosen_breakdown: Dictionary = main_breakdown
	# 并列优先主武器；副武器只有在严格更高时才替换。
	if (main_weapon == null or side_score > main_score + 0.000001) and side_weapon != null:
		chosen = side_weapon
		chosen_score = side_score
		chosen_breakdown = side_breakdown
	if chosen == null:
		return {"weapon": null, "score": -INF, "breakdown": {}, "error": "no_weapon",
			"main": main_weapon, "side": side_weapon}
	return {
		"weapon": chosen,
		"score": chosen_score,
		"breakdown": chosen_breakdown,
		"main": main_weapon,
		"side": side_weapon,
		"main_score": main_score,
		"side_score": side_score,
		"main_breakdown": main_breakdown,
		"side_breakdown": side_breakdown,
		"error": "",
	}


static func score_of(weapon: WeaponState, actor: UnitState, actor_cell: Vector2i,
		targets: Array, grid: GridState, cell_kind_of: Callable, balance: CombatBalance,
		weights: AiWeights, tactical: Dictionary = {}) -> Dictionary:
	if weapon == null or weapon.definition == null:
		return {"score": -INF, "expected": 0.0, "preference": 0.0, "is_melee": false,
			"target_unit_id": -1}
	var is_melee: bool = weapon.definition.is_melee()
	var expected: float = 0.0
	var target_id: int = -1
	if actor != null and grid != null and cell_kind_of.is_valid() and not targets.is_empty():
		var best: AiTargetScorer.Candidate = AiTargetScorer.best(
			actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights)
		if best != null:
			expected = best.score
			target_id = best.target.unit_id
	var bias: float = 0.0
	if tactical is Dictionary:
		var behaviors_raw: Variant = tactical.get("behaviors", {})
		if behaviors_raw is Dictionary:
			bias = clampf(float((behaviors_raw as Dictionary).get("melee_bias", 0.0)), 0.0, 1.0)
	var bonus_weight: float = DEFAULT_MELEE_BIAS_BONUS
	if weights != null:
		var raw: Variant = weights.get("melee_bias_bonus")
		if raw != null and (typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT):
			bonus_weight = float(raw)
	var preference: float = bias * bonus_weight if is_melee else 0.0
	return {
		"score": expected + preference,
		"expected": expected,
		"preference": preference,
		"melee_bias": bias if is_melee else 0.0,
		"bonus_weight": bonus_weight if is_melee else 0.0,
		"is_melee": is_melee,
		"target_unit_id": target_id,
	}
