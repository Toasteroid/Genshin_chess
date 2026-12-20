class_name SlamStrikeAction
extends BattleAction
## 安妮西娅【翔坠】落击（公用延迟单体攻击的结算动作）：
## 在施法者的下一个自己回合开始前（BattleSession NEED_TURN_START 压栈，先于 TurnStartAction 执行）：
## 落地 → 在圆与方格相交（距离 < radius）的范围内选最近的 1 个目标（敌方单位优先 / 再靶标，同距按 ID/行优先）
## → 造成 1 次近战伤害（必中；攻方 DMGMUL/DMGPLUS → 守方 STRIKE_DIM → ARMOR → 下限；靶标直接扣 HP）。
## 先清待结算状态再结算（幂等）；无目标则只落地。

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")
const CombatDamageClass = preload("res://scripts/systems/combat/damage.gd")

var caster: UnitState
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
	p_units: Array,
	p_targets: TargetState,
	p_grid: GridState,
	p_balance: CombatBalance = null,
	p_events: Array = []
) -> void:
	caster = p_caster
	units = p_units
	targets = p_targets
	grid = p_grid
	balance = p_balance
	events = p_events


func step() -> InterruptContext:
	if _resolved:
		complete()
		return null
	_resolved = true
	if caster == null or grid == null or balance == null or not caster.has_delayed_strike():
		_reject("no_rule_context")
		return null
	var pending: Dictionary = caster.delayed_strike()
	caster.clear_delayed_strike()
	var radius: float = float(pending.get("radius", 0.0))
	var base: int = int(pending.get("damage", 0))
	var label: String = str(pending.get("label", ""))
	caster.land()
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, 0.0,
		"slam_land", [], label))
	var caster_cell: Vector2i = grid.get_cell_of(caster.unit_id)
	if caster_cell.x < 0:
		_reject("caster_off_board")
		return null
	if radius <= 0.0 or base <= 0:
		_reject("no_rule_data")
		return null
	var center: Vector2 = Vector2(caster_cell)
	# 最近目标：敌方单位（可被攻击）优先；再未破坏靶标
	var best_kind: String = ""
	var best_unit: UnitState = null
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_id: int = -1
	var best_distance: float = INF
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or unit == caster or not unit.is_active():
			continue
		if unit.side == caster.side:
			continue
		if not unit.can_be_targeted():
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		if not SkillGeometryClass.circle_hits_cell(center, cell, radius):
			continue
		var distance: float = SkillGeometryClass.point_rect_distance(center, cell)
		if _is_better(distance, "unit", unit.unit_id, cell, best_distance, best_kind, best_id, best_cell):
			best_kind = "unit"
			best_unit = unit
			best_cell = cell
			best_id = unit.unit_id
			best_distance = distance
	if targets != null:
		for raw_cell: Variant in targets.cells():
			if not (raw_cell is Vector2i):
				continue
			var cell: Vector2i = raw_cell as Vector2i
			if not SkillGeometryClass.circle_hits_cell(center, cell, radius):
				continue
			var distance: float = SkillGeometryClass.point_rect_distance(center, cell)
			if _is_better(distance, "target", -1, cell, best_distance, best_kind, best_id, best_cell):
				best_kind = "target"
				best_unit = null
				best_cell = cell
				best_id = -1
				best_distance = distance
	if best_kind.is_empty():
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, caster.unit_id, 0.0,
			"slam_no_target", [], label))
		complete()
		return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)
	var dmg_mul: float = caster.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = caster.attributes.get_final(AttributeSet.DMGPLUS)
	if best_kind == "unit":
		var target: UnitState = best_unit
		var damage: float = CombatDamageClass.final_damage(
			float(base), dmg_mul, dmg_plus,
			target.attributes.get_final(AttributeSet.STRIKE_DIM),
			target.attributes.get_final(AttributeSet.ARMOR),
			balance.damage_floor)
		if damage > 0.0:
			var outcome: UnitState.DamageOutcome = target.apply_damage(damage)
			hit_results.append({"kind": "unit", "unit_id": target.unit_id, "damage": damage,
				"hp_damage": outcome.hp_damage})
			events.append(BattleEvent.make(
				BattleEvent.Kind.DAMAGE_DEALT, caster.unit_id, target.unit_id, damage,
				"slam", [], label))
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, damage,
			"slam_hit", [], label))
	else:
		var amount: int = maxi(1, int(round(CombatDamageClass.output(float(base), dmg_mul, dmg_plus))))
		var destroyed: bool = targets.damage(best_cell, amount)
		hit_results.append({"kind": "target", "cell": best_cell, "damage": amount,
			"destroyed": destroyed})
		if destroyed:
			events.append(BattleEvent.make(
				BattleEvent.Kind.TARGET_DESTROYED, caster.unit_id, -1, float(amount),
				"target@%d,%d" % [best_cell.x, best_cell.y], [], label))
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(amount),
			"slam_target", [], label))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 同距：敌方单位优先于靶标；单位按 unit_id 升序；靶标按行优先（y 升序、x 升序）。
static func _is_better(
	distance: float, kind: String, unit_id: int, cell: Vector2i,
	best_distance: float, best_kind: String, best_id: int, best_cell: Vector2i
) -> bool:
	if best_kind.is_empty():
		return true
	if distance < best_distance - 1e-9:
		return true
	if absf(distance - best_distance) > 1e-9:
		return false
	if kind != best_kind:
		return kind == "unit"
	if kind == "unit":
		return unit_id < best_id
	if cell.y != best_cell.y:
		return cell.y < best_cell.y
	return cell.x < best_cell.x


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
	return "slam_strike(u%d)" % (caster.unit_id if caster != null else -1)
