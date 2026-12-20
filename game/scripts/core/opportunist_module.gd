class_name OpportunistModule
extends ReactionModule

const CombatFireServiceClass = preload("res://scripts/core/combat_fire_service.gd")
## 逻辑层：借机攻击（马克西姆的被动反应模块）。
##
## 触发：敌方单位「主动移动」离开与自身正交相邻的 4 格之一 —— 用 MOVE_TILE_PRE 插入点，
##      在它真正踏出那一步**之前**结算（目标仍在 from_cell）。
## 行为：以主武器发动一次正常开火（走 CombatFireService → AttackResolver；命中/掩体/弹药照常），
##      0 AP；击退/牵引/传送不走 MoveAction，因此不会触发。
## 约束：一次离开只触发一次（from 在 4 格内、to 不在 4 格内）；同一敌人走出再走回来再离开可再次触发（无 CD）。

var shooter: UnitState
var weapon: WeaponState
var grid: GridState
var balance: CombatBalance
var rng: DeterministicRng
var unit_lookup: Callable
var events: Array = []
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


func module_id() -> String:
	return "opportunist"


func reaction_points() -> Array:
	return [InterruptContext.Point.MOVE_TILE_PRE]


func ap_policy() -> int:
	return ApPolicy.NONE


func owner_unit() -> UnitState:
	return shooter


func lookup_unit_for_conditions(unit_id: int) -> UnitState:
	return _lookup(unit_id)


func can_trigger(context: InterruptContext) -> bool:
	if context.point != InterruptContext.Point.MOVE_TILE_PRE:
		return false
	if shooter == null or not shooter.is_active():
		return false
	if weapon == null or weapon.definition == null or not weapon.can_fire():
		return false
	if context.actor_id == shooter.unit_id:
		return false
	var mover: UnitState = _lookup(context.actor_id)
	if mover == null or not mover.is_active():
		return false
	# 只对敌人生效
	if mover.side == shooter.side:
		return false
	if not mover.can_be_targeted():
		return false
	var shooter_cell: Vector2i = grid.get_cell_of(shooter.unit_id)
	if shooter_cell.x < 0:
		return false
	# 移动者此刻仍在落格前的位置（MOVE_TILE_PRE 在落格之前；第一步的 from_cell 不进 MoveAction，
	# 所以以棋盘上移动者所在格为准）。它必须正交相邻于马克西姆，而这一步的 to 不再相邻 = 离开。
	var mover_cell: Vector2i = grid.get_cell_of(mover.unit_id)
	if mover_cell.x < 0:
		return false
	if not _is_orth_adjacent(shooter_cell, mover_cell):
		return false
	if _is_orth_adjacent(shooter_cell, context.to_cell):
		return false
	if mover_cell == context.to_cell:
		return false
	# 主武器正常开火的射程 + LoS 门禁（与结算同源）
	if BoardMetrics.euclidean_tiles(shooter_cell, mover_cell) > weapon.definition.max_range:
		return false
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
	if not CombatTargeting.can_be_targeted(shooter_cell, mover_cell, cell_kind_of):
		return false
	return true


func build_actions(context: InterruptContext) -> Array:
	var mover: UnitState = _lookup(context.actor_id)
	if mover == null:
		return []
	var mover_cell: Vector2i = grid.get_cell_of(mover.unit_id)
	return [OpportunistAttackAction.new(self, mover, mover_cell)]


static func _is_orth_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


func _lookup(unit_id: int) -> UnitState:
	if not unit_lookup.is_valid():
		return null
	return unit_lookup.call(unit_id) as UnitState


## 借机攻击的行动：一次完整开火（走唯一入口 CombatFireService.resolve_unit）。
class OpportunistAttackAction extends BattleAction:
	var module = null
	var mover: UnitState
	var target_cell: Vector2i
	var result: AttackResolver.VolleyResult = null

	func _init(p_module, p_mover: UnitState, p_target_cell: Vector2i) -> void:
		module = p_module
		mover = p_mover
		target_cell = p_target_cell

	func step() -> InterruptContext:
		if result == null:
			var shooter_cell: Vector2i = module.grid.get_cell_of(module.shooter.unit_id)
			var cell_kind_of: Callable = Callable(module.grid, "cell_kind_at")
			result = CombatFireServiceClass.resolve_unit(
				module.shooter, mover, module.weapon, shooter_cell, target_cell,
				mover.is_on_overwatch(), cell_kind_of, module.balance, module.rng, false)
			if not result.rejected_reason.is_empty():
				push_warning("[借机攻击] u%d -> u%d 结算被拒：%s" % [
					module.shooter.unit_id, mover.unit_id, result.rejected_reason])
				if module.events != null:
					module.events.append(BattleEvent.make(
						BattleEvent.Kind.ACTION_PERFORMED, module.shooter.unit_id, mover.unit_id,
						0.0, "rejected:opportunist:" + result.rejected_reason))
				module.results.append(result)
				complete()
				return null
			if module.events != null:
				# 这是一次「攻击」：text=attack 让以牙还牙等既有反应照常响应；tag 标明来源。
				module.events.append(BattleEvent.make(
					BattleEvent.Kind.ACTION_PERFORMED, module.shooter.unit_id, mover.unit_id,
					0.0, "attack", [], "opportunist"))
				module.events.append(BattleEvent.make(
					BattleEvent.Kind.OVERWATCH_TRIGGERED, module.shooter.unit_id, mover.unit_id,
					0.0, "opportunist"))
				if result.any_hit:
					module.events.append(BattleEvent.make(
						BattleEvent.Kind.DAMAGE_DEALT, module.shooter.unit_id, mover.unit_id,
						float(result.total_hp_damage), "opportunist", [], "opportunist"))
				VolleyEvents.emit(result, module.shooter, mover, module.events)
				if result.defender_downed:
					module.events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DOWNED, mover.unit_id))
				if result.defender_died:
					module.events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DIED, mover.unit_id))
			module.results.append(result)
			complete()
			return InterruptContext.make(
				InterruptContext.Point.SHOT_RESOLVED,
				module.shooter.unit_id, shooter_cell, target_cell, mover.unit_id)
		complete()
		return null

	func interrupt_motive() -> float:
		return module.shooter.attributes.get_final(AttributeSet.MOTIVE)

	func interrupt_unit_id() -> int:
		return module.shooter.unit_id

	func label() -> String:
		return "opportunist(u%d->u%d)" % [
			module.shooter.unit_id if module != null and module.shooter != null else -1,
			mover.unit_id if mover != null else -1]
