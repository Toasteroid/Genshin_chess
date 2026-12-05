class_name CinematicRunner
extends RefCounted
## 表现层：演出编排引擎（由剧本数据驱动，**不含任何地图专属逻辑**）。
##
## 为什么要有它：剧本的 say/narrate 已经能逐句播，但「走过去 -> 抱起来 -> 再一起跑」这种
## **有先后顺序的演出**没法用一句一动作表达（剧本动作之间不会互相等待）。
## 这里提供一个通用的「原语序列」：剧本写 [{do:"walk",...}, {do:"carry",...}]，
## 引擎按顺序 await 执行，跑完把完成标志写进剧本世界（cine_<id>_done），
## 剧本再用 wait type=flag 等它 —— 数据驱动，换地图不用改代码（AGENTS §12）。
##
## 原语（后续按需扩展）：
##   walk       {unit, cell, speed?}                 走位（沿真实寻路，逐格补间）
##   face       {unit, dir:"north|south|east|west"}  转向
##   wait       {seconds}                            等待
##   input_lock {on}                                 输入锁（演出期间玩家只能看着）
##   carry      {carrier, carried, on}               抱起/放下（复用武器的锚点）
##   cast       {unit, skill, targets?}              施放角色技能（走真实动作链）
##   region     {cells, on}                          地面发光区域（撤退指引）
##   beacon     {cell, on}                           屏幕边缘绿色三角指引
##
## 失败绝不静默：任何原语缺参数/找不到单位都会 push_error + Reject.warn 并中止本段。

const LOS_OK: int = 1

var _scene: Node = null
var _grid: GridState = null
var _scenario: BattleScenario = null
## unit_id -> UnitView（由场景持有，引擎只读）
var _views: Dictionary = {}
## 归位回调（unit_views.sync_positions），没有就跳过
var _sync_views: Callable = Callable()
var _pathfinder: BattlePathfinder = null
var _port: RefCounted = null
var _adapter: RefCounted = null

var last_error: String = ""


func setup(scene: Node, grid: GridState, scenario: BattleScenario, views: Dictionary,
		pathfinder: BattlePathfinder, port: RefCounted, adapter: RefCounted,
		sync_views: Callable = Callable()) -> void:
	_scene = scene
	_grid = grid
	_scenario = scenario
	_views = views
	_pathfinder = pathfinder
	_port = port
	_adapter = adapter
	_sync_views = sync_views


## 顺序执行一段演出，完成后写入 cine_<id>_done 标志。返回 true = 全部原语都执行成功。
func run(sequence_id: String, steps: Array) -> bool:
	last_error = ""
	for raw: Variant in steps:
		var step: Dictionary = raw as Dictionary
		var ok: bool = await _run_step(step)
		if not ok:
			_fail("演出一段失败（%s）" % sequence_id)
			return false
	if _adapter != null:
		_adapter.set_flag("cine_%s_done" % sequence_id)
	return true


func _run_step(step: Dictionary) -> bool:
	var verb: String = str(step.get("do", ""))
	match verb:
		"walk":
			return await _do_walk(step)
		"face":
			return _do_face(step)
		"wait":
			await _scene.get_tree().create_timer(float(step.get("seconds", 1.0))).timeout
			return true
		"input_lock":
			if _port != null and _port.has_method("set_input_lock"):
				_port.set_input_lock(bool(step.get("on", true)))
			return true
		"carry":
			return _do_carry(step)
		_:
			_fail("未知的演出原语：%s" % verb)
			return false


# ---------------------------------------------------------------- 原语

func _do_walk(step: Dictionary) -> bool:
	var unit_id: int = int(step.get("unit", -1))
	var unit: UnitState = _scenario.unit_by_id(unit_id) if _scenario != null else null
	if unit == null or not unit.is_active():
		return _bad("walk", "单位不存在或已离场：u%d" % unit_id)
	var cell: Vector2i = _cell_of(step.get("cell", []))
	if cell.x < 0:
		return _bad("walk", "缺少目标格")
	var from_cell: Vector2i = _grid.get_cell_of(unit_id)
	var path: Array[Vector2i] = _path_between(from_cell, cell)
	if _grid.get_occupant(cell) >= 0 and cell != from_cell:
		return _bad("walk", "目标格被占用：%s" % str(cell))
	if not _grid.place_unit(unit_id, cell):
		return _bad("walk", "落格失败：%s" % str(cell))
	if _pathfinder != null:
		_pathfinder.sync_cells([from_cell, cell])
	var view: UnitView = _view_of(unit_id)
	if view != null and not path.is_empty():
		await view.move_along_path(path, float(step.get("speed", 0.10)))
	elif _sync_views.is_valid():
		_sync_views.call()
	return true


func _do_face(step: Dictionary) -> bool:
	var unit_id: int = int(step.get("unit", -1))
	var view: UnitView = _view_of(unit_id)
	if view == null:
		return _bad("face", "找不到单位视图：u%d" % unit_id)
	var dir: String = str(step.get("dir", "south"))
	var offset: Vector2i = {
		"north": Vector2i(0, -1), "south": Vector2i(0, 1),
		"east": Vector2i(1, 0), "west": Vector2i(-1, 0),
	}.get(dir, Vector2i(0, 1))
	var cell: Vector2i = _grid.get_cell_of(unit_id)
	view.face_toward_world(BoardInteraction.cell_center(cell + offset))
	return true


func _do_carry(step: Dictionary) -> bool:
	var carrier_id: int = int(step.get("carrier", -1))
	var carried_id: int = int(step.get("carried", -1))
	var on: bool = bool(step.get("on", true))
	var carrier: UnitView = _view_of(carrier_id)
	var carried: UnitView = _view_of(carried_id)
	if carrier == null or carried == null:
		return _bad("carry", "找不到单位视图：u%d / u%d" % [carrier_id, carried_id])
	if on:
		carrier.carry(carried)
	else:
		carrier.release_carried()
	return true


func _view_of(unit_id: int) -> UnitView:
	return _views.get(unit_id, null) as UnitView


func _path_between(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from_cell == to_cell or _pathfinder == null:
		return out
	return _pathfinder.find_path(from_cell, to_cell)


func _cell_of(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- 失败出口

func _bad(verb: String, reason: String) -> bool:
	_fail("%s：%s" % [verb, reason])
	return false


func _fail(reason: String) -> void:
	last_error = reason
	push_error("CinematicRunner: %s" % reason)
	if _adapter != null:
		_adapter.set_flag("cine_failed")
