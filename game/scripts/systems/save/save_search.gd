class_name SaveSearch
extends RefCounted
## 纯函数：存档摘要的搜索 / 排序（**唯一口径**）。
##
## 为什么单独成类：主页「继续游戏」页和 Save 服务都要搜索/排序，各写一份就会出现
## 「页面搜到的和服务搜到的不是同一批」（AGENTS §8：规则公用，内容私用）。这里只吃
## SaveStore.list_slots() 的字典数组，不读磁盘、不认识 UI。
##
## 搜索：不区分大小写的包含匹配，命中 自定义名 / 保存时间 / 关卡 id / 章节 任意一项。
## 排序："time" = 保存时间新 -> 旧；"name" = 存档名 A -> Z（空名回落到关卡 id）。


static func apply(rows: Array, query: String, sort_by: String = "time") -> Array[Dictionary]:
	return sort_rows(filter(rows, query), sort_by)


static func filter(rows: Array, query: String) -> Array[Dictionary]:
	var needle: String = query.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for raw: Variant in rows:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		if needle.is_empty() or matches(row, needle):
			out.append(row)
	return out


static func matches(row: Dictionary, needle: String) -> bool:
	for field: String in ["name", "updated_at", "level_id", "chapter"]:
		if str(row.get(field, "")).to_lower().contains(needle):
			return true
	return false


static func sort_rows(rows: Array, sort_by: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in rows:
		if raw is Dictionary:
			out.append(raw as Dictionary)
	if sort_by == "name":
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var left: String = _display_name(a)
			var right: String = _display_name(b)
			if left == right:
				return int(a.get("slot", 0)) < int(b.get("slot", 0))
			return left.naturalnocasecmp_to(right) < 0)
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var left: String = str(a.get("updated_at", ""))
			var right: String = str(b.get("updated_at", ""))
			if left == right:
				return int(a.get("slot", 0)) < int(b.get("slot", 0))
			return left > right)
	return out


static func _display_name(row: Dictionary) -> String:
	var name: String = str(row.get("name", ""))
	return name if not name.is_empty() else str(row.get("level_id", ""))
