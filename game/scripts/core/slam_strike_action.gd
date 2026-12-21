class_name SlamStrikeAction
extends BattleAction
## 安妮西娅【翔坠】落击（二段）：
## 蓄力后的下一个自己回合开始时，玩家在半径内选择落点（绿色虚线）；
## 点击后本动作：移动到落点 → 对相邻 8 格内所有单位（不分敌我）与靶标各结算一次必中 14 点近战伤害。
## 落点候选与攻击范围几何由静态函数 landing_cells / adjacent_cells 统一提供（UI 高亮与动作同源）。
## 无目标时仍会落地/移动（不吞二段）；攻击不耗 AP、不结束回合（落地后本回合继续可操作）。
## 事件：
##   MOVED（施法者移动到落点）
##   ACTION_PERFORMED slam_land / slam_hit（每个受击单位）/ slam_target（每个受击靶标）/ slam_no_target
##   DAMAGE_DEALT（unit=安妮西娅, other=目标, text="slam"）
##   TARGET_DESTROYED（text="target@x,y", tag=skill label；训练要求判定用）

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")
const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")

var caster: UnitState
var landing_cell: Vector2i = Vector2i(-1, -1)
var units: Array = []
var targets: TargetState = null
var grid: GridState = null
var balance: CombatBalance = null
var events: Array = []
var hit_results: Array[Dictionary] = []
var rejected_reason: String = ""
var _resolved: bool = false


func _init(
	p_caster: UnitState,
	p_landing_cell: Vector2i,
	p_units: Array,
	p_targets: TargetState,
	p_grid: GridState,
	p_balance: CombatBalance = null,
	p_events: Array = []
) -> void:
	caster = p_caster
	landing_cell = p_landing_cell
	units = p_units
	targets = p_targets
	grid = p_grid
	balance = p_balance
	events = p_events


## 可坠落地点：以 origin 为圆心、半径 radius 的圆与格相交区域内，可站立且无人占用的空格。
## 若完全无处可落（被围死/全占），回退到 origin（原地落地），保证二段永远不会被吞。
static func landing_cells(origin: Vector2i, radius: float, grid: GridState, p_targets: TargetState = null) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid == null or radius <= 0.0:
		return out
	for cell: Vector2i in SkillGeometryClass.cells_in_circle(Vector2(float(origin.x), float(origin.y)), radius, grid):
		if cell == origin:
			continue
		if not grid.is_terrain_walkable(cell):
			continue
		if grid.get_occupant(cell) >= 0:
			continue
		# 空格：不能落在靶标或家具道具上（靶子格同样不是可坠落地点）
		if grid.is_prop(cell) or (p_targets != null and p_targets.has(cell)):
			continue
		out.append(cell)
	if out.is_empty():
		out.append(origin)
	return out


## 相邻 8 格（不含中心；行优先 y/x，供攻击与测试共用）。
static func adjacent_cells(center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			out.append(center + Vector2i(dx, dy))
	return out


## AI/自动落地：在候选落点中选「相邻 8 格内单位+靶标数最多」的一格；同分取离起点更近、再行优先。
static func auto_landing_cell(origin: Vector2i, radius: float, p_units: Array, p_targets: TargetState, p_grid: GridState) -> Vector2i:
	var candidates: Array[Vector2i] = landing_cells(origin, radius, p_grid, p_targets)
	if candidates.is_empty():
		return origin
	var best_cell: Vector2i = candidates[0]
	var best_score: int = -1
	var best_dist: float = INF
	for cell: Vector2i in candidates:
		var score: int = 0
		for adj: Vector2i in adjacent_cells(cell):
			if p_grid.get_occupant(adj) >= 0:
				score += 1
			if p_targets != null and p_targets.has(adj):
				score += 1
		var dist: float = Vector2(cell - origin).length()
		if score > best_score or (score == best_score and dist < best_dist - 1e-9):
			best_score = score
			best_dist = dist
			best_cell = cell
	return best_cell


func step() -> InterruptContext:
	if _resolved:
		complete()
		return null
	_resolved = true
	if caster == null or grid == null or balance == null or not caster.has_delayed_strike():
		_reject("no_rule_context")
		return null
	var pending: Dictionary = caster.delayed_strike()
	var radius: float = float(pending.get("radius", 0.0))
	var base: int = int(pending.get("damage", 0))
	var label: String = str(pending.get("label", ""))
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	if origin.x < 0:
		_reject("caster_off_board")
		return null
	if radius <= 0.0 or base <= 0:
		_reject("no_rule_data")
		return null
	if not landing_cells(origin, radius, grid, targets).has(landing_cell):
		_reject("invalid_landing")
		return null
	# 先落地/移位再结算；清待结算状态（幂等）
	caster.clear_delayed_strike()
	caster.land()
	if not grid.place_unit(caster.unit_id, landing_cell):
		_reject("place_failed")
		return null
	events.append(BattleEvent.make(BattleEvent.Kind.MOVED, caster.unit_id))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, 0.0,
		"slam_land", [], label))

	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	var target_amount: int = maxi(1, int(round(CombatDamageClass.output(float(base), dmg_mul, dmg_plus))))
	for cell: Vector2i in adjacent_cells(landing_cell):
		# 靶标（先处理格子内可破坏物）
		if targets != null and targets.has(cell):
			var destroyed: bool = targets.damage(cell, target_amount)
			hit_results.append({"kind": "target", "cell": cell, "damage": target_amount,
				"destroyed": destroyed})
			if destroyed:
				events.append(BattleEvent.make(
					BattleEvent.Kind.TARGET_DESTROYED, caster.unit_id, -1, float(target_amount),
					"target@%d,%d" % [cell.x, cell.y], [], label))
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(target_amount),
				"slam_target", [], label))
		# 单位（所有其他活跃单位；不分敌我；不可被攻击者免疫）
		var occupant: int = grid.get_occupant(cell)
		if occupant < 0:
			continue
		var unit: UnitState = _unit_by_id(occupant)
		if unit == null or unit == caster or not unit.is_active() or unit.is_untargetable():
			continue
		var strike_dim: float = unit.attributes.get_final(AttributeSet.STRIKE_DIM)
		var armor_value: float = unit.attributes.get_final(AttributeSet.ARMOR)
		var damage: float = CombatDamageClass.final_damage(
			float(base), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor)
		if damage > 0.0:
			var outcome: UnitState.DamageOutcome = unit.apply_damage(damage)
			hit_results.append({"kind": "unit", "unit_id": unit.unit_id, "damage": damage,
				"hp_damage": outcome.hp_damage})
			events.append(BattleEvent.make(
				BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, unit.unit_id, damage,
				"slam", [], label))
		elif CombatDamageClass.fully_absorbed_by_armor(
				float(base), dmg_mul, dmg_plus, strike_dim, armor_value, balance.damage_floor):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ARMOR_BLOCKED, caster.unit_id, unit.unit_id, 0.0, "slam", [], label))
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, unit.unit_id, damage,
			"slam_hit", [], label))
	if hit_results.is_empty():
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, 0.0,
			"slam_no_target", [], label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _unit_by_id(unit_id: int) -> UnitState:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("SlamStrikeAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "slam_strike(u%d -> %s)" % [
		caster.unit_id if caster != null else -1, str(landing_cell)]
