class_name AiBrain
extends RefCounted
## 逻辑层：AI 的行为优先级（v1 简单规则版，用户已确认「先跑起来，后面再递进」）。
##
## 决策顺序（先简单后复杂，任何一条命中就返回）：
##   0. 欠一次连击（R-10，0 AP）-> 立刻打（此时 AP 已经是 0，必须先于 AP 检查）
##   0.5 血量低于阈值且有可用绷带 -> 先包扎（自己优先；自己健康时救「救不了自己」的队友）
##   1. 能开火，但**换个位置打明显更划算** -> 先走位（T-111）
##   2. 能开火          -> 打期望收益最高的目标（AiTargetScorer）
##   3. 弹匣打空        -> 换弹（1 AP，不结束回合）
##   4. 打不到          -> 移动到评分更高的落点（AiMovePlanner；不如原地就不动）
##   5. 无事可做        -> 有弹药就开监视，否则结束回合

## T-111 的关键：**「能打」不等于「现在打最划算」**。
## v1 只要有一点 LoS 就打，于是常常：站在掩体后被 +40% 挡、或者距离太远吃命中衰减，
## 却不肯花 1 AP 挪到侧翼/贴脸再打 —— 3v3 明明有优势也要拖到 25 回合。
## 现在把「原地开火的期望分」和「走位后开火的期望分」摆在一起比，够大才走。
##
## 本类不修改任何状态、不创建 BattleAction：它只产出 AiDecision（纯值对象）。
## 把决策变成行动、把行动交给 session.submit() 是 AiDriver 的事。

const MIN_AP_TO_ACT: int = 1
## T-111：走位至少要 2 AP —— 1 AP 走完就没 AP 开火了，等于白走一趟。
const MIN_AP_TO_REPOSITION: int = 2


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
	allies: Array = []
) -> AiDecision:
	if actor == null or not actor.is_active() or actor_cell.x < 0:
		return AiDecision.make(AiDecision.Kind.END_TURN, "inactive")
	# R-10：连击欠账是 0 AP 的，必须在 AP 检查之前处理（打完主武器后 AP 就是 0）
	# T-108：治疗（绷带）。放在开火之前 —— 用户口径：残血先自救，健康才救别人。
	var heal_decision: AiDecision = _decide_heal(actor, allies, grid, weights)
	if heal_decision != null:
		return heal_decision

	var combo_decision: AiDecision = _decide_combo(actor, actor_cell, weapon, targets,
		grid, cell_kind_of, balance, weights)
	if combo_decision != null:
		return combo_decision

	if actor.get_ap() < MIN_AP_TO_ACT:
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_ap")

	# ---- T-111：原地开火 vs 走位后开火
	var shoot_now: AiTargetScorer.Candidate = AiTargetScorer.best(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights)
	var decision: AiDecision = _decide_reposition(actor, actor_cell, pathfinder, weapon,
		targets, grid, cell_kind_of, balance, weights, shoot_now)
	if decision != null:
		return decision
	decision = _decide_attack(shoot_now)
	if decision != null:
		return decision

	decision = _decide_reload(actor, weapon)
	if decision != null:
		return decision

	decision = _decide_move(actor, actor_cell, pathfinder, weapon, targets, grid,
		cell_kind_of, balance, weights)
	if decision != null:
		return decision

	decision = _decide_overwatch(actor, weapon)
	if decision != null:
		return decision

	return AiDecision.make(AiDecision.Kind.END_TURN, "nothing_to_do")


# ---------------------------------------------------------------- 0.5 治疗（T-108）

## 找一个「当前还能用」的治疗类授予技能（按 kind=heal 找，**不按技能名写死**，A-04）。
## 返回 {id, grant}；没有返回空字典。
static func heal_skill_of(unit: UnitState) -> Dictionary:
	if unit == null:
		return {}
	var grants: Dictionary = unit.skill_grants()
	for raw: Variant in grants.keys():
		var id: StringName = StringName(str(raw))
		var grant: Dictionary = grants[raw] as Dictionary
		if str(grant.get("kind", "")) != "heal":
			continue
		if unit.skill_uses_left(id) == 0:
			continue
		return {"id": id, "grant": grant}
	return {}


static func _decide_heal(
	actor: UnitState,
	allies: Array,
	grid: GridState,
	weights: AiWeights
) -> AiDecision:
	if actor == null or not actor.is_active():
		return null
	var skill: Dictionary = heal_skill_of(actor)
	if skill.is_empty():
		return null
	var skill_id: StringName = skill["id"]
	var grant: Dictionary = skill["grant"]
	if actor.get_ap() < int(grant.get("ap_cost", 1)):
		return null

	# ① 自己残血：先给自己包扎
	if _hp_ratio(actor) < weights.heal_self_below:
		return _make_heal(actor, "heal_self")

	# ② 自己健康：救一个「自己救不了」的残血队友（半径内、血量更低者优先）
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var best: UnitState = null
	var best_ratio: float = 1.0
	for raw: Variant in allies:
		var ally: UnitState = raw as UnitState
		if ally == null or ally.unit_id == actor.unit_id:
			continue
		if ally.side != actor.side or not ally.is_active():
			continue
		if ally.get_hp() >= ally.get_max_hp():
			continue
		var ratio: float = _hp_ratio(ally)
		if ratio >= weights.heal_ally_below:
			continue
		# 用户口径：只救「绷带已经用掉（自己救不了自己）」的队友
		if ally.skill_uses_left(skill_id) > 0:
			continue
		var ally_cell: Vector2i = grid.get_cell_of(ally.unit_id)
		if ally_cell.x < 0:
			continue
		if BoardMetrics.chebyshev(actor_cell, ally_cell) > weights.heal_ally_radius:
			continue
		if ratio < best_ratio:
			best = ally
			best_ratio = ratio
	if best == null:
		return null
	return _make_heal(best, "heal_ally")


