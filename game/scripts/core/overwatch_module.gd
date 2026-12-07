class_name OverwatchModule
extends ReactionModule

const CombatFireServiceClass = preload("res://scripts/core/combat_fire_service.gd")
## 逻辑层：监视（反应模块）。
##
## 已确认的行为：
##   关心 MOVE_TILE 插入点（敌人走进 LoS 的那一格就开火）
##   AP 政策：立刻消耗全部剩余 AP
##   每次监视行动只触发 1 次，触发后监视结束
##   无命中惩罚（鼓励玩家用监视）
##   吃武器特效、消耗弹药
##   目标被击倒/击杀 -> 由行动栈自然中止剩余移动
##
## 本模块把「该不该开火」与「怎么开火」分离：
##   能不能打 -> can_trigger（纯状态判断，不改状态）
##   打了之后改什么 -> OverwatchAttackAction（真正结算时才改状态）


var shooter: UnitState
var weapon: WeaponState
var grid: GridState
var balance: CombatBalance
var rng: DeterministicRng
var unit_lookup: Callable
## 事件流（T-106）：监视打出的多发也要逐发跳字，所以模块需要能写事件。
var events: Array = []

## 模块关心某个单位被算作敌方的判定（默认按 UnitState.side 不同）。
var is_hostile: Callable = Callable()

## 每次触发的结算结果，供测试与上层消费（后续改为信号）
var results: Array = []


func _init(
	p_shooter: UnitState,
	p_weapon: WeaponState,
	p_grid: GridState,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_unit_lookup: Callable,
	p_events: Array = []
) -> void:
	shooter = p_shooter
	weapon = p_weapon
	grid = p_grid
	balance = p_balance
	rng = p_rng
	unit_lookup = p_unit_lookup
	events = p_events
	priority = 10


func module_id() -> String:
	return "overwatch"


func reaction_points() -> Array:
	return [InterruptContext.Point.MOVE_TILE]


func ap_policy() -> int:
	# AP 在「开启监视」时就已经全部付清（OverwatchAction），
	# 所以触发开火这一刻不再扣 AP，政策为 NONE。
	return ApPolicy.NONE


func owner_unit() -> UnitState:
	return shooter


## 条件求值要按 id 找单位（source / target 槽位），复用本模块已有的查找器。
func lookup_unit_for_conditions(unit_id: int) -> UnitState:
	return _lookup(unit_id)


func can_trigger(context: InterruptContext) -> bool:
	if shooter == null or not shooter.is_active() or not shooter.is_on_overwatch():
		return false
	if weapon == null or weapon.definition == null or not weapon.can_fire():
		return false
	if context.actor_id == shooter.unit_id:
		return false

	var mover: UnitState = _lookup(context.actor_id)
	if mover == null or not mover.is_active():
		return false
	if not _is_hostile(mover):
		return false

	var shooter_cell: Vector2i = grid.get_cell_of(shooter.unit_id)
	if shooter_cell.x < 0:
		return false
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")

	# R-46 / R-47：**监视者会探身**。门禁必须与结算用同一份「判定位置」（A-21 单一真相），
	# 否则「隔着掩体、只有探到掩体外侧才看得见的那一格」永远打不出去 ——
	# 用户 2026-11-24 实机报：Linnea 监视着 Nicole 走进探身后可见的格子，却没开枪。
	var positions: Dictionary = CombatPeek.resolve_positions(
		shooter_cell, context.to_cell, mover.is_on_overwatch(), cell_kind_of)
	var shot_from: Vector2i = positions["attacker_cell"]
	var shot_at: Vector2i = positions["defender_cell"]
	var los_cell: Vector2i = positions["defender_los_cell"]

	# 距离也按判定位置算（R-46：LoS / 距离 / 掩体加成全部按判定位置）
	var distance: int = BoardMetrics.euclidean_tiles(shot_from, shot_at)
	if distance > weapon.definition.max_range:
		return false

	# 监视没有朝向限制（P0-E：四处张望），只要有 LoS 与射程
	if not CombatTargeting.can_be_targeted(shot_from, los_cell, cell_kind_of):
		return false

	return true


func build_actions(context: InterruptContext) -> Array:
	var mover: UnitState = _lookup(context.actor_id)
	if mover == null:
		return []
	var action: OverwatchAttackAction = OverwatchAttackAction.new(self, mover, context.to_cell)
	return [action]


