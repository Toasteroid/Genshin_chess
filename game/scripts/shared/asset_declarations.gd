class_name AssetDeclarations
extends RefCounted
## 数据层：素材声明表（data/ui/asset_declarations.json）的解析器。
##
## 依据：DECISIONS A-31（多格障碍占地声明）+ 用户 2026-11-22 的五条素材原则。
## 作用：给定「贴图 res:// 路径 + 图片像素尺寸」，回答「这张图是什么分类 / 什么 CellKind /
##       逻辑上占几个格子 / 视觉是否向上溢出」。
##
## 不做什么：
##   - 不引用 CellKind（A-11：shared 层零出边）。kind 只返回**字符串**，映射由调用方做。
##   - 不读文件、不认 Node、不持有状态 —— 表由调用方传进来。

const DEFAULT_PATH: String = "res://data/ui/asset_declarations.json"
const KIND_NAMES: Array[String] = ["OPEN", "PASSABLE_COVER", "IMPASSABLE_COVER", "BLOCKER", "DEEP_WATER"]


static func load_table(path: String = DEFAULT_PATH) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("AssetDeclarations: 无法打开声明表 %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("AssetDeclarations: 声明表 %s 不是 JSON 对象" % path)
		return {}
	return parsed as Dictionary


static func cell_px(table: Dictionary) -> int:
	return int(table.get("cell_px", 32))


static func is_excluded(table: Dictionary, texture_path: String) -> bool:
	for pattern: Variant in table.get("exclude", []):
		if texture_path.match(str(pattern)):
			return true
	return false


## 解析一条素材。命中返回 entry（见文件头），未命中返回空字典。
static func resolve(table: Dictionary, texture_path: String, tex_px: Vector2i) -> Dictionary:
	if table.is_empty() or texture_path.is_empty():
		return {}
	if is_excluded(table, texture_path):
		return {}
	var cell: int = cell_px(table)
	var rules: Array = table.get("rules", [])
	for index: int in rules.size():
		var rule: Dictionary = rules[index]
		if not texture_path.match(str(rule.get("match", ""))):
			continue
		if rule.has("match_px") and not _size_matches(rule["match_px"], tex_px):
			continue
		var entry: Dictionary = _entry_of(rule, index, tex_px, cell)
		entry["error"] = validate(table, rule, tex_px)
		return entry
	return {}


## 校验一条规则与图片尺寸是否自洽。返回 "" 表示合法，否则返回中文原因。
static func validate(table: Dictionary, rule: Dictionary, tex_px: Vector2i) -> String:
	var cell: int = cell_px(table)
	var kind: String = str(rule.get("kind", ""))
	if kind not in KIND_NAMES:
		return "kind 非法：%s" % kind
	if tex_px.x <= 0 or tex_px.y <= 0:
		return "图片尺寸非法：%s" % tex_px
	if tex_px.x % cell != 0 or tex_px.y % cell != 0:
		return "图片尺寸不是 %d 的整数倍：%s" % [cell, tex_px]
	var cells: Vector2i = _footprint_of(rule, tex_px, cell)
	if cells.x * cell > tex_px.x or cells.y * cell > tex_px.y:
		return "占格大于图尺寸：占 %s，图 %s" % [cells, tex_px]
	if cells.x <= 0 or cells.y <= 0:
		return "占格必须 >= 1：%s" % cells
	return ""


## 覆盖审计：assets 形如 [{path: String, px: Vector2i}]。返回未声明/被排除/已声明的清单。
static func audit(table: Dictionary, assets: Array) -> Dictionary:
	var declared: Array[String] = []
	var unmatched: Array[String] = []
	var excluded: Array[String] = []
	var errors: Array[String] = []
	for asset: Dictionary in assets:
		var path: String = str(asset.get("path", ""))
		var px: Vector2i = asset.get("px", Vector2i.ZERO)
		if is_excluded(table, path):
			excluded.append(path)
			continue
		var entry: Dictionary = resolve(table, path, px)
		if entry.is_empty():
			unmatched.append(path)
			continue
		declared.append(path)
		var err: String = str(entry.get("error", ""))
		if not err.is_empty():
			errors.append("%s :: %s" % [path, err])
	return {
		"declared": declared,
		"unmatched": unmatched,
		"excluded": excluded,
		"errors": errors,
		"rule_ids": _rule_ids(table),
	}


static func _rule_ids(table: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for rule: Variant in table.get("rules", []):
		ids.append(str((rule as Dictionary).get("id", "")))
	return ids


static func _entry_of(rule: Dictionary, index: int, tex_px: Vector2i, cell: int) -> Dictionary:
	var cells: Vector2i = _footprint_of(rule, tex_px, cell)
	return {
		"id": str(rule.get("id", "")),
		"rule_index": index,
		"category": str(rule.get("category", "")),
		"kind": str(rule.get("kind", "")),
		"door": bool(rule.get("door", false)),
		"cells_w": cells.x,
		"cells_h": cells.y,
		"sprite_px": [tex_px.x, tex_px.y],
		"overflow": str(rule.get("overflow", "none")),
	}


static func _footprint_of(rule: Dictionary, tex_px: Vector2i, cell: int) -> Vector2i:
	var footprint: Variant = rule.get("footprint", "auto")
	if typeof(footprint) == TYPE_DICTIONARY:
		var dict: Dictionary = footprint as Dictionary
		return Vector2i(int(dict.get("w", 1)), int(dict.get("h", 1)))
	# "single" = 一个逻辑格：高清 LOD 256×256 逻辑上仍只占 1×1，不能按 tex_px/cell 算成 8×8。
	# （旧实现把 "single" 误落到 auto；水体的 256 贴图也会被误判。）
	if str(footprint) == "single":
		return Vector2i(1, 1)
	return Vector2i(tex_px.x / cell, tex_px.y / cell)


static func _size_matches(expected: Variant, tex_px: Vector2i) -> bool:
	var arr: Array = expected as Array
	if arr.size() != 2:
		return false
	return int(arr[0]) == tex_px.x and int(arr[1]) == tex_px.y
