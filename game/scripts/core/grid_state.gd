class_name GridState
extends RefCounted
## 逻辑层：棋盘状态的唯一所有者（AGENTS.md §8.3）。
##
## 职责边界：
##   本类拥有「格子类型」与「格子占用」两份状态，并提供全部修改入口。
##   其他脚本只能通过方法读写，不得直接访问字段。
##
## 不属于本类的状态（各有其他所有者）：
##   单位 HP / AP / WILL / Hediff 列表 -> 单位状态所有者
##   回合阶段 / 行动顺序              -> TurnManager
##
## 全字段可序列化（C2：战斗中可以存档）。


var _grid_size: Vector2i = Vector2i(20, 20)
## Vector2i -> int（CellKind.Type），稀疏存储，未登记的格子视为 OPEN
var _cell_kinds: Dictionary = {}
## Vector2i -> int（局内全局 ID）
var _occupants: Dictionary = {}
## int（局内全局 ID）-> Vector2i
var _unit_cells: Dictionary = {}
## Vector2i -> bool：门是否打开。门格同时登记在 _cell_kinds 里（OPEN / 关闭时的 kind）
var _doors: Dictionary = {}
## Vector2i -> int：关门时恢复的 CellKind
var _door_closed_kinds: Dictionary = {}
## Vector2i -> true：家具 footprint。占格用于「出生点不能刷在家具里」，不等于不可通行。
var _prop_cells: Dictionary = {}
## 多格预留（ARCHITECTURE.md §9）：unit_id -> Array[Vector2i]（占格集合）。
## 1×1 单位由 place_unit 记成 [cell]；没有条目时 get_cells_of 按 [_unit_cells[id]] 退化。
## 多格落位入口（place_unit_cells）与占用写入尚未实现 —— 只留数据口，见 §9.3。
var _footprints: Dictionary = {}
## 占位/地形变更的脏格（审计后第 51 轮）：非 MoveAction 的位移（盾击/暴风的 Displacement、恐惧/嘲讽的强制移动）
## 直接 grid.remove_unit / place_unit —— 不通知任何寻路器。这里把改过的格记下来，
## BattlePathfinder 在 find_path 前惰性 flush，避免 A* 固体过期（旧格「已空仍 solid」/新格「被占仍可走」）。
var _dirty_cells: Dictionary = {}

## 门开合状态变化（唯一所有者是 GridState；MapView / HUD 只订阅）
signal door_state_changed(cell: Vector2i, is_open: bool)
## 全身掩体被打碎（第六章【破坏打击】；逻辑与视觉的唯一通知口，MapView 订阅后擦贴图）
signal cover_destroyed(cell: Vector2i)


# ---------------------------------------------------------------- 尺寸

func get_grid_size() -> Vector2i:
	return _grid_size


func set_grid_size(size: Vector2i) -> void:
	if size.x <= 0 or size.y <= 0:
		push_error("GridState: 非法棋盘尺寸 %s" % str(size))
		return
	_grid_size = size


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _grid_size.x and cell.y < _grid_size.y


func _mark_dirty(cell: Vector2i) -> void:
	_dirty_cells[cell] = true


## 取走「自上次取走以来改过占用/地形的格」（消费式；寻路器在查询前调用它刷新自己的 A* 固体）。
func take_dirty_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for raw: Variant in _dirty_cells.keys():
		out.append(raw as Vector2i)
	_dirty_cells.clear()
	return out


# ---------------------------------------------------------------- 格子类型

func get_cell_kind(cell: Vector2i) -> int:
	if not _cell_kinds.has(cell):
		return CellKind.Type.OPEN
	return int(_cell_kinds[cell])


# ---------------------------------------------------------------- 门

## 登记一扇关闭的门：初始 kind 由声明表决定（全身掩体）。
func set_door(cell: Vector2i, closed_kind: int) -> bool:
	if not is_inside(cell):
		push_error("GridState: 门越界 %s" % str(cell))
		return false
	if not CellKind.is_valid(closed_kind) or closed_kind == CellKind.Type.OPEN:
		push_error("GridState: 门的关闭 kind 非法 %d" % closed_kind)
		return false
	_doors[cell] = false
	_door_closed_kinds[cell] = closed_kind
	set_cell_kind(cell, closed_kind)
	return true