## 真正结算一次监视射击。由行动栈驱动，一步完成。
class OverwatchAttackAction extends BattleAction:
	var module: OverwatchModule
	var mover: UnitState
	var target_cell: Vector2i
	var result: AttackResolver.VolleyResult = null

	func _init(p_module: OverwatchModule, p_mover: UnitState, p_cell: Vector2i) -> void:
		module = p_module
		mover = p_mover
		target_cell = p_cell

	func step() -> InterruptContext:
		if result == null:
			var shooter_cell: Vector2i = module.grid.get_cell_of(module.shooter.unit_id)
			var cell_kind_of: Callable = Callable(module.grid, "cell_kind_at")
			# 第 6 个参数说的是**被射击的人**（mover）是否处于监视探身状态。
			# 以前硬编码 true，等于给每个移动者凭空造一个探身格（R-47 只适用于监视者本人）：
			# 目标躲在自己掩体后也会被判成「探出身来」，从而被隔墙打中。
			# 监视者自己的探身由 CombatPeek.resolve_positions 的攻击方一侧负责（R-46）。
			result = CombatFireServiceClass.resolve_unit(
				module.shooter,
				mover,
				module.weapon,
				shooter_cell,
				target_cell,
				mover.is_on_overwatch(),
				cell_kind_of,
				module.balance,
				module.rng,
				false   # 监视射击不触发连击（已确认）
			)
			# 与普通开火同款的可读日志：用户 2026-11-24 报「监视莫名其妙没了」，
			# 没有这行日志就没法判断是「没触发」还是「触发了但打空」。
			if AttackAction.verbose and result.chain != null:
				for line: String in VolleyReport.format_volley(
						result.chain, result, module.shooter, mover):
					print(line)
			if not result.rejected_reason.is_empty():
				# 门禁放行、结算却拒绝 = 门禁与结算不一致（A-37）。这时候**不能**把监视吃掉：
				# 那会让「监视没了却没开火」变成一个查不出来的黑箱。
				# 也**不能**广播 OVERWATCH_TRIGGERED：这一枪根本没打出去，表现层会照播
				# 「准星 → 瞄准线 → 子弹」，玩家看到一枚没有伤害的子弹（2026-12-07 实测：
				# 插入点之后目标被另一个监视者打倒 → target_invalid，仍然飞了一枚弹道）。
				push_warning("[监视] u%d -> u%d 结算被拒：%s（监视保留）" % [
					module.shooter.unit_id, mover.unit_id, result.rejected_reason])
				if module.events != null:
					module.events.append(BattleEvent.make(
						BattleEvent.Kind.ACTION_PERFORMED, module.shooter.unit_id, mover.unit_id,
						0.0, "rejected:overwatch:" + result.rejected_reason))
				module.results.append(result)
				complete()
				return null
			# 只有**真的打出去了**才广播触发：表现层的「谁在打谁」只能描述已经提交的行动。
			# 顺序仍是 TRIGGERED → 逐发 SHOT_RESOLVED（准星/弹道先播，飘字随后）。
			if module.events != null:
				module.events.append(BattleEvent.make(
					BattleEvent.Kind.OVERWATCH_TRIGGERED,
					module.shooter.unit_id, mover.unit_id, 0.0, "overwatch"))
			# T-106：逐发事件（监视路径也要逐发跳字）
			VolleyEvents.emit(result, module.shooter, mover, module.events)
			# 监视是一次性资源：**真的打出这一枪之后**才结束（R-32）
			module.shooter.set_on_overwatch(false)
			module.consume_ap()
			module.results.append(result)
			complete()
			return InterruptContext.make(
				InterruptContext.Point.SHOT_RESOLVED,
				module.shooter.unit_id,
				shooter_cell,
				target_cell,
				mover.unit_id
			)
		complete()
		return null

	func interrupt_motive() -> float:
		return module.shooter.attributes.get_final(AttributeSet.MOTIVE)

	func interrupt_unit_id() -> int:
		return module.shooter.unit_id

	func label() -> String:
		return "overwatch(u%d->u%d)" % [module.shooter.unit_id, mover.unit_id]


# ---------------------------------------------------------------- 内部

func _lookup(unit_id: int) -> UnitState:
	if not unit_lookup.is_valid():
		return null
	return unit_lookup.call(unit_id) as UnitState


func _is_hostile(mover: UnitState) -> bool:
	if is_hostile.is_valid():
		return bool(is_hostile.call(mover))
	return mover.side != shooter.side


## 开启监视的行动：消耗全部剩余 AP、置监视标记、把模块注册进 BattleDirector。
class OverwatchAction extends BattleAction:
	var unit: UnitState
	var weapon: WeaponState
	var grid: GridState
	var balance: CombatBalance
	var rng: DeterministicRng
	var unit_lookup: Callable
	var register: Callable
	var events: Array
	## T-103：反应模块的来源改成配置。未注入时拒绝（A-20：注入缺失不许静默降级）。
	var registry: ReactionRegistry

	func _init(
		p_unit: UnitState,
		p_weapon: WeaponState,
		p_grid: GridState,
		p_balance: CombatBalance,
		p_rng: DeterministicRng,
		p_unit_lookup: Callable,
		p_register: Callable,
		p_events: Array,
		p_registry: ReactionRegistry
	) -> void:
		unit = p_unit
		weapon = p_weapon
		grid = p_grid
		balance = p_balance
		rng = p_rng
		unit_lookup = p_unit_lookup
		register = p_register
		events = p_events
		registry = p_registry

	func step() -> InterruptContext:
		if is_finished():
			return null
		# 先校验再扣（AGENTS.md §3.4）
		if not ApEconomy.can_purchase(unit.get_ap(), ApEconomy.all_remaining()):
			_emit("rejected:no_ap")
			complete()
			return null
		if weapon == null or not weapon.can_fire():
			_emit("rejected:no_ammo")
			complete()
			return null

		# 谁能开监视由配置决定（A-04）：角色配置的 reactions + 武器定义的 reactions
		if registry == null:
			push_error("OverwatchAction: 未注入 ReactionRegistry（A-20）")
			_emit("rejected:no_reaction_registry")
			complete()
			return null
		if not registry.can_use(unit, weapon, &"overwatch"):
			_emit("rejected:reaction_not_granted")
			complete()
			return null
		var module: ReactionModule = registry.build(&"overwatch", unit, weapon)
		if module == null:
			_emit("rejected:no_reaction_module")
			complete()
			return null

		unit.spend_ap(ApEconomy.all_remaining())
		unit.set_on_overwatch(true)
		if register.is_valid():
			register.call(module)
		if events != null:
			events.append(BattleEvent.make(BattleEvent.Kind.OVERWATCH_SET, unit.unit_id))
		complete()
		return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)

	func _emit(reason: String) -> void:
		if events != null:
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0, reason
			))

	func label() -> String:
		return "overwatch_set(u%d)" % unit.unit_id
