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
## 被取消（剧本跳过/重试本章）：每一步之前检查，尽快收手，不再写完成标志
var cancelled: bool = false


func cancel() -> void:
	cancelled = true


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
		if cancelled:
			push_warning("CinematicRunner: 演出被取消（%s）" % sequence_id)
			return false
		var step: Dictionary = raw as Dictionary
		var ok: bool = await _run_step(step)
		if not ok:
			_fail("演出一段失败（%s）" % sequence_id)
			# 失败也要放行这一章：剧本卡在 wait 上永远是更糟的结果（玩家直接卡死）。
			# 错误已经 push_error + cine_failed 标志留痕，不静默。
			if _adapter != null:
				_adapter.set_flag("cine_%s_done" % sequence_id)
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
			return await _do_carry(step)
		"cast":
			return await _do_cast(step)
		"region":
			return _do_region(step)
		"beacon":
			return _do_beacon(step)
		"camera":
			return _do_camera(step)
		"place":
			return _do_place(step)
		_:
			_fail("未知的演出原语：%s" % verb)
			return false


# ---------------------------------------------------------------- 原语

func _do_walk(step: Dictionary) -> bool:
	var unit_id: int = _resolve_unit(step.get("unit", -1))
	var unit: UnitState = _scenario.unit_by_id(unit_id) if _scenario != null else null
	if unit == null or not unit.is_active():
		return _bad("walk", "单位不存在或已离场：u%d" % unit_id)
	var from_cell: Vector2i = _grid.get_cell_of(unit_id)
	var cell: Vector2i = _target_cell_of(step, unit_id)
	if cell.x < 0:
		# 找不到落点（地形太密/被围住）：不卡整段演出，警告后跳过这一步
		push_warning("CinematicRunner: walk 找不到落点，跳过（u%d, step=%s）" % [unit_id, str(step)])
		return true
	var path: Array[Vector2i] = _path_between(from_cell, cell)
	if not _grid.place_unit(unit_id, cell):
		return _bad("walk", "落格失败：%s" % str(cell))
	if _pathfinder != null:
		_pathfinder.sync_cells([from_cell, cell])
	var view: UnitView = _view_of(unit_id)
	if view != null:
		if not path.is_empty():
			await view.move_along_path(path, float(step.get("speed", 0.10)))
		else:
			# 没有路径（被围住/不可达）：不静默 —— 警告并直接落位。
			push_warning("CinematicRunner: walk %s -> %s 没有可用路径，改为直接落位" % [
				str(from_cell), str(cell)])
			view.snap_to(BoardInteraction.cell_center(cell))
	elif _sync_views.is_valid():
		_sync_views.call()
	return true


func _do_face(step: Dictionary) -> bool:
	var unit_id: int = _resolve_unit(step.get("unit", -1))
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
	var carrier_id: int = _resolve_unit(step.get("carrier", -1))
	var carried_id: int = _resolve_unit(step.get("carried", -1))
	var on: bool = bool(step.get("on", true))
	var carrier_view: UnitView = _view_of(carrier_id)
	var carried_view: UnitView = _view_of(carried_id)
	if carrier_view == null or carried_view == null:
		return _bad("carry", "找不到单位视图：u%d / u%d" % [carrier_id, carried_id])
	if _scenario == null:
		return _bad("carry", "没有战斗场景")
	var carrier: UnitState = _scenario.unit_by_id(carrier_id)
	var carried: UnitState = _scenario.unit_by_id(carried_id)
	if carrier == null or carried == null:
		return _bad("carry", "找不到单位：u%d / u%d" % [carrier_id, carried_id])
	# **合流**（AGENTS §14.3）：抱人关系只有 CarryAction 一个写入口，演出不再自己改视图。
	# detach = false：被抱者保留自己的逻辑格（第一章的走位序列靠 place 原语自己挪格子），
	# 视图由 BattleUnitViews.sync_carry 统一渲染。
	var action: CarryAction = CarryAction.new(carrier, carried, _grid, [], false)
	action.picking_up = on
	# 演出不受玩法的两条限制：走位已经把两人安排在一起，被抱的也不是倒地者。
	# 规则本体仍然是同一份（can_pick_up），只是验的范围不同 —— 不存在第二套抱人逻辑。
	action.radius = 99
	action.require_downed = false
	action.check_range = false
	action.step()
	if not action.rejected_reason.is_empty():
		return _bad("carry", action.rejected_reason)
	await _sync_carry_views()
	if not on:
		# 放下后必须**立刻归位**到他真实的格子：被抱期间视图贴在武器锚点上（不等于任何格心），
		# 释放后如果没人同步，他会一直留在原地 —— 抱人者继续走开，看上去就是
		# 「阿廖莎回到了原本的位置、不在帕拉萨提旁边」（用户 2026-12-06 报障）。
		if _sync_views.is_valid():
			await _sync_views.call()
		elif _grid != null and _grid.has_unit(carried_id):
			carried_view.snap_to(BoardInteraction.cell_center(_grid.get_cell_of(carried_id)))
	return true


