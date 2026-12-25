class_name CodexCatalog
extends RefCounted
## 图鉴数据装配：唯一数据面是单位 JSON 里的 codex 块。
## 扫描 data/units，只有带 codex 块的单位进入图鉴；技能由 ContentRegistry 展开。
## 不再读取 data/codex/codex.json / npc_docs.json（旧静态清单已退役）。

const UNITS_DIR: String = "res://data/units/"
const AVATAR_DIR: String = "res://assets/ui/avatar/avatar_circle/"
const TABS: Array[String] = ["characters", "npcs", "enemies"]
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")


static func load_tabs() -> Dictionary:
	var tabs: Dictionary = {"characters": [], "npcs": [], "enemies": []}
	var dir: DirAccess = DirAccess.open(UNITS_DIR)
	if dir == null:
		push_error("CodexCatalog: 无法打开单位目录 %s" % UNITS_DIR)
		return tabs
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var path: String = UNITS_DIR + file_name
			var raw: Variant = _read_json(path)
			if not (raw is Dictionary):
				push_error("CodexCatalog: 单位配置不是 JSON 对象：%s" % path)
			else:
				_append_unit(tabs, raw as Dictionary, path)
		file_name = dir.get_next()
	dir.list_dir_end()
	for tab: String in TABS:
		var entries: Array = tabs[tab] as Array
		entries.sort_custom(_sort_entries)
	return tabs


static func _append_unit(tabs: Dictionary, raw: Dictionary, path: String) -> void:
	var codex: Variant = raw.get("codex", null)
	if codex == null:
		return
	if not (codex is Dictionary):
		push_error("CodexCatalog: codex 不是对象：%s" % path)
		return
	var codex_data: Dictionary = codex as Dictionary
	var tab: String = str(codex_data.get("tab", ""))
	if not tabs.has(tab):
		push_error("CodexCatalog: codex.tab 非法（%s）：%s" % [tab, path])
		return
	var id: String = str(raw.get("id", ""))
	if id.is_empty():
		push_error("CodexCatalog: 图鉴单位缺 id：%s" % path)
		return
	var summary: Dictionary = ContentRegistryClass.expand_skills(raw)
	summary["cell"] = Vector2i.ZERO
	summary["weapon"] = ""
	summary["display_name"] = str(codex_data.get("display_name", ""))
	if str(summary["display_name"]).strip_edges().is_empty():
		summary["display_name"] = str(summary.get("name", id))
	if str(summary.get("name_en", "")).strip_edges().is_empty():
		push_error("CodexCatalog: 单位缺少 name_en，请在 %s 里补上（id=%s）" % [path, id])
		summary["name_en"] = id
	var avatar_key: String = str(summary.get("avatar", ""))
	if avatar_key.is_empty() or not ResourceLoader.exists(AVATAR_DIR + avatar_key + ".png"):
		push_error("CodexCatalog: 单位头像缺失或文件不存在（id=%s，avatar=%s，目录=%s）"
			% [id, avatar_key, AVATAR_DIR])
	(tabs[tab] as Array).append(summary)


static func _sort_entries(a: Dictionary, b: Dictionary) -> bool:
	var a_order: int = _order_of(a)
	var b_order: int = _order_of(b)
	if a_order != b_order:
		return a_order < b_order
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _order_of(summary: Dictionary) -> int:
	var codex: Dictionary = summary.get("codex", {}) as Dictionary
	return int(codex.get("order", 9999))


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("CodexCatalog: 文件不存在 %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("CodexCatalog: JSON 解析失败 %s" % path)
	return parsed
