class_name VanishingAction
extends BattleAction
## 萨拉【来去无踪】：对相邻（8 格相邻，切比雪夫 1）的一名敌人扔出飞镖——4 点必中固定伤害
## （视作近战攻击：吃 defender 的 STRIKE_DIM 与 ARMOR、护盾优先承伤；不投命中/闪避骰、
## 不吃攻击方 DMGMUL/DMGPLUS），随后朝「远离目标」的主轴方向跳到 ≤step_distance 的最远合法空格
## （不合法逐格回退；全都不可站则不移动）。AP 1、不结束自身回合。
## 事件：DAMAGE_DEALT(text="vanishing", tag=skill_id) / ACTION_PERFORMED(text="vanishing"，amount=实际伤害，
##       tag=skill_id) / MOVED(text="vanishing"，cells=[落点])。

var caster: UnitState
var target: UnitState
var grid: GridState
var balance: CombatBalance
var events: Array = []
var cost: ApEconomy.Cost = null
var base_damage: float = 4.0
var step_distance: int = 4
var rejected_reason: String = ""
var damage_dealt: float = 0.0
var moved_to: Vector2i = Vector2i(-1, -1)


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_balance: CombatBalance,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_skill_id: StringName = &"",
	p_base_damage: float = 4.0,
	p_step_distance: int = 4
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	balance = p_balance
	events = p_events
	cost = p_cost
	skill_id = p_skill_id
	base_damage = p_base_damage
	step_distance = p_step_distance


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or balance == null:
		_reject("no_rule_context")
		return null
	if not caster.is_active() or not target.is_active():
		_reject("not_active")
		return null
	if target.side == caster.side:
		_reject("not_enemy")
		return null
	if not target.can_be_targeted():
		_reject("untargetable")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("off_board")
		return null
	if BoardMetrics.chebyshev(caster_cell, target_cell) != 1:
		_reject("not_adjacent")
		return null
	if base_damage <= 0.0:
		_reject("no_rule_data")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(1, false)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	# —— 伤害：4 点固定伤害，视作近战攻击（只吃防守端的近战减伤与护甲；不吃攻击方增减伤）
	var strike_dim: float = target.attributes.get_final(AttributeSet.STRIKE_DIM)
	var armor_value: float = target.attributes.get_final(AttributeSet.ARMOR)
	var final_dmg: float = CombatDamage.final_damage(
		base_damage, 0.0, 0.0, strike_dim, armor_value, balance.damage_floor)
	var outcome: UnitState.DamageOutcome = null
	if final_dmg > 0.0:
		outcome = target.apply_damage(final_dmg)
		damage_dealt = final_dmg
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, target.unit_id, final_dmg,
			"vanishing", [], str(skill_id)))
		if not outcome.avoided:
			if outcome.became_downed:
				events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DOWNED, target.unit_id))
			if outcome.died:
				events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DIED, target.unit_id))
	elif CombatDamage.fully_absorbed_by_armor(
			base_damage, 0.0, 0.0, strike_dim, armor_value, balance.damage_floor):
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_BLOCKED, caster.unit_id, target.unit_id, 0.0,
			"vanishing", [], str(skill_id)))

	# —— 后跳：朝远离目标的主轴方向，最远合法空格（逐格回退）
	var away: Vector2i = caster_cell - target_cell
	var direction: Vector2i = Vector2i.ZERO
	if absi(away.x) >= absi(away.y):
		direction = Vector2i(signi(away.x), 0)
	else:
		direction = Vector2i(0, signi(away.y))
	if direction != Vector2i.ZERO and step_distance > 0:
		for distance: int in range(step_distance, 0, -1):
			var cell: Vector2i = caster_cell + direction * distance
			if not _can_land(cell):
				continue
			grid.remove_unit(caster.unit_id)
			if grid.place_unit(caster.unit_id, cell):
				moved_to = cell
				events.append(BattleEvent.make(BattleEvent.Kind.MOVED, caster.unit_id, -1, 0.0,
					"vanishing", [cell.x, cell.y], str(skill_id)))
			else:
				grid.place_unit(caster.unit_id, caster_cell)
				push_error("VanishingAction: 后跳落格失败 %s" % str(cell))
			break

	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, damage_dealt,
		"vanishing", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 可落点：在棋盘内、可通行、无单位占用、无道具、不是关着的门。
func _can_land(cell: Vector2i) -> bool:
	if not grid.is_inside(cell):
		return false
	if not grid.is_terrain_walkable(cell):
		return false
	if grid.get_occupant(cell) >= 0:
		return false
	if grid.is_prop(cell):
		return false
	if grid.is_door(cell) and not grid.is_door_open(cell):
		return false
	return true


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("VanishingAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func interrupt_motive() -> float:
	if caster == null:
		return 0.0
	return caster.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "vanishing(u%d->u%d)" % [
		caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1]
