class_name RetaliateAction
extends BattleAction
## 帕拉萨提【以牙还牙】：被攻击后，对攻击者及其周围 8 格内所有单位造成 1 点伤害（不分敌我，命中率 100%）。
## 由场景在攻击结算后触发（受击/被闪避都触发）。

var defender: UnitState
var attacker_cell: Vector2i
var grid: GridState
var units: Array = []
var events: Array = []
var damage: int = 1
var hit_ids: Array[int] = []


func _init(
	p_defender: UnitState, p_attacker_cell: Vector2i, p_grid: GridState,
	p_units: Array, p_events: Array = [], p_damage: int = 1
) -> void:
	defender = p_defender
	attacker_cell = p_attacker_cell
	grid = p_grid
	units = p_units
	events = p_events
	damage = p_damage


func step() -> InterruptContext:
	if defender == null or defender.is_gone() or grid == null:
		return null
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or unit.is_gone():
			continue
		# 投弹者自身不在"敌人及敌人周围 8 格"的目标集合里（否则近战敌人攻击时
			# 帕拉萨提会被自己的以牙还牙 1 点真实伤害打中，绕过护盾掉血）。
		if unit.unit_id == defender.unit_id:
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0 or BoardMetrics.chebyshev(cell, attacker_cell) > 1:
			continue
		unit.apply_direct_hp_loss(damage)
		hit_ids.append(unit.unit_id)
		events.append(BattleEvent.make(
			BattleEvent.Kind.DAMAGE_DEALT, defender.unit_id, unit.unit_id, float(damage), "retaliate"
		))
	complete()
	return null


func label() -> String:
	return "retaliate(u%d x%d)" % [defender.unit_id if defender != null else -1, hit_ids.size()]
