class_name AiTargetScorer
extends RefCounted
## 逻辑层：给「可以打的敌人」打分并排序。
##
## 关键约束（A-13）：本类**不复制任何战斗公式**。
## 命中率 / 闪避 / 护甲 / 伤害全部来自 AttackResolver.preview_volley()，
## 而那条链路与真正开火共用同一个 _prepare()。AI 只把期望值换算成分数。
##
## 坐标由 GridState 提供（棋盘状态唯一所有者，A-17），本类不自己存坐标。


class Candidate extends RefCounted:
	var target: UnitState = null
	var preview: AttackResolver.VolleyPreview = null
	var score: float = 0.0


## 按分数从高到低排序。非法目标（无 LoS / 超射程 / 无弹药）直接不进候选。
static func rank(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> Array:
	var out: Array = []
	for target: UnitState in targets:
		if target == null or not target.can_be_targeted():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
			actor, target, weapon,
			actor_cell, target_cell,
			target.is_on_overwatch(),
			cell_kind_of, balance
		)
		if not preview.legal:
			continue
		var candidate: Candidate = Candidate.new()
		candidate.target = target
		candidate.preview = preview
		candidate.score = score_of(preview, target, weights)
		out.append(candidate)
	out.sort_custom(func(a: Candidate, b: Candidate) -> bool:
		if is_equal_approx(a.score, b.score):
			# 同分时确定性排序：HP 低者优先，再按 unit_id 升序（禁止随机平局，AGENTS §3.4）
			if a.target.get_hp() != b.target.get_hp():
				return a.target.get_hp() < b.target.get_hp()
			return a.target.unit_id < b.target.unit_id
		return a.score > b.score)
	return out


static func best(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> Candidate:
	var ranked: Array = rank(actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights)
	return null if ranked.is_empty() else (ranked[0] as Candidate)


## 分数 = 期望收益（打血 / 打盾 / 击杀 / 残血偏好）。
## 距离不进入成本：v1 的既定优先级是「能打就打」。
static func score_of(preview: AttackResolver.VolleyPreview, target: UnitState, weights: AiWeights) -> float:
	var shield: float = target.get_shield()
	var expected_hp: float = preview.expected_hp_damage(shield)
	var score: float = weights.hp_damage * expected_hp
	score += weights.shield_damage * preview.expected_shield_damage(shield)

	if expected_hp >= float(target.get_hp()):
		score += weights.lethal

	var max_hp: int = target.get_max_hp()
	if max_hp > 0:
		score += weights.low_hp * (1.0 - float(target.get_hp()) / float(max_hp))
	return score