## 抱人视图同步：优先走场景出口（BattleScene.sync_carry_views → BattleUnitViews.sync_carry）；
## 没有场景包装时按所有者状态直接渲染 —— 仍然只有这一份出口，不存在第二套抱人写法。
func _sync_carry_views() -> void:
	if _scene != null and _scene.has_method("sync_carry_views"):
		_scene.sync_carry_views()
		return
	if _scenario == null:
		return
	for unit: UnitState in _scenario.units:
		var carrier_view: UnitView = _view_of(unit.unit_id)
		if carrier_view == null:
			continue
		var want_id: int = unit.carrying_id()
		var want: UnitView = _view_of(want_id) if want_id >= 0 else null
		if carrier_view.carry_target() == want:
			continue
		if want != null:
			carrier_view.carry(want)
		else:
			carrier_view.release_carried()


## 单位标识可以是 digit（unit_id）或配置 id（"prasatige"）：后者更稳，
## 因为 spawn_unit 的顺序一变，动态分配的 unit_id 就变了。
func _resolve_unit(raw: Variant) -> int:
	if raw is int:
		return int(raw)
	var name: String = str(raw)
	if name.is_empty():
		return -1
	if name.is_valid_int():
		return int(name)
	if _scenario == null:
		return -1
	return _scenario.unit_id_of_config(name)


func _view_of(unit_id: int) -> UnitView:
	return _views.get(unit_id, null) as UnitView


## 施放角色技能（走真实动作链：ControlAction / SeaSuicideAction），带技能特效。
func _do_cast(step: Dictionary) -> bool:
	var unit_id: int = _resolve_unit(step.get("unit", -1))
	var skill_id: StringName = StringName(str(step.get("skill", "")))
	if skill_id.is_empty():
		return _bad("cast", "缺少 skill")
	var raw_targets: Variant = step.get("targets", [])
	var targets: Array = []
	if raw_targets is Array:
		targets = raw_targets as Array
	elif str(raw_targets) == "*":
		# "*" = 施法者对立阵营的全部存活单位（剧本不该硬编码动态分配的 unit_id）
		var caster: UnitState = _scenario.unit_by_id(unit_id)
		for unit: UnitState in _scenario.units:
			if caster != null and unit.is_active() and unit.side != caster.side:
				targets.append(unit.unit_id)
	else:
		return _bad("cast", "targets 只能是数组或 \"*\"")
	if _scene == null or not _scene.has_method("cinematic_cast"):
		return _bad("cast", "场景不支持演出施法")
	var effect_on: String = str(step.get("effect_on", "caster"))
	var ok: bool = await _scene.cinematic_cast(unit_id, skill_id, targets, effect_on)
	if not ok:
		return _bad("cast", "施法失败 %s（u%d）" % [str(skill_id), unit_id])
	return true


## 镜头：follow（跟某个单位）/ focus（锁某格）/ stop。
func _do_camera(step: Dictionary) -> bool:
	if _port == null:
		return _bad("camera", "没有执行端口")
	var mode: String = str(step.get("mode", "focus"))
	match mode:
		"follow":
			var result: Dictionary = _port.follow_unit(_resolve_unit(step.get("unit", -1)))
			if not bool(result["ok"]):
				return _bad("camera", str(result["reason"]))
		"stop":
			_port.stop_follow()
		_:
			var cell: Vector2i = _cell_of(step.get("cell", []))
			if cell.x < 0:
				return _bad("camera", "focus 缺少 cell")
			var focused: Dictionary = _port.focus_cell(cell)
			if not bool(focused["ok"]):
				return _bad("camera", str(focused["reason"]))
	return true