static func _make_heal(target: UnitState, reason: String) -> AiDecision:
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.HEAL, reason)
	decision.target_unit_id = target.unit_id
	return decision


static func _hp_ratio(unit: UnitState) -> float:
	var maximum: int = unit.get_max_hp()
	if maximum <= 0:
		return 1.0
	return clampf(float(unit.get_hp()) / float(maximum), 0.0, 1.0)


# ---------------------------------------------------------------- 0. 连击（R-10）

## 欠一次免费射击时先把它打掉；打不到就返回 null，让后面的分支正常收尾
## （回合不会被卡住：END_TURN 会让 UnitTurnAction 清掉欠账）。
static func _decide_combo(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> AiDecision:
	if not actor.has_combo_shot() or weapon == null:
		return null
	var best: AiTargetScorer.Candidate = AiTargetScorer.best(
		actor, actor_cell, weapon, targets, grid, cell_kind_of, balance, weights)
	if best == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.COMBO, "combo_shot")
	decision.target_unit_id = best.target.unit_id
	decision.score = best.score
	return decision

static func _decide_attack(shoot_now: AiTargetScorer.Candidate) -> AiDecision:
	if shoot_now == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "best_target")
	decision.target_unit_id = shoot_now.target.unit_id
	decision.score = shoot_now.score
	return decision


# ---------------------------------------------------------------- 1.5 走位换射击位（T-111）

## 只有当「走位后开火」明显强于「原地开火」时才走（门槛 = `reposition_margin`）。
## 这样才不会被零点几分的差别牵着来回走位（那比不打还糟）。
static func _decide_reposition(
	actor: UnitState,
	actor_cell: Vector2i,
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights,
	shoot_now: AiTargetScorer.Candidate
) -> AiDecision:
	if weapon == null or shoot_now == null:
		return null
	if actor.get_ap() < MIN_AP_TO_REPOSITION:
		return null
	var spot: AiMovePlanner.FiringSpot = AiMovePlanner.best_firing_spot(
		actor, actor_cell, pathfinder, weapon, targets, grid,
		cell_kind_of, balance, weights,
		actor.attributes.get_final_int(AttributeSet.SPEED), actor.get_ap())
	if spot == null:
		return null
	# 门槛：至少要比原地开火好 reposition_margin 比例（原地 > 0 时）
	var threshold: float = shoot_now.score * (1.0 + weights.reposition_margin)
	if spot.score <= threshold:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "reposition_to_fire")
	decision.dest_cell = spot.dest
	decision.path = spot.path
	decision.score = spot.score
	decision.target_unit_id = spot.target.unit_id if spot.target != null else -1
	return decision


# ---------------------------------------------------------------- 2. 换弹

static func _decide_reload(actor: UnitState, weapon: WeaponState) -> AiDecision:
	if weapon == null or weapon.definition == null:
		return null
	if not weapon.needs_reload() or weapon.has_infinite_ammo():
		return null
	if weapon.available_shots() > 0:
		# 还有子弹就先打，不急着换弹
		return null
	if actor.get_ap() < ApEconomy.reload_cost().ap:
		return null
	return AiDecision.make(AiDecision.Kind.RELOAD, "empty_magazine")


# ---------------------------------------------------------------- 3. 移动

static func _decide_move(
	actor: UnitState,
	actor_cell: Vector2i,
	pathfinder: BattlePathfinder,
	weapon: WeaponState,
	targets: Array,
	grid: GridState,
	cell_kind_of: Callable,
	balance: CombatBalance,
	weights: AiWeights
) -> AiDecision:
	# v1 只做「1 AP 以内」的移动：<= SPEED 格，收 1 AP 且不结束回合，
	# 这样走完还能在同一回合开火。/ 超过 SPEED 要收全部 AP 并结束回合，留给后续版本。
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	# 最后那个 actor.get_ap() 很关键：planner 按**真实路径步数**过滤付不起的落点（R-44）。
	# 绕墙时真实步数可能大于切比雪夫半径 -> 代价落进冲刺档 -> AP<2 时会被 MoveAction 拒绝，
	# 而 AI 每轮又重规划同一个落点 —— 不传 AP 就会打成死循环（第 1 回合 4000 步不结束）。
	var option: AiMovePlanner.Option = AiMovePlanner.best_option(
		actor, actor_cell, pathfinder, weapon, targets, grid,
		cell_kind_of, balance, weights, speed, actor.get_ap()
	)
	if option == null:
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "better_position")
	decision.dest_cell = option.dest
	decision.path = option.path
	decision.score = option.score
	return decision


# ---------------------------------------------------------------- 4. 监视

static func _decide_overwatch(actor: UnitState, weapon: WeaponState) -> AiDecision:
	if weapon == null or weapon.definition == null:
		return null
	if weapon.definition.is_melee():
		return null
	if not weapon.can_fire():
		return null
	if not ApEconomy.can_purchase(actor.get_ap(), ApEconomy.all_remaining()):
		return null
	return AiDecision.make(AiDecision.Kind.OVERWATCH, "hold_position")
