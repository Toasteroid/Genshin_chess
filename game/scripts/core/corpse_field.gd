class_name CorpseField
extends RefCounted
## 尸体场（战斗状态）：单位死亡时在**原地**留下尸体，撤场（leave_battle）不留。
##
## 用途：维萨戈【枭首】（对尸体所在格）、沃雅妮莎【与海为敌】（控制体自杀留尸）、表现层红叉。
## 所有者：BattleSession（由它同步 deaths → corpses）。只为「尸体」这件事负责，不碰棋盘通行。

var _corpses: Dictionary = {}   # cell(Vector2i) -> {unit_id:int, face:String, config:String}


func add(cell: Vector2i, unit_id: int, face: String = "south", config: String = "") -> bool:
	if cell.x < 0:
		return false
	if _corpses.has(cell):
		return false
	_corpses[cell] = {"unit_id": unit_id, "face": face, "config": config}
	return true


func has(cell: Vector2i) -> bool:
	return _corpses.has(cell)


func at(cell: Vector2i) -> Dictionary:
	return _corpses.get(cell, {}) as Dictionary


func remove_at(cell: Vector2i) -> bool:
	if not _corpses.has(cell):
		return false
	_corpses.erase(cell)
	return true


func count() -> int:
	return _corpses.size()


func cells() -> Array:
	return _corpses.keys()


func clear() -> void:
	_corpses.clear()


## 通用事务快照/回滚（悔棋等底层回滚用）。
func to_snapshot() -> Dictionary:
	return _corpses.duplicate(true)


func restore_snapshot(data: Dictionary) -> void:
	_corpses.clear()
	for raw_cell: Variant in data.keys():
		if raw_cell is Vector2i and data[raw_cell] is Dictionary:
			_corpses[raw_cell] = (data[raw_cell] as Dictionary).duplicate(true)