func is_door(cell: Vector2i) -> bool:
	return _doors.has(cell)


func is_door_open(cell: Vector2i) -> bool:
	return bool(_doors.get(cell, false))


## 切换门状态。只允许已登记的门；返回是否成功。
func set_door_open(cell: Vector2i, is_open: bool) -> bool:
	if not _doors.has(cell):
		push_error("GridState: 这不是门格 %s" % str(cell))
		return false
	_doors[cell] = is_open
	set_cell_kind(cell, CellKind.Type.OPEN if is_open else int(_door_closed_kinds[cell]))
	door_state_changed.emit(cell, is_open)
	return true


func mark_prop(cell: Vector2i) -> void:
	if is_inside(cell):
		_prop_cells[cell] = true


func is_prop(cell: Vector2i) -> bool:
	return _prop_cells.has(cell)


## 擦掉一格的「有家具」标记（靶子被打掉后调用；通行语义由地形/墙层决定，不在这里改）。
func clear_prop(cell: Vector2i) -> void:
	_prop_cells.erase(cell)


func door_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _doors.keys():
		out.append(cell)
	return out


# ---------------------------------------------------------------- 格子类型

func set_cell_kind(cell: Vector2i, kind: int) -> void:
	if not is_inside(cell):
		push_error("GridState: 格子越界 %s" % str(cell))
		return
	if not CellKind.is_valid(kind):
		push_error("GridState: 非法格子类型 %d" % kind)
		return
	if kind == CellKind.Type.OPEN:
		_cell_kinds.erase(cell)
	else:
		_cell_kinds[cell] = kind
	_mark_dirty(cell)


## 打碎一格「全身掩体」（IMPASSABLE_COVER，且不是门）：唯一写入口。
## 只接受全身掩体；门、半身掩体、纯障碍（BLOCKER）都不可打碎。失败必须返回 false 并留日志（不静默）。
func break_cover(cell: Vector2i) -> bool:
	if not is_inside(cell):
		push_error("GridState: 破坏掩体越界 %s" % str(cell))
		return false
	if is_door(cell):
		return false
	if get_cell_kind(cell) != CellKind.Type.IMPASSABLE_COVER:
		return false
	set_cell_kind(cell, CellKind.Type.OPEN)
	clear_prop(cell)
	cover_destroyed.emit(cell)
	return true


## 该格地形是否可以站人（不考虑单位占用）。
func is_terrain_walkable(cell: Vector2i) -> bool:
	if not is_inside(cell):
		return false
	return not CellKind.blocks_movement(get_cell_kind(cell))


## 该格是否阻挡视线。供 LineOfSight / CombatTargeting 的 Callable 使用。
func is_los_blocking(cell: Vector2i) -> bool:
	if not is_inside(cell):
		return true
	return CellKind.blocks_los(get_cell_kind(cell))


## 供 CombatTargeting 使用的格子类型查询（Callable 目标）。
func cell_kind_at(cell: Vector2i) -> int:
	return get_cell_kind(cell)


# ---------------------------------------------------------------- 占用

func get_occupant(cell: Vector2i) -> int:
	if not _occupants.has(cell):
		return -1
	return int(_occupants[cell])


func get_cell_of(unit_id: int) -> Vector2i:
	if not _unit_cells.has(unit_id):
		return Vector2i(-1, -1)
	return _unit_cells[unit_id] as Vector2i


func has_unit(unit_id: int) -> bool:
	return _unit_cells.has(unit_id)