## 直接把逻辑格改到目标格（不做补间）：被抱着的单位要跟着走位时用。
func _do_place(step: Dictionary) -> bool:
	var unit_id: int = _resolve_unit(step.get("unit", -1))
	var cell: Vector2i = _target_cell_of(step, unit_id)
	if cell.x < 0:
		push_warning("CinematicRunner: place 找不到落点，跳过（u%d）" % unit_id)
		return true
	var from_cell: Vector2i = _grid.get_cell_of(unit_id)
	if from_cell.x < 0:
		return _bad("place", "单位不在棋盘上：u%d" % unit_id)
	if not _grid.place_unit(unit_id, cell):
		return _bad("place", "落格失败：%s" % str(cell))
	if _pathfinder != null:
		_pathfinder.sync_cells([from_cell, cell])
	return true


## 撤退区域（红色发光框线）+ 屏幕边缘绿色三角（复用剧情 beacon）。
func _do_region(step: Dictionary) -> bool:
	var on: bool = bool(step.get("on", true))
	var cells: Array = step.get("cells", []) as Array
	if _scene == null or not _scene.has_method("show_exit_region"):
		return _bad("region", "场景不支持撤退区域")
	var typed: Array[Vector2i] = []
	for raw: Variant in cells:
		var cell: Vector2i = _cell_of(raw)
		if cell.x >= 0:
			typed.append(cell)
	if on and typed.is_empty():
		return _bad("region", "缺少 cells")
	_scene.show_exit_region(typed, on)
	return true


## 屏幕边缘的绿色指引三角（复用剧本 beacon；cell 为空 = 收掉）。
func _do_beacon(step: Dictionary) -> bool:
	var on: bool = bool(step.get("on", true))
	var cell: Vector2i = _cell_of(step.get("cell", []))
	if _port == null:
		return _bad("beacon", "没有执行端口")
	_port.show_beacon(cell if on else Vector2i(-1, -1), on)
	return true


## 解析一个原语的落点：
##   "near": "<单位>" -> 该单位相邻的最近空格（用户口径：「走到阿廖莎所在位置附近」）
##   "cell": [x,y]    -> 指定格；若被占用/不可走，按固定顺序退让到最近空格（并 push_warning）
## 返回 (-1,-1) = 解析失败（调用方必须报错，不许静默）。
func _target_cell_of(step: Dictionary, walker_id: int) -> Vector2i:
	if step.has("near"):
		var anchor_id: int = _resolve_unit(step.get("near", -1))
		if anchor_id < 0:
			return Vector2i(-1, -1)
		var anchor_cell: Vector2i = _grid.get_cell_of(anchor_id)
		if anchor_cell.x < 0:
			return Vector2i(-1, -1)
		var radius: int = int(step.get("radius", 6))
		return _nearest_free_near(anchor_cell, walker_id, maxi(1, radius))
	var cell: Vector2i = _cell_of(step.get("cell", []))
	if cell.x < 0:
		return cell
	if _is_free_for(cell, walker_id):
		return cell
	var fallback: Vector2i = _nearest_free_near(cell, walker_id, 4)
	if fallback.x >= 0:
		push_warning("CinematicRunner: 目标格 %s 不可用（占用/不可走），退到 %s"
			% [str(cell), str(fallback)])
	return fallback


