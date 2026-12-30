class_name ThrowItemAction
extends BattleAction
## 逻辑层：通用远程投掷小道具（弹药由装备 grants 数据驱动，kind="throw"）。
##
## 规则（用户 2026-12-28 确认口径）：
##   · 射程 8：复用 SkillGeometry.cells_in_circle（以施法者地块中心为圆心、半径 8 的圆与地块有重叠）；
##   · 落点只能是「可站立/空格/已占用单位格」，不能投墙和障碍格（不可站立或 prop 格）；
##   · 3×3（area_radius=1）内所有活跃单位（不分敌我，含施法者）施加 grants.hediff 指定的 Hediff；
##     必中、不掷命中骰、不需要视线；
##   · 1 AP、不结束回合、消耗技能次数；AP/次数/数据来源全部来自装备 grants（不按技能名写死）。
##   · 空地格（没有活跃单位）的格子随 ACTION_PERFORMED.cells 交给表现层规则播地面特效（纯视觉）。
## 本类不认识 UI、不 await；状态只经 UnitState / ApEconomy 所有者。

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")

var thrower: UnitState = null
var target_cell: Vector2i = Vector2i(-1, -1)
var units: Array = []
var grid: GridState = null
var definition: HediffDefinition = null
var cost: ApEconomy.Cost = null
var events: Array = []
var range_tiles: float = 8.0
var area_radius: int = 1
var rejected_reason: String = ""
var affected_ids: Array[int] = []
var ground_cells: Array[Vector2i] = []
var _done: bool = false


func _init(
	p_thrower: UnitState,
	p_target_cell: Vector2i,
	p_units: Array,
	p_grid: GridState,
	p_definition: HediffDefinition,
	p_skill_id: StringName,
	p_cost: ApEconomy.Cost,
	p_events: Array = [],
	p_range: float = 8.0,
	p_area_radius: int = 1
) -> void:
	thrower = p_thrower
	target_cell = p_target_cell
	units = p_units
	grid = p_grid
	definition = p_definition
	skill_id = p_skill_id
	cost = p_cost if p_cost != null else ApEconomy.minor_action_cost()
	events = p_events
	range_tiles = p_range
	area_radius = maxi(0, p_area_radius)


## 可投掷落点：圆与格相交（复用技能几何唯一真相）且可站立/空格/已占用单位格；排除墙/障碍 prop。
static func target_cells(origin: Vector2i, p_range: float, p_grid: GridState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if p_grid == null or p_range <= 0.0:
		return out
	for cell: Vector2i in SkillGeometryClass.cells_in_circle(
			Vector2(float(origin.x), float(origin.y)), p_range, p_grid):
		if not p_grid.is_terrain_walkable(cell) or p_grid.is_prop(cell):
			continue
		out.append(cell)
	return out


## 3×3（area_radius=1）区域格：行优先 y/x；落点靠边时只取地图内格子。
static func area_cells(center: Vector2i, p_radius: int, p_grid: GridState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if p_grid == null:
		return out
	var r: int = maxi(0, p_radius)
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var cell: Vector2i = center + Vector2i(dx, dy)
			if p_grid.is_inside(cell):
				out.append(cell)
	return out


func step() -> InterruptContext:
	if _done:
		return null
	_done = true
	var reason: String = reject_reason()
	if not reason.is_empty():
		_emit_reject(reason)
		complete()
		return null
	thrower.spend_ap(cost)
	thrower.consume_skill_use(skill_id)
	var area: Array[Vector2i] = area_cells(target_cell, area_radius, grid)
	var occupied: Dictionary = {}
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.is_active():
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0 or not area.has(cell):
			continue
		occupied[cell] = true
		unit.apply_hediff(definition)
		affected_ids.append(unit.unit_id)
	for cell: Vector2i in area:
		if not occupied.has(cell):
			ground_cells.append(cell)
	if events != null:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, thrower.unit_id, -1,
			float(affected_ids.size()), "skill:" + str(skill_id), ground_cells))
	complete()
	return InterruptContext.make(
		InterruptContext.Point.ACTION_END, thrower.unit_id,
		Vector2i(-1, -1), Vector2i(-1, -1), -1)


## 为空表示可以执行；否则是**可读的中文原因**（UI 拒绝与动作层共用同一套判定）。
func reject_reason() -> String:
	if thrower == null:
		return "no_thrower"
	if grid == null:
		return "no_grid"
	if definition == null:
		return "no_hediff"
	if not thrower.is_active():
		return "thrower_inactive"
	var origin: Vector2i = grid.get_cell_of(thrower.unit_id)
	if origin.x < 0:
		return "thrower_off_board"
	if target_cell.x < 0 or not grid.is_inside(target_cell):
		return "target_out_of_bounds"
	if not grid.is_terrain_walkable(target_cell) or grid.is_prop(target_cell):
		return "target_not_standable"
	if range_tiles <= 0.0 or not SkillGeometryClass.circle_hits_cell(
			Vector2(float(origin.x), float(origin.y)), target_cell, range_tiles):
		return "target_out_of_range"
	if skill_id != &"" and thrower.skill_uses_left(skill_id) <= 0:
		return "no_uses_left"
	if not ApEconomy.can_purchase(thrower.get_ap(), cost):
		return "no_ap"
	return ""


func _emit_reject(reason: String) -> void:
	if events == null:
		return
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		thrower.unit_id if thrower != null else -1,
		-1, 0.0, "rejected:" + reason))


func interrupt_unit_id() -> int:
	return thrower.unit_id if thrower != null else -1


func interrupt_motive() -> float:
	if thrower == null:
		return 0.0
	return thrower.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "throw(%s, %s, %s)" % [
		str(skill_id),
		str(target_cell),
		definition.id if definition != null else "-"]
