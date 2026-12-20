class_name TargetState
extends RefCounted
## 逻辑层：靶子（可破坏道具）的唯一状态所有者。
##
## 用户裁决（2026-11-29）：靶子 = 单格、可通行、可破坏的道具，不是单位。
## 它只有「还剩几个 / 这格被打掉没有」；被谁打、消耗多少 AP 由动作负责，本类不碰战斗规则。
## 信号 destroyed(cell) 给表现层擦贴图、给剧本统计（targets_remaining）。

signal destroyed(cell: Vector2i)
signal added(cell: Vector2i)

var _hp: Dictionary = {}        ## cell -> 当前 HP
var _max_hp: Dictionary = {}    ## cell -> 最大 HP


## entries: [{ "cell": [x, y], "hp": 1 }]；返回错误列表（空 = 干净）。
func setup(entries: Array) -> Array[String]:
	var errors: Array[String] = []
	_hp.clear()
	_max_hp.clear()
	if not (entries is Array):
		errors.append("targets 必须是数组")
		return errors
	for index: int in entries.size():
		var raw: Variant = entries[index]
		if not (raw is Dictionary):
			errors.append("targets[%d] 不是对象" % index)
			continue
		var entry: Dictionary = raw
		var cell_raw: Variant = entry.get("cell", null)
		if not (cell_raw is Array) or (cell_raw as Array).size() != 2:
			errors.append("targets[%d].cell 必须是 [x, y]" % index)
			continue
		var cell: Vector2i = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
		if _hp.has(cell):
			errors.append("靶子格重复：%s" % str(cell))
			continue
		var hp: int = maxi(1, int(entry.get("hp", 1)))
		_hp[cell] = hp
		_max_hp[cell] = hp
	return errors


## 剧情特训按章生成靶子（或快照/重试补回）。返回错误（空 = 成功）；重复格由调用方决定跳过还是报错。
func add(cell: Vector2i, p_hp: int = 1) -> String:
	if _hp.has(cell):
		return "靶子格已有靶子：%s" % str(cell)
	var hp_value: int = maxi(1, p_hp)
	_hp[cell] = hp_value
	_max_hp[cell] = hp_value
	added.emit(cell)
	return ""


func has(cell: Vector2i) -> bool:
	return _hp.has(cell)


func hp(cell: Vector2i) -> int:
	return int(_hp.get(cell, 0))


## 打掉一次伤害；返回是否因此被打掉。未知格子返回 false（不静默：调用方应先 has()）。
func damage(cell: Vector2i, amount: int = 1) -> bool:
	if not _hp.has(cell):
		push_warning("TargetState: 这一格没有靶子 %s" % str(cell))
		return false
	var left: int = int(_hp[cell]) - maxi(1, amount)
	if left > 0:
		_hp[cell] = left
		return false
	_hp.erase(cell)
	_max_hp.erase(cell)
	destroyed.emit(cell)
	return true


## 还剩几个靶子（0 = 全打掉）。
func remaining() -> int:
	return _hp.size()


func cells() -> Array:
	return _hp.keys()


func is_clean() -> bool:
	return true


## 章节快照：cells + 当前 HP（不含 max，restore 时 max 用当前值）
func to_snapshot() -> Dictionary:
	var entries: Array = []
	for cell: Vector2i in _hp.keys():
		entries.append({"cell": [cell.x, cell.y], "hp": int(_hp[cell])})
	return {"cells": entries}


func restore_snapshot(data: Dictionary) -> void:
	_hp.clear()
	_max_hp.clear()
	for entry: Dictionary in (data.get("cells", []) as Array):
		var cell_raw: Array = entry.get("cell", []) as Array
		var cell: Vector2i = Vector2i(int(cell_raw[0]), int(cell_raw[1]))
		var hp: int = maxi(1, int(entry.get("hp", 1)))
		_hp[cell] = hp
		_max_hp[cell] = hp