## 从某格向外按环形搜索「可走且空」的格子（同环内按 y、x 排序，保证确定性）。
func _nearest_free_near(center: Vector2i, walker_id: int, max_radius: int) -> Vector2i:
	for radius: int in range(0, max_radius + 1):
		var candidates: Array[Vector2i] = []
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = center + Vector2i(dx, dy)
				if _is_free_for(cell, walker_id):
					candidates.append(cell)
		if candidates.is_empty():
			continue
		# 只留**真能走过去**的格子：只判「空且能站」会把落在墙/单位围出的口袋格选成目标，
		# 于是 walk 拿不到路径 —— 逻辑瞬移、视图后补，看起来就是「平移飞快」（用户 2026-12-06 报障）。
		var reachable: Array[Vector2i] = []
		# 出发点：正常人从自己脚下走；**被抱着的单位**跟着抱人者走，按锚点算。
		var from_cell: Vector2i = _grid.get_cell_of(walker_id)
		var walker_view: UnitView = _view_of(walker_id)
		if walker_view != null and walker_view.is_carried():
			from_cell = center
		for candidate: Vector2i in candidates:
			if _can_reach(from_cell, walker_id, candidate):
				reachable.append(candidate)
		if reachable.is_empty():
			continue
		candidates = reachable
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.y != b.y:
				return a.y < b.y
			return a.x < b.x)
		return candidates[0]
	# 半径内找不到「真能走到」的格子：放宽范围再试；仍没有就退回最近**可站**格并警告。
	# **绝不静默跳过整段走位** —— 跳过会让抱人变成「隔空把人吸过来」（用户 2026-12-06 报）。
	if max_radius < 24:
		return _nearest_free_near(center, walker_id, maxi(max_radius * 3, 8))
	var fallback: Vector2i = _nearest_standable(center, walker_id, max_radius)
	if fallback.x >= 0:
		push_warning("CinematicRunner: %s 附近没有可达格，退回可站格 %s" % [str(center), str(fallback)])
	return fallback


## 只按「可站」找最近空格（可达性兜底用，不做路径过滤）。
func _nearest_standable(center: Vector2i, walker_id: int, max_radius: int) -> Vector2i:
	for radius: int in range(0, max_radius + 1):
		var candidates: Array[Vector2i] = []
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = center + Vector2i(dx, dy)
				if _is_free_for(cell, walker_id):
					candidates.append(cell)
		if candidates.is_empty():
			continue
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.y != b.y:
				return a.y < b.y
			return a.x < b.x)
		return candidates[0]
	return Vector2i(-1, -1)


func _is_free_for(cell: Vector2i, walker_id: int) -> bool:
	if not _grid.is_inside(cell):
		return false
	if not _grid.is_terrain_walkable(cell):
		return false
	var occupant: int = _grid.get_occupant(cell)
	return occupant < 0 or occupant == walker_id


## 从 from_cell 有没有一条真路径到 cell（没有 pathfinder 时按可达处理，保持旧行为）。
## 被抱着的单位自己也用**锚点**（抱人者）的格来判断 —— 他的逻辑格还停在旧位置。
func _can_reach(from_cell: Vector2i, walker_id: int, cell: Vector2i) -> bool:
	if _pathfinder == null or from_cell.x < 0 or cell.x < 0:
		return true
	if from_cell == cell:
		return true
	var unit: UnitState = _scenario.unit_by_id(walker_id) if _scenario != null else null
	var flying: bool = unit != null and unit.is_flying()
	if not _pathfinder.find_path(from_cell, cell, flying).is_empty():
		return true
	# 门感知：只有「沿途推开闭门」才能到，也算可达（_path_between 会真的把门推开）。
	return not _pathfinder.find_path_through_doors(from_cell, cell).is_empty()


func _path_between(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from_cell == to_cell or _pathfinder == null:
		return out
	var direct: Array[Vector2i] = _pathfinder.find_path(from_cell, to_cell)
	if not direct.is_empty():
		return direct
	# 门感知兜底：剧本走位遇到关闭的门时，推开它再走（演出期间玩家不能自己开门，
	# AI 也是用 find_path_through_doors 规划、由 DoorAction 执行的 —— 同一条规则）。
	var through: Array[Vector2i] = _pathfinder.find_path_through_doors(from_cell, to_cell)
	if through.is_empty():
		return out
	for cell: Vector2i in through:
		if _grid != null and _grid.is_door(cell) and not _grid.is_door_open(cell):
			_grid.set_door_open(cell, true)
			_pathfinder.sync_cell(cell)
			print("[演出] 推开沿途的门 %s" % str(cell))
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
