class_name UnitPendingStrikes
extends RefCounted
## UnitState 的「待结算落弹」状态持有类（拆自 unit_state.gd，A1 拆分第一刀）。
## 唯一所有者仍是 UnitState：它持有本对象；外部只经 UnitState.add_area_strike / area_strikes / clear_area_strikes 读写。
## 这里只做数据搬运：登记 / 只读副本 / 存档结构 / 读档（含旧档单条 area_strike 的迁移读法）。

## 每个落弹区：{center: Vector2i, cells: Array, damage: int, label: String}，按登记顺序
var _zones: Array = []
## 延迟单体攻击（翔坠）：{radius: float, damage: int, label: String}（同属「待结算落弹」状态）
var _delayed: Dictionary = {}


func add(center: Vector2i, cells: Array, damage: int, label: String) -> void:
	_zones.append({"center": center, "cells": cells, "damage": damage, "label": label})


func is_empty() -> bool:
	return _zones.is_empty()


## 只读副本（表现层 / 测试 / 执行动作都读这一份）
func zones() -> Array:
	return _zones.duplicate(true)


func clear() -> void:
	_zones.clear()


func set_delayed(radius: float, damage: int, label: String) -> void:
	_delayed = {"radius": radius, "damage": damage, "label": label}


func has_delayed() -> bool:
	return not _delayed.is_empty()


func delayed() -> Dictionary:
	return _delayed.duplicate(true)


func clear_delayed() -> void:
	_delayed.clear()


## 读档：delayed_strike 段（新旧结构一致）
func load_delayed_from(data: Dictionary) -> void:
	_delayed.clear()
	var raw: Variant = data.get("delayed_strike", {})
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		var d: Dictionary = raw as Dictionary
		if float(d.get("radius", 0.0)) > 0.0 and int(d.get("damage", 0)) > 0:
			_delayed = {"radius": float(d.get("radius", 0.0)),
				"damage": int(d.get("damage", 0)), "label": str(d.get("label", ""))}


## 存档结构：Vector2i 拆成 [x, y]，每区一份
func to_list() -> Array:
	var out: Array = []
	for raw_zone: Variant in _zones:
		var zone: Dictionary = raw_zone as Dictionary
		var cells: Array = []
		for raw: Variant in (zone.get("cells", []) as Array):
			if raw is Vector2i:
				cells.append([raw.x, raw.y])
		var center: Vector2i = zone.get("center", Vector2i.ZERO)
		out.append({
			"center": [center.x, center.y],
			"cells": cells,
			"damage": int(zone.get("damage", 0)),
			"label": str(zone.get("label", "")),
		})
	return out


## 读档：新档案是 area_strikes 列表；旧档案（本次拆分之前）是单条 area_strike → 读成列表里的一条（数据迁移，不是并行模型）
func load_from(data: Dictionary) -> void:
	_zones.clear()
	var strikes_raw: Array = []
	if data.get("area_strikes", []) is Array:
		strikes_raw = data.get("area_strikes", []) as Array
	if strikes_raw.is_empty() and data.get("area_strike", {}) is Dictionary:
		strikes_raw = [data.get("area_strike", {})]
	for raw_zone: Variant in strikes_raw:
		if not (raw_zone is Dictionary):
			continue
		var zone: Dictionary = raw_zone as Dictionary
		var zone_cells: Array = []
		for raw_cell: Variant in (zone.get("cells", []) as Array):
			if raw_cell is Array and (raw_cell as Array).size() == 2:
				zone_cells.append(Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1])))
		var center_raw: Variant = zone.get("center", [0, 0])
		var zone_center: Vector2i = Vector2i.ZERO
		if center_raw is Array and (center_raw as Array).size() == 2:
			zone_center = Vector2i(int((center_raw as Array)[0]), int((center_raw as Array)[1]))
		var zone_damage: int = int(zone.get("damage", 0))
		if not zone_cells.is_empty() and zone_damage > 0:
			_zones.append({"center": zone_center, "cells": zone_cells, "damage": zone_damage,
				"label": str(zone.get("label", ""))})
