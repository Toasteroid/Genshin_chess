class_name AiSquadPlanner
extends RefCounted
## 逻辑层：编队级目标分配（集火）。纯函数、不持有状态、不改棋盘。
##
## 为什么需要它：
##   每个单位独立挑「期望伤害最高」的目标，会让 3 个人一起打 4 血小兵，
##   多出来的伤害全部浪费。这里给全队一个**确定性的集火目标**，
##   由 AiCombatStyle.target_bonus 钩子下发（不改 TacticalAi 主流程）。
##
## 选择规则（先具体后一般，全部确定性）：
##   1. 能**这一枪打死**的目标优先（剩余 HP+护盾 <= 期望伤害），其中取「过量伤害最少」的（最省的击杀）；
##   2. 否则取「有效血量最低」的（HP + 护盾）；
##   3. 同分依次比：对该目标的期望伤害更高 → 距离更近 → unit_id 更小（禁止随机平局）。
##
## 本类不复制战斗公式：期望伤害全部来自 AttackResolver.preview_volley()。

class Assignment extends RefCounted:
	var target_id: int = -1
	## kill_now / weakest / none（战报与断言用）
	var reason: String = ""
	## 选它时预计造成的期望 HP 伤害
	var expected_damage: float = 0.0


static func focus_target(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance
) -> Assignment:
	var out: Assignment = Assignment.new()
	if actor == null or weapon == null or targets.is_empty() or grid == null:
		out.reason = "none"
		return out

	var best_kill: Assignment = null
	var best_kill_overkill: float = 1e20
	var best_weak: Assignment = null
	var best_weak_hp: float = 1e20
	var best_weak_damage: float = -1.0

	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.can_be_targeted():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
			actor, target, weapon, actor_cell, target_cell,
			target.is_on_overwatch(), cell_kind_of, balance)
		if not preview.legal:
			continue
		var shield: float = target.get_shield()
		var hp_damage: float = preview.expected_hp_damage(shield)
		var needed: float = float(target.get_hp()) + maxf(0.0, shield)
		var candidate: Assignment = Assignment.new()
		candidate.target_id = target.unit_id
		candidate.expected_damage = hp_damage
		if hp_damage >= needed and needed > 0.0:
			candidate.reason = "kill_now"
			var overkill: float = hp_damage - needed
			if overkill < best_kill_overkill or (is_equal_approx(overkill, best_kill_overkill)
					and _better_tiebreak(candidate, best_kill, actor_cell, target_cell, grid)):
				best_kill = candidate
				best_kill_overkill = overkill
			continue
		candidate.reason = "weakest"
		var effective_hp: float = needed - hp_damage * 0.0
		var better: bool = false
		if best_weak == null:
			better = true
		elif effective_hp < best_weak_hp - 0.0001:
			better = true
		elif is_equal_approx(effective_hp, best_weak_hp):
			if hp_damage > best_weak_damage + 0.0001:
				better = true
			elif is_equal_approx(hp_damage, best_weak_damage):
				better = _better_tiebreak(candidate, best_weak, actor_cell, target_cell, grid)
		if better:
			best_weak = candidate
			best_weak_hp = effective_hp
			best_weak_damage = hp_damage

	if best_kill != null:
		return best_kill
	if best_weak != null:
		return best_weak
	out.reason = "none"
	return out


## 平局裁决：离我近的优先，再按 unit_id 小的优先（确定性）。
static func _better_tiebreak(candidate: Assignment, current: Assignment, actor_cell: Vector2i,
		candidate_cell: Vector2i, grid: GridState) -> bool:
	if current == null:
		return true
	var current_cell: Vector2i = grid.get_cell_of(current.target_id)
	if current_cell.x < 0:
		return true
	var d_new: int = BoardMetrics.chebyshev(actor_cell, candidate_cell)
	var d_old: int = BoardMetrics.chebyshev(actor_cell, current_cell)
	if d_new != d_old:
		return d_new < d_old
	return candidate.target_id < current.target_id


## 给站位打分用的目标偏好分：命中集火目标就加分（其余为 0）。
## 单独抽出来是为了让 TacticalPosition 只依赖这个纯函数，方便单测。
static func target_bonus(target_id: int, focus: Assignment, weights: AiWeights) -> float:
	if focus == null or focus.target_id < 0 or weights == null:
		return 0.0
	if target_id != focus.target_id:
		return 0.0
	return weights.focus_bonus
