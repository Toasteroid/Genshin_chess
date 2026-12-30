class_name IgniteAction
extends BattleAction
## 敌方【纵火狂】：底层逻辑是一次「喷火枪远程射击」——自身正前方 3 格内所有单位（不分敌我）
## 逐个按正常远程命中链判定（距离曲线 × (1 - 总闪避)，含 DEF/掩体/最终闪避/飞行与命中方乘数，
## 与 AttackResolver.ranged_hit_breakdown 同一公式），命中者获得「燃烧」。
## 燃烧数值全部在 data/hediffs/burning.json。

var caster: UnitState
var grid: GridState
var units: Array = []
var direction: Vector2i = Vector2i.ZERO
var definition: HediffDefinition
var cost: ApEconomy.Cost
var rng
var balance: CombatBalance = null
var events: Array = []
var cooldown: int = 0
var rejected_reason: String = ""
var hit_ids: Array[int] = []


func _init(
	p_caster: UnitState,
	p_grid: GridState,
	p_units: Array,
	p_direction: Vector2i,
	p_definition: HediffDefinition,
	p_cost: ApEconomy.Cost,
	p_rng,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0,
	p_balance: CombatBalance = null
) -> void:
	caster = p_caster
	grid = p_grid
	units = p_units
	direction = p_direction
	definition = p_definition
	cost = p_cost
	rng = p_rng
	balance = p_balance if p_balance != null else CombatBalance.load_from()
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown


func step() -> InterruptContext:
	if caster == null or grid == null or definition == null or rng == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if direction == Vector2i.ZERO:
		_reject("no_direction")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	var origin: Vector2i = grid.get_cell_of(caster.unit_id)
	var forward_cells: Array[Vector2i] = []
	for distance: int in range(1, 4):
		var cell: Vector2i = origin + direction * distance
		if not grid.is_inside(cell):
			break
		forward_cells.append(cell)
		for raw: Variant in units:
			var unit: UnitState = raw as UnitState
			if unit == null or not unit.is_active():
				continue
			if grid.get_cell_of(unit.unit_id) != cell:
				continue
			# 与 AttackResolver 同一份远程命中链：目标 DEF/掩体/最终闪避/飞行、攻击方命中乘数都参与。
			var hit: Dictionary = AttackResolver.ranged_hit_breakdown(
				caster, CombatTarget.for_unit(unit), origin, cell, false,
				Callable(grid, "cell_kind_at"), balance, 0.0, [])
			var chance: float = clampf(float(hit.get("shot_chance", 0.0)), 0.0, 1.0)
			# DeterministicRng 没有 randf()：必须走 roll_chance（它内部推进序列并记录 last_roll）。
			# 这里曾经裸调 rng.randf() —— 纵火狂一开火就把游戏打进调试器断点（真机 2026-12-05）。
			if rng.roll_chance(chance):
				unit.apply_hediff(definition)
				hit_ids.append(unit.unit_id)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	var ground_cells: Array[Vector2i] = ground_fx_cells(forward_cells, units, grid, definition)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(hit_ids.size()),
		"skill:ignite", ground_cells
	))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


## 正前方 3 格中哪些格要播「地块燃烧特效」：没有单位、或单位未获得/未带旧【燃烧】的格。
## 命中（已附加）或已带燃烧的单位由 Hediff 持续特效挂在小人身上，不再铺地块火焰。
## 抽成静态函数便于测试「未命中的单位格」分支（当前正前方 3 格在自由射程内命中率为 100%，
## 仍按规则区分，供目标闪避/未命中/规则变化时保持同一口径）。
static func ground_fx_cells(forward_cells: Array[Vector2i], p_units: Array, p_grid: GridState,
		p_definition: HediffDefinition) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if p_grid == null or p_definition == null:
		return out
	for cell: Vector2i in forward_cells:
		var unit_here: UnitState = null
		for raw: Variant in p_units:
			var unit: UnitState = raw as UnitState
			if unit != null and unit.is_active() and p_grid.get_cell_of(unit.unit_id) == cell:
				unit_here = unit
				break
		if unit_here != null and unit_here.has_hediff(p_definition.id):
			continue
		out.append(cell)
	return out


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "ignite(%s, %s)" % [definition.id if definition != null else "-", str(direction)]
