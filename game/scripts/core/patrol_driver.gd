class_name PatrolDriver
extends RefCounted
## 逻辑层：装饰性巡逻（第二关的愚人众线列军）。
##
## 为什么不用 AI：线列军「只起到装饰作用，不会干扰阿廖莎的行动」——
## 它们不占行动轴、不开火、不寻敌，只是每大回合沿固定路线走几格。
## 所以它们是 scripted_idle 单位 + 一份路线数据，由本驱动按回合推进
## （不是第二套 AI，也不是地图专属分支：路线全在关卡数据里）。
##
## 不判定、不碰视图：只改 GridState 与单位格，视图由场景 sync_positions 收口。

var _grid: GridState = null
var _scenario: BattleScenario = null


func setup(p_grid: GridState, p_scenario: BattleScenario) -> void:
	_grid = p_grid
	_scenario = p_scenario


func has_routes() -> bool:
	if _scenario == null:
		return false
	for unit: UnitState in _scenario.units:
		if not _scenario.patrol_plan_of(unit.unit_id).is_empty():
			return true
	return false


## 每大回合推进一步：每个巡逻单位沿自己的路线走 min(stride, 剩余) 格。
## 被占/不可走的格子：停在那里并 push_warning（不许静默穿人）。
func advance() -> int:
	if _grid == null or _scenario == null:
		return 0
	var moved: int = 0
	for unit: UnitState in _scenario.units:
		if not unit.is_active():
			continue
		var plan: Dictionary = _scenario.patrol_plan_of(unit.unit_id)
		if plan.is_empty():
			continue
		var path: Array[Vector2i] = plan.get("path", []) as Array[Vector2i]
		if path.is_empty():
			continue
		var stride: int = maxi(1, int(plan.get("stride", 4)))
		var index: int = int(plan.get("index", 0))
		var steps: int = 0
		while steps < stride:
			var next_index: int = (index + 1) % path.size()
			var next_cell: Vector2i = path[next_index]
			var current: Vector2i = _grid.get_cell_of(unit.unit_id)
			if not _grid.is_inside(next_cell) or _grid.get_occupant(next_cell) >= 0:
				push_warning("PatrolDriver: u%d 的巡逻路线在 %s 被挡住，本回合停在这里"
					% [unit.unit_id, str(next_cell)])
				break
			if not _grid.place_unit(unit.unit_id, next_cell):
				push_warning("PatrolDriver: u%d 巡逻落格失败 %s" % [unit.unit_id, str(next_cell)])
				break
			index = next_index
			steps += 1
			moved += 1
			_scenario.set_patrol_index(unit.unit_id, index)
			if current == next_cell:
				break
	return moved