## 多格预留（ARCHITECTURE.md §9.2）：单位占据的格子集合（只读副本）。
## 1×1 单位 = [get_cell_of(unit_id)]（现有语义的退化情形）；不在场 → 空数组。
func get_cells_of(unit_id: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _unit_cells.has(unit_id):
		return out
	var ranged: Array = _footprints.get(unit_id, []) as Array
	if ranged.is_empty():
		out.append(_unit_cells[unit_id] as Vector2i)
		return out
	for raw: Variant in ranged:
		if raw is Vector2i:
			out.append(raw)
	return out


## 多格预留（ARCHITECTURE.md §9.1）：登记单位的占格集合。锚点必须在集合内、格子必须在图内。
## 注意：本入口只登记 footprint；**多格的占用写入（_occupants 逐格登记）留给 place_unit_cells**（尚未实现）。
## 返回 false = 没登记（调用方负责报错，与 place_unit 同风格）。
func set_footprint(unit_id: int, cells: Array) -> bool:
	if not _unit_cells.has(unit_id):
		return false
	var anchor: Vector2i = _unit_cells[unit_id] as Vector2i
	var out: Array[Vector2i] = []
	for raw: Variant in cells:
		if not (raw is Vector2i) or not is_inside(raw):
			return false
		out.append(raw)
	if out.is_empty() or not out.has(anchor):
		return false
	_footprints[unit_id] = out
	for cell2: Vector2i in out:
		_mark_dirty(cell2)
	return true


## 把一个单位放到某格。先清掉它原来的位置，并检查目标格是否被其他单位占用。
func place_unit(unit_id: int, cell: Vector2i) -> bool:
	if not is_inside(cell) or not is_terrain_walkable(cell):
		return false
	var existing: int = get_occupant(cell)
	if existing != -1 and existing != unit_id:
		return false
	remove_unit(unit_id)
	_occupants[cell] = unit_id
	_unit_cells[unit_id] = cell
	_footprints[unit_id] = [cell]   # 1×1：占格集合的退化情形（ARCHITECTURE.md §9）
	_mark_dirty(cell)
	return true


## 多格预留（ARCHITECTURE.md §9.3）：把单位放到一个占格集合（footprint）上 —— 逐格登记占用、锚点写 _unit_cells。
## 校验：每格在图内且可走、不与非自己的单位重叠、anchor 必须在 cells 里。失败返回 false（调用方负责报错，与 place_unit 同风格）。
func place_unit_cells(unit_id: int, cells: Array, anchor: Vector2i) -> bool:
	var wanted: Array[Vector2i] = []
	for raw: Variant in cells:
		if not (raw is Vector2i) or not is_inside(raw) or not is_terrain_walkable(raw):
			return false
		var existing: int = get_occupant(raw)
		if existing != -1 and existing != unit_id:
			return false
		wanted.append(raw)
	if wanted.is_empty() or not wanted.has(anchor):
		return false
	remove_unit(unit_id)
	for cell: Vector2i in wanted:
		_occupants[cell] = unit_id
	_unit_cells[unit_id] = anchor
	_footprints[unit_id] = wanted
	for cell2: Vector2i in wanted:
		_mark_dirty(cell2)
	return true


## 把一个单位从棋盘上移除（撤离 / 死亡）。
func remove_unit(unit_id: int) -> void:
	if not _unit_cells.has(unit_id):
		return
	var cell: Vector2i = _unit_cells[unit_id] as Vector2i
	_unit_cells.erase(unit_id)
	# 多格预留（ARCHITECTURE.md §9）：footprint 的每一格都要腾出来（1×1 时就是 cell 自己）
	var ranged: Array = _footprints.get(unit_id, []) as Array
	if _footprints.has(unit_id):
		_footprints.erase(unit_id)
	for raw: Variant in ranged:
		if raw is Vector2i and _occupants.has(raw) and int(_occupants[raw]) == unit_id:
			_occupants.erase(raw)
			_mark_dirty(raw as Vector2i)
	if _occupants.has(cell) and int(_occupants[cell]) == unit_id:
		_occupants.erase(cell)
	_mark_dirty(cell)


## 目标格能否被 mover 走入：地形可走 + 没有任何「阻挡中的」单位。
## occupant_blocks 由调用方提供（倒地者可被穿过，所以不能写死）。
func is_walkable_for(cell: Vector2i, mover_id: int, occupant_blocks: Callable) -> bool:
	if not is_terrain_walkable(cell):
		return false
	var occupant: int = get_occupant(cell)
	if occupant == -1 or occupant == mover_id:
		return true
	return not bool(occupant_blocks.call(occupant))


# ---------------------------------------------------------------- 序列化

## 存为纯 JSON 友好结构（Vector2i 拆成 [x, y]）。
func to_dict() -> Dictionary:
	var cells: Array = []
	for cell: Vector2i in _cell_kinds.keys():
		cells.append({"cell": [cell.x, cell.y], "kind": int(_cell_kinds[cell])})

	var doors: Array = []
	for cell: Vector2i in _doors.keys():
		doors.append({"cell": [cell.x, cell.y], "open": bool(_doors[cell]),
			"closed_kind": int(_door_closed_kinds[cell])})

	var prop_cells: Array = []
	for cell: Vector2i in _prop_cells.keys():
		prop_cells.append([cell.x, cell.y])

	var units: Array = []
	for unit_id: int in _unit_cells.keys():
		var cell: Vector2i = _unit_cells[unit_id] as Vector2i
		units.append({"unit_id": unit_id, "cell": [cell.x, cell.y]})

	# 多格预留（ARCHITECTURE.md §9）：只有非 1×1 的 footprint 才写（1×1 默认形状不变 → 现有存档/对拍不受影响）
	var footprints: Array = []
	for unit_id: int in _footprints.keys():
		var ranged: Array = _footprints[unit_id] as Array
		if ranged.size() <= 1:
			continue
		var cells_out: Array = []
		for raw: Variant in ranged:
			if raw is Vector2i:
				cells_out.append([raw.x, raw.y])
		footprints.append({"unit_id": unit_id, "cells": cells_out})

	var out: Dictionary = {
		"grid_size": [_grid_size.x, _grid_size.y],
		"cells": cells,
		"props": prop_cells,
		"doors": doors,
		"units": units,
	}
	if not footprints.is_empty():
		out["footprints"] = footprints
	return out


func load_from_dict(data: Dictionary) -> bool:
	if not data.has("grid_size"):
		push_error("GridState: 存档缺少 grid_size")
		return false
	var size: Array = data["grid_size"] as Array
	_grid_size = Vector2i(int(size[0]), int(size[1]))
	_cell_kinds.clear()
	_prop_cells.clear()
	_doors.clear()
	_door_closed_kinds.clear()
	_occupants.clear()
	_unit_cells.clear()
	_footprints.clear()

	for entry: Dictionary in (data.get("cells", []) as Array):
		var coords: Array = entry["cell"] as Array
		_cell_kinds[Vector2i(int(coords[0]), int(coords[1]))] = int(entry["kind"])

	for entry: Variant in (data.get("props", []) as Array):
		var coords: Array = entry as Array
		if coords.size() == 2:
			_prop_cells[Vector2i(int(coords[0]), int(coords[1]))] = true

	for entry: Dictionary in (data.get("doors", []) as Array):
		var coords: Array = entry["cell"] as Array
		var door_cell: Vector2i = Vector2i(int(coords[0]), int(coords[1]))
		_doors[door_cell] = bool(entry.get("open", false))
		_door_closed_kinds[door_cell] = int(entry.get("closed_kind", CellKind.Type.IMPASSABLE_COVER))

	for entry: Dictionary in (data.get("units", []) as Array):
		var coords: Array = entry["cell"] as Array
		var cell: Vector2i = Vector2i(int(coords[0]), int(coords[1]))
		var unit_id: int = int(entry["unit_id"])
		_unit_cells[unit_id] = cell
		_occupants[cell] = unit_id

	# 多格预留（ARCHITECTURE.md §9）：footprints 段可选（1×1 网格没有这一段）
	for entry: Dictionary in (data.get("footprints", []) as Array):
		var fid: int = int(entry.get("unit_id", -1))
		var foot_cells: Array[Vector2i] = []
		for raw_cell: Variant in (entry.get("cells", []) as Array):
			if raw_cell is Array and (raw_cell as Array).size() == 2:
				foot_cells.append(Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1])))
		if fid >= 0 and not foot_cells.is_empty():
			_footprints[fid] = foot_cells

	return true


## 深拷贝，用于快照/回滚（只允许所有者生成）。
func duplicate_state() -> GridState:
	var copy: GridState = GridState.new()
	copy.load_from_dict(to_dict())
	return copy
