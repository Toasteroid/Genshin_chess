class_name ScenarioReader
extends RefCounted
## 纯解释层：战斗配置里与状态无关的字段校验/归一化（不创建任何状态对象）。
## 名称 → 枚举的映射留在 core（要引用 core 的枚举），这里只返回原始名称。
const DEFAULT_GRID: Vector2i = Vector2i(20, 20)
const DEFAULT_SEED: int = 1


## 返回 {size: Vector2i, error: String}
static func read_grid_size(data: Dictionary) -> Dictionary:
	var raw: Array = data.get("grid_size", []) as Array
	if raw.size() != 2:
		return {"size": DEFAULT_GRID, "error": "grid_size 必须是 [宽, 高]，实际 %s" % str(raw)}
	var size: Vector2i = Vector2i(int(raw[0]), int(raw[1]))
	if size.x <= 0 or size.y <= 0:
		return {"size": DEFAULT_GRID, "error": "grid_size 非法：%s" % str(size)}
	return {"size": size, "error": ""}


## 返回 {seed: int, error: String}
static func read_seed(data: Dictionary) -> Dictionary:
	var value: int = int(data.get("seed", DEFAULT_SEED))
	if value <= 0:
		return {"seed": DEFAULT_SEED, "error": "seed 必须为正整数：%d" % value}
	return {"seed": value, "error": ""}


## 靶子（可破坏道具）数据归一化：返回 {targets: Array[{cell: Vector2i, hp: int}], errors: Array[String]}
static func read_targets(entries: Variant) -> Dictionary:
	var out: Array = []
	var errors: Array[String] = []
	if entries == null:
		return {"targets": out, "errors": errors}
	if not (entries is Array):
		errors.append("targets 必须是数组")
		return {"targets": out, "errors": errors}
	var seen: Dictionary = {}
	for index: int in (entries as Array).size():
		var raw: Variant = (entries as Array)[index]
		if not (raw is Dictionary):
			errors.append("targets[%d] 不是对象" % index)
			continue
		var entry: Dictionary = raw
		var cell_raw: Variant = entry.get("cell", null)
		if not (cell_raw is Array) or (cell_raw as Array).size() != 2:
			errors.append("targets[%d].cell 必须是 [x, y]" % index)
			continue
		var cell: Vector2i = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
		if seen.has(cell):
			errors.append("靶子格重复：%s" % str(cell))
			continue
		seen[cell] = true
		var tier_value: String = ""
		if entry.has("tier"):
			var tier_raw: Variant = entry.get("tier")
			if not (tier_raw is String):
				errors.append("targets[%d].tier 必须是字符串" % index)
				continue
			tier_value = str(tier_raw)
		var score_value: int = 0
		if entry.has("score"):
			var score_raw: Variant = entry.get("score")
			if not (score_raw is int or score_raw is float):
				errors.append("targets[%d].score 必须是数字" % index)
				continue
			score_value = int(score_raw)
			if score_value < 0:
				errors.append("targets[%d].score 不能为负" % index)
				continue
		out.append({"cell": cell, "hp": maxi(1, int(entry.get("hp", 1))),
			"tier": tier_value, "score": score_value})
	return {"targets": out, "errors": errors}


## 返回 {cells: Array[Dictionary{cell: Vector2i, kind_name: String}], errors: Array[String]}
static func read_cells(entries: Array) -> Dictionary:
	var cells: Array = []
	var errors: Array[String] = []
	for entry: Variant in entries:
		if not (entry is Dictionary):
			errors.append("cells 条目不是对象")
			continue
		var coords: Array = (entry as Dictionary).get("cell", []) as Array
		if coords.size() != 2:
			errors.append("cells 条目缺少合法的 cell：[x, y]")
			continue
		cells.append({
			"cell": Vector2i(int(coords[0]), int(coords[1])),
			"kind_name": str((entry as Dictionary).get("kind", "OPEN")),
		})
	return {"cells": cells, "errors": errors}


## level1_override 是测试场景的微调入口：只覆盖 level1 的属性键。
static func apply_level1_override(config: Dictionary, override: Variant) -> void:
	if not (override is Dictionary):
		return
	var level1: Dictionary = config.get("level1", {}) as Dictionary
	for key: Variant in (override as Dictionary).keys():
		level1[str(key)] = (override as Dictionary)[key]
	config["level1"] = level1


## 可选的 id 字段转干净字符串：null / 缺失 -> ""。
static func as_id(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()
