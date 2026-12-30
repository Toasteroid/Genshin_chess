class_name UnitCarryState
extends RefCounted
## UnitState 的抱人关系状态（拆自 unit_state.gd，A1 第三刀；STATE_OWNERS 的「被抱关系」行载体）。
## 唯一所有者仍是 UnitState：写入口 = CarryAction → UnitState.set_carrying / set_carried_by / set_carried_from_cell。

var _carrying_id: int = -1
var _carried_by_id: int = -1
var _carried_from_cell: Vector2i = Vector2i(-1, -1)


func set_carrying(id: int) -> void:
	_carrying_id = id


func carrying_id() -> int:
	return _carrying_id


func is_carrying() -> bool:
	return _carrying_id >= 0


func set_carried_by(id: int) -> void:
	_carried_by_id = id


func carried_by_id() -> int:
	return _carried_by_id


func is_carried() -> bool:
	return _carried_by_id >= 0


func set_carried_from_cell(cell: Vector2i) -> void:
	_carried_from_cell = cell


func carried_from_cell() -> Vector2i:
	return _carried_from_cell


## 读档（字段名与存档一致：carrying / carried_by / carried_from_cell）
func load_fields(data: Dictionary) -> void:
	_carrying_id = int(data.get("carrying", -1))
	_carried_by_id = int(data.get("carried_by", -1))
	_carried_from_cell = Vector2i(-1, -1)
	var raw: Variant = data.get("carried_from_cell", null)
	if raw is Array and (raw as Array).size() == 2:
		_carried_from_cell = Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
