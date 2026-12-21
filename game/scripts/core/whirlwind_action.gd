class_name WhirlwindAction
extends BattleAction
## 安妮西娅【大风车】：选择直线终点（欧氏距离 ≤ max_distance 的可站立空格；中间格可通行、单位不阻挡），
## 沿起点→终点直线扫掠：起点 1 次 + 每位移 1.0 距离 1 次 + 终点额外 1 次（终点整点会连续判定两次）；
## 每次判定以半径 radius 的圆与格子相交命中：范围内所有其他单位（不分敌我）+ 未破坏靶标各受 1 次近战伤害；
## 同一目标可被多次命中；最后移动施法者到终点并结束自身回合。

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")
const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")

var caster: UnitState
var end_cell: Vector2i = Vector2i(-1, -1)
var grid: GridState = null
var units: Array = []
var targets: TargetState = null
var balance: CombatBalance = null
var events: Array = []
var cost: ApEconomy.Cost = null
var skill_label: String = ""
var radius: float = 1.0
var max_distance: float = 5.0
var base_damage: int = 6

var checks: int = 0
var hit_results: Array[Dictionary] = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_end_cell: Vector2i,
	p_grid: GridState,
	p_units: Array,
	p_targets: TargetState,
	p_balance: CombatBalance,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_label: String = "",
	p_radius: float = 1.0,
	p_max_distance: float = 5.0,
	p_damage: int = 6
) -> void:
	caster = p_caster
	end_cell = p_end_cell
	grid = p_grid
	units = p_units
	targets = p_targets
	balance = p_balance
	events = p_events
	cost = p_cost
	skill_label = p_label
	radius = p_radius
	max_distance = p_max_distance
	base_damage = p_damage


func step() -> InterruptContext:
	if caster == null or grid == null or balance == null or not caster.is_active():
		_reject("no_rule_context")
		return null
	var start_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	if start_cell.x < 0:
		_reject("caster_off_board")
		return null
	if radius <= 0.0 or base_damage <= 0 or max_distance <= 0.0:
		_reject("no_rule_data")
		return null
	var legal_ends: Array[Vector2i] = SkillGeometryClass.endpoint_cells(start_cell, max_distance, grid)
	if not legal_ends.has(end_cell):
		_reject("invalid_endpoint")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	var centers: Array[Vector2] = SkillGeometryClass.sweep_checks(start_cell, end_cell)
	checks = centers.size()
	for center: Vector2 in centers:
		var cells: Array[Vector2i] = SkillGeometryClass.cells_in_circle(center, radius, grid)
		if cells.is_empty():
			continue
		var cell_set: Dictionary = {}
		for cell: Vector2i in cells:
			cell_set[cell] = true
		# 单位（所有其他活跃单位；不分敌我；不可被攻击者免疫）
		for raw: Variant in units:
			var unit: UnitState = raw as UnitState
			if unit == null or unit == caster or not unit.is_active():
				continue
			if unit.is_untargetable():
				continue
			var unit_cell: Vector2i = grid.get_cell_of(unit.unit_id)
			if unit_cell.x < 0 or not cell_set.has(unit_cell):
				continue
			var strike_dim: float = unit.attributes.get_final(AttributeSet.STRIKE_DIM)
			var armor_value: float = unit.attributes.get_final(AttributeSet.ARMOR)
			var damage: float = CombatDamageClass.final_damage(
				float(base_damage), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor)
			if damage <= 0.0:
				if CombatDamageClass.fully_absorbed_by_armor(
						float(base_damage), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor):
					events.append(BattleEvent.make(
						BattleEvent.Kind.ARMOR_BLOCKED, caster.unit_id, unit.unit_id, 0.0, "whirlwind", [], skill_label))
				continue
			var outcome: UnitState.DamageOutcome = unit.apply_damage(damage)
			hit_results.append({"kind": "unit", "unit_id": unit.unit_id, "damage": damage,
				"hp_damage": outcome.hp_damage})
			events.append(BattleEvent.make(
				BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, unit.unit_id, damage,
				"whirlwind", [], skill_label))
		# 靶标：按 cells 的行优先顺序遍历，保证事件顺序确定
		if targets != null:
			var target_amount: int = maxi(1, int(round(CombatDamageClass.output(
				float(base_damage), dmg_mul, dmg_plus))))
			for cell: Vector2i in cells:
				if not targets.has(cell):
					continue
				var destroyed: bool = targets.damage(cell, target_amount)
				hit_results.append({"kind": "target", "cell": cell, "damage": target_amount,
					"destroyed": destroyed})
				if destroyed:
					events.append(BattleEvent.make(
						BattleEvent.Kind.TARGET_DESTROYED, caster.unit_id, -1, float(target_amount),
						"target@%d,%d" % [cell.x, cell.y], [], skill_label))
	# 移动到终点（单位不阻挡；终点合法 = 无人占据；place_unit 会先清掉起点旧位置）
	if not grid.place_unit(caster.unit_id, end_cell):
		push_error("WhirlwindAction: 终点落位失败 %s" % str(end_cell))
		_reject("place_failed")
		return null
	events.append(BattleEvent.make(BattleEvent.Kind.MOVED, caster.unit_id))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("WhirlwindAction rejected: %s（caster=%s end=%s）" % [reason, str(caster), str(end_cell)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "whirlwind(u%d -> %s x%d)" % [
		caster.unit_id if caster != null else -1, str(end_cell), checks]
