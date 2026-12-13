class_name ExtractionZone
extends RefCounted
## 逻辑层：撤离区（第二关救援）。
##
## 数据：关卡/地图 JSON 的 `extraction`（格子数组，7×7 = 49 格）。
## 规则：抱着幸存者走到撤离区格子上 —— 幸存者自动撤走（evacuate()），抱人者腾出手。
## 不判定胜负、不碰视图：场景只负责高亮与计数。

## 从关卡数据读撤离格（兼容 [[x,y],...] 与 {"cells": [...]}）
static func cells_from_level(level_data: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var raw: Variant = level_data.get("extraction", [])
	if raw is Dictionary:
		raw = (raw as Dictionary).get("cells", [])
	if not (raw is Array):
		return out
	for entry: Variant in (raw as Array):
		if entry is Array and (entry as Array).size() == 2:
			out.append(Vector2i(int((entry as Array)[0]), int((entry as Array)[1])))
	return out


## 这一格是不是撤离区（cells 为空 = 本关没有撤离区，永远 false）。
static func contains(cells: Array[Vector2i], cell: Vector2i) -> bool:
	for raw: Vector2i in cells:
		if raw == cell:
			return true
	return false


## 抱人者站到撤离格上时调用：把怀里的人撤走。返回被救的 unit_id（-1 = 什么都没发生）。
## 拒绝一律留痕（AGENTS §11）：抱人者不在撤离区 / 没抱人 / 怀里的人已经没了。
static func try_extract(carrier: UnitState, units: Array, cells: Array[Vector2i], cell: Vector2i) -> int:
	if carrier == null or carrier.carrying_id() < 0:
		return -1
	if not contains(cells, cell):
		return -1
	var carried: UnitState = null
	for unit: UnitState in units:
		if unit.unit_id == carrier.carrying_id():
			carried = unit
			break
	if carried == null:
		push_warning("ExtractionZone: 抱着的人不在场上了（u%d）" % carrier.carrying_id())
		carrier.set_carrying(-1)
		return -1
	carried.evacuate()
	carrier.set_carrying(-1)
	carried.set_carried_by(-1)
	carried.set_carried_from_cell(Vector2i(-1, -1))
	print("[撤离] u%d 把 u%d 送进撤离区（%s）" % [carrier.unit_id, carried.unit_id, str(cell)])
	return carried.unit_id
