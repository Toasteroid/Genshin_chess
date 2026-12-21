class_name RocketBurstAction
extends BattleAction
## 异变者【明媚的春光】：肩扛式火箭炮 2 连击，射程 16、需要视线、每场 1 次（uses_per_battle）。
## 每发独立判定：命中率 = 自身当前 SHOOT（军事演习的 SHOOT 百分比已折算；不随距离衰减、不计闪避/掩体）。
## 命中后走正常伤害链：attack(per_shot) + DMGMUL/DMGPLUS → 守方 SHOOT_DIM → ARMOR → floor → 护盾/HP。
## 每场次数由 UnitState._skill_uses 记录（grant_skill / consume_skill_use），存档保留。

const CombatTargetingClass = preload("res://scripts/systems/combat/targeting.gd")
const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")
const VolleyEventsClass = preload("res://scripts/core/volley_events.gd")
const DownedTimerClass = preload("res://scripts/core/downed_timer.gd")

var caster: UnitState
var target: UnitState
var grid: GridState
var max_range: int = 16
var shots: int = 2
var per_shot: float = 2.0
var balance: CombatBalance
var rng: DeterministicRng
var events: Array = []
var cost: ApEconomy.Cost
var cooldown: int = 0

var shot_chance: float = 0.0
var damage_per_hit: float = 0.0
var shots_fired: int = 0
var hit_count: int = 0
var total_hp_damage: int = 0
var total_shield_damage: float = 0.0
var shot_results: Array = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_max_range: int,
	p_shots: int,
	p_per_shot: float,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_skill_id: StringName = &"",
	p_cooldown: int = 0
) -> void:
	caster = p_caster
	target = p_target
	grid = p_grid
	max_range = maxi(1, p_max_range)
	shots = maxi(1, p_shots)
	per_shot = p_per_shot
	balance = p_balance
	rng = p_rng
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.fixed_cost(2, true)
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or target == null or grid == null or balance == null or rng == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if not target.is_active() or target.side == caster.side or not target.can_be_targeted():
		_reject("target_invalid")
		return null
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
	if caster_cell.x < 0 or target_cell.x < 0:
		_reject("no_cell")
		return null
	if BoardMetrics.euclidean_tiles(caster_cell, target_cell) > max_range:
		_reject("out_of_range")
		return null
	if not CombatTargetingClass.can_be_targeted(caster_cell, target_cell, Callable(grid, "cell_kind_at")):
		_reject("no_line_of_sight")
		return null
	var limited: bool = false
	if not skill_id.is_empty():
		var uses: int = caster.skill_uses_left(skill_id)
		if uses == 0:
			_reject("no_uses_left")
			return null
		limited = uses > 0
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null

	caster.spend_ap(cost)
	if not skill_id.is_empty():
		if limited:
			caster.consume_skill_use(skill_id)
		caster.set_skill_cd(skill_id, cooldown)

	shot_chance = clampf(caster.attributes.get_final(AttributeSet.SHOOT), 0.0, 1.0)
	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	var defense_dim: float = target.attributes.get_final(AttributeSet.SHOOT_DIM)
	var armor: float = target.attributes.get_final(AttributeSet.ARMOR)
	damage_per_hit = CombatDamageClass.final_damage(
		per_shot, dmg_mul, dmg_plus, defense_dim, armor, balance.damage_floor)
	var armor_blocks_all: bool = CombatDamageClass.fully_absorbed_by_armor(
		per_shot, dmg_mul, dmg_plus, defense_dim, armor, balance.damage_floor)

	var became_downed: bool = false
	var died: bool = false
	for index: int in shots:
		var hit: bool = rng.roll_chance(shot_chance)
		var hp_damage: int = 0
		var shield_damage: float = 0.0
		var shield_broken: bool = false
		shots_fired += 1
		if hit:
			hit_count += 1
			var before_shield: float = target.get_shield()
			var outcome: UnitState.DamageOutcome = target.apply_damage(damage_per_hit)
			hp_damage = outcome.hp_damage
			shield_damage = maxf(0.0, before_shield - outcome.shield_after)
			shield_broken = before_shield > 0.0 and outcome.shield_after <= 0.0
			total_shield_damage += shield_damage
			total_hp_damage += hp_damage
			if outcome.became_downed and not became_downed:
				became_downed = true
				DownedTimerClass.enter_downed_with_roll(target, rng, balance)
			if outcome.died:
				died = true
		shot_results.append({"hit": hit, "hp_damage": hp_damage, "shield_damage": shield_damage})
		VolleyEventsClass.emit_shot(events, caster.unit_id, target.unit_id, hit,
			float(hp_damage), shield_damage, shield_broken, armor_blocks_all)
	if total_hp_damage > 0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, target.unit_id,
			float(total_hp_damage), "rocket_burst", [], str(skill_id)))
	if became_downed:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DOWNED, target.unit_id))
	if died:
		events.append(BattleEvent.make(BattleEvent.Kind.UNIT_DIED, target.unit_id))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id,
		float(total_hp_damage), "rocket_burst", [], str(skill_id)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("RocketBurstAction rejected: %s（caster=%s target=%s）" % [reason, str(caster), str(target)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1,
		target.unit_id if target != null else -1, 0.0, "rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "rocket_burst(%s -> %s)" % [str(caster), str(target)]
