class_name TargetState
extends RefCounted
## 逻辑层：靶子（可破坏道具）的唯一状态所有者。
##
## 用户裁决（2026-11-29）：靶子 = 单格、可通行、可破坏的道具，不是单位。
## 它只有「还剩几个 / 这格被打掉没有」；被谁打、消耗多少 AP 由动作负责，本类不碰战斗规则。
## 信号 destroyed(cell) 给表现层擦贴图、给剧本统计（targets_remaining）。
##
## 2027-01-01 第六章「作乱」扩展（上位模型，不另建第二套可破坏道具系统）：
## 条目可额外携带 tier / score（高价值物品 A~E 的品级与分值）。它们仍是可通行、可破坏道具，
## 唯一状态所有者仍是本类；打掉时累加 score()（唯一计分账本），并额外发 valuable_destroyed 信号。
## 旧地图条目没有 tier/score 时行为与快照形状逐字节不变（只多写非空字段）。

signal destroyed(cell: Vector2i)
signal added(cell: Vector2i)
## 高价值物品被摧毁（tier 非空或 score > 0 才发；普通靶子不发）
signal valuable_destroyed(cell: Vector2i, tier: String, score: int)

var _hp: Dictionary = {}        ## cell -> 当前 HP
var _max_hp: Dictionary = {}    ## cell -> 最大 HP
var _tier: Dictionary = {}      ## cell -> 品级（"A"~"E"；普通靶子无此键）
var _score: Dictionary = {}     ## cell -> 打掉得分（普通靶子无此键）
## 已打掉的高价值物品累计得分（第六章「作乱」计分唯一账本；随快照/存档/悔棋往返）
var _score_total: int = 0


## entries: [{ "cell": [x, y], "hp": 1, "tier"?: "A", "score"?: 13 }]；返回错误列表（空 = 干净）。
func setup(entries: Array) -> Array[String]:
	var errors: Array[String] = []
	_hp.clear()
	_max_hp.clear()
	_tier.clear()
	_score.clear()
	_score_total = 0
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
		var tier_value: String = str(entry.get("tier", ""))
		if not tier_value.is_empty():
			_tier[cell] = tier_value
		var score_value: int = maxi(0, int(entry.get("score", 0)))
		if score_value > 0:
			_score[cell] = score_value
	return errors


## 剧情特训按章生成靶子（或快照/重试补回）。返回错误（空 = 成功）；重复格由调用方决定跳过还是报错。
func add(cell: Vector2i, p_hp: int = 1, p_tier: String = "", p_score: int = 0) -> String:
	if _hp.has(cell):
		return "靶子格已有靶子：%s" % str(cell)
	var hp_value: int = maxi(1, p_hp)
	_hp[cell] = hp_value
	_max_hp[cell] = hp_value
	if not p_tier.is_empty():
		_tier[cell] = p_tier
	if p_score > 0:
		_score[cell] = p_score
	added.emit(cell)
	return ""


func has(cell: Vector2i) -> bool:
	return _hp.has(cell)


func hp(cell: Vector2i) -> int:
	return int(_hp.get(cell, 0))


## 高价值物品品级（普通靶子/不存在的格返回空串）。
func tier(cell: Vector2i) -> String:
	return str(_tier.get(cell, ""))


## 这一格被打掉时的得分（普通靶子为 0）。
func score_of(cell: Vector2i) -> int:
	return int(_score.get(cell, 0))


## 本场累计的高价值物品得分（已打掉的 sum(score)）。
func score() -> int:
	return _score_total


## 打掉一次伤害；返回是否因此被打掉。未知格子返回 false（不静默：调用方应先 has()）。
func damage(cell: Vector2i, amount: int = 1) -> bool:
	if not _hp.has(cell):
		push_warning("TargetState: 这一格没有靶子 %s" % str(cell))
		return false
	var left: int = int(_hp[cell]) - maxi(1, amount)
	if left > 0:
		_hp[cell] = left
		return false
	_finish_destroy(cell)
	return true


## 无视 HP 直接摧毁（第六章【狂野打击】）；未知格子告警并返回 false（不静默）。
func destroy(cell: Vector2i) -> bool:
	if not _hp.has(cell):
		push_warning("TargetState: 这一格没有靶子 %s（无法直接摧毁）" % str(cell))
		return false
	_finish_destroy(cell)
	return true


func _finish_destroy(cell: Vector2i) -> void:
	var tier_value: String = str(_tier.get(cell, ""))
	var score_value: int = int(_score.get(cell, 0))
	_hp.erase(cell)
	_max_hp.erase(cell)
	_tier.erase(cell)
	_score.erase(cell)
	_score_total += score_value
	if not tier_value.is_empty() or score_value > 0:
		valuable_destroyed.emit(cell, tier_value, score_value)
	destroyed.emit(cell)


## 还剩几个靶子（0 = 全打掉）。
func remaining() -> int:
	return _hp.size()


func cells() -> Array:
	return _hp.keys()


func is_clean() -> bool:
	return true


## 章节快照：cells + 当前 HP（不含 max，restore 时 max 用当前值）。
## tier/score/score_total 只在有值时写入 —— 旧地图（普通靶子）快照形状保持不变。
func to_snapshot() -> Dictionary:
	var entries: Array = []
	for cell: Vector2i in _hp.keys():
		var entry: Dictionary = {"cell": [cell.x, cell.y], "hp": int(_hp[cell])}
		if _tier.has(cell):
			entry["tier"] = str(_tier[cell])
		if _score.has(cell):
			entry["score"] = int(_score[cell])
		entries.append(entry)
	var out: Dictionary = {"cells": entries}
	if _score_total > 0:
		out["score_total"] = _score_total
	return out


func restore_snapshot(data: Dictionary) -> void:
	_hp.clear()
	_max_hp.clear()
	_tier.clear()
	_score.clear()
	_score_total = int(data.get("score_total", 0))
	for entry: Dictionary in (data.get("cells", []) as Array):
		var cell_raw: Array = entry.get("cell", []) as Array
		var cell: Vector2i = Vector2i(int(cell_raw[0]), int(cell_raw[1]))
		var hp: int = maxi(1, int(entry.get("hp", 1)))
		_hp[cell] = hp
		_max_hp[cell] = hp
		var tier_value: String = str(entry.get("tier", ""))
		if not tier_value.is_empty():
			_tier[cell] = tier_value
		var score_value: int = maxi(0, int(entry.get("score", 0)))
		if score_value > 0:
			_score[cell] = score_value
