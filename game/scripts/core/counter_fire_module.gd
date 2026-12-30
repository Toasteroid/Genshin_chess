class_name CounterFireModule
extends ReactionModule
## vol4 会攻击的训练假人（数据见 data/reactions/training_counter.json 的 params）。
## 触发：对手方单位每完成一个**主动行动**——ACTION_END（开火/技能/换弹/蹲伏/…）或 MOVE_END（移动）。
##       等待 / 结束回合 / 开门不产生这两个插入点，因此不触发（与剧本口径一致）。
## 行为：假人立刻对其「三连击」= 连续 shots 次 AttackAction（每次 1 发），全部走统一开火链：
##       AttackAction → CombatFireService → AttackResolver → apply_damage；0 AP、不耗弹药（武器弹药无限）。
## **不再使用 guaranteed_hit / 固定伤害覆盖**（用户 2026-12-27 确认）：命中率走假人 SHOOT + 标准距离曲线
##       × 目标防御/闪避链（掩体/DEF/最终闪避/形态闪避都可能让这一发 MISS），伤害走武器正常伤害链
##       （training_rifle attack=1；对面三人 SHOOT_DIM/ARMOR=0 时每发 1 点）。
## 不新增任何开火入口：全部走 AttackAction。

const AttackActionClass = preload("res://scripts/core/attack_action.gd")

var owner_unit_ref: UnitState
var weapon: WeaponState
var grid: GridState
var balance: CombatBalance
var rng: DeterministicRng
var unit_lookup: Callable
var events: Array = []
var shots_per_trigger: int = 3
var results: Array = []
## 触发模式（数据：反应 JSON 的 params.trigger）：
##   "action"（缺省，vol4 训练假人）：对手方每完成一个主动行动就反击（ACTION_END / MOVE_END / SHOT_RESOLVED）；
##   "damaged"（vol5 工程兵【百折不挠的至冬人】）：自己挨打后（DAMAGE_DEALT，subject = 自己），
##       若伤害来源在主武器射程内就反击 —— 射程 / 视线 / 命中 / 伤害沿用下面同一份判据与 AttackAction，不另造链。
var trigger_mode: String = "action"


func _init(
	p_owner: UnitState,
	p_weapon: WeaponState,
	p_grid: GridState,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_unit_lookup: Callable,
	p_events: Array = []
) -> void:
	owner_unit_ref = p_owner
	weapon = p_weapon
	grid = p_grid
	balance = p_balance
	rng = p_rng
	unit_lookup = p_unit_lookup
	events = p_events


## 参数来自反应定义 JSON 的 params 段（数值只在数据里）。
func configure(params: Dictionary) -> void:
	if params.has("shots"):
		shots_per_trigger = maxi(1, int(params.get("shots", 3)))
	if params.has("trigger"):
		trigger_mode = str(params.get("trigger", "action"))
	# 伤害不再由反应参数覆盖：按武器正常伤害链结算（training_rifle attack=1）


func module_id() -> String:
	return "counter_fire"


func reaction_points() -> Array:
	if trigger_mode == "damaged":
		return [InterruptContext.Point.DAMAGE_DEALT]
	return [InterruptContext.Point.ACTION_END, InterruptContext.Point.MOVE_END,
		InterruptContext.Point.SHOT_RESOLVED]


func ap_policy() -> int:
	return ApPolicy.NONE


func owner_unit() -> UnitState:
	return owner_unit_ref


func lookup_unit_for_conditions(unit_id: int) -> UnitState:
	return _lookup(unit_id)


func can_trigger(context: InterruptContext) -> bool:
	if context == null:
		return false
	if trigger_mode == "damaged":
		# 受击触发：只认 DAMAGE_DEALT，且被打的必须是自己（subject）
		if context.point != InterruptContext.Point.DAMAGE_DEALT:
			return false
		if context.subject_id != owner_unit_ref.unit_id:
			return false
	elif context.point != InterruptContext.Point.ACTION_END \
			and context.point != InterruptContext.Point.MOVE_END \
			and context.point != InterruptContext.Point.SHOT_RESOLVED:
		return false
	if owner_unit_ref == null or not owner_unit_ref.is_active():
		return false
	if weapon == null or weapon.definition == null or weapon.disabled:
		return false
	if context.actor_id < 0 or context.actor_id == owner_unit_ref.unit_id:
		return false
	var actor: UnitState = _lookup(context.actor_id)
	if actor == null or not actor.is_active():
		return false
	# 只对对手方（假人阵营的对立面）生效；同阵营不触发
	if actor.side == owner_unit_ref.side:
		return false
	if not actor.can_be_targeted():
		return false
	# 射程 / 视线与统一开火链同口径：不在射程内或无视线就不开火（不产生 out_of_range 拒绝日志）。
	# 假人放在训练场左半侧后，被特训者从右侧走过来需要数步——走过去之前假人不会隔空开火。
	if weapon.definition.max_range <= 0:
		return false
	var owner_cell: Vector2i = grid.get_cell_of(owner_unit_ref.unit_id)
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	if owner_cell.x < 0 or actor_cell.x < 0:
		return false
	if BoardMetrics.euclidean_tiles(owner_cell, actor_cell) > weapon.definition.max_range:
		return false
	if not CombatTargeting.can_be_targeted(owner_cell, actor_cell, Callable(grid, "cell_kind_at")):
		return false
	return true


func build_actions(context: InterruptContext) -> Array:
	var actor: UnitState = _lookup(context.actor_id)
	if actor == null:
		return []
	var out: Array = []
	var owner_cell: Vector2i = grid.get_cell_of(owner_unit_ref.unit_id)
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	if owner_cell.x < 0 or actor_cell.x < 0:
		return []
	for _index: int in shots_per_trigger:
		# 只限 1 发/动作；不覆盖 guaranteed_hit / damage → AttackResolver 走正常命中（SHOOT×距离×闪避）与伤害（武器 attack）链
		var action: AttackAction = AttackActionClass.new(
			owner_unit_ref, actor, weapon, owner_cell, actor_cell, true,
			Callable(grid, "cell_kind_at"), balance, rng, events,
			ApEconomy.free_action(), false,
			{"kind": "unit", "shots": 1})
		out.append(action)
	return out


func _lookup(unit_id: int) -> UnitState:
	if not unit_lookup.is_valid():
		return null
	return unit_lookup.call(unit_id) as UnitState
