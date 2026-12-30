class_name CodexCatalog
extends RefCounted
## 图鉴数据装配：唯一数据面是单位 JSON 里的 codex 块。
## 扫描 data/units，只有带 codex 块的单位进入图鉴；技能由 ContentRegistry 展开。
## 不再读取 data/codex/codex.json / npc_docs.json（旧静态清单已退役）。

## 头像文件存在性校验属表现层资源约定（AVATAR_DIR 在 UI 层）；2026-12-27 起由
## CodexRoster.missing_avatar_entries / CodexPage 负责，逻辑层不再出现 res://assets/ui/ 路径。
const UNITS_DIR: String = "res://data/units/"
const REACTIONS_DIR: String = "res://data/reactions/"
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
	# 常驻被动反应（data/reactions/<id>.json，passive=true）也并入图鉴技能列表 —— 图鉴唯一数据面是单位 JSON：
	# 单位 reactions 列表 + 反应 JSON 的 label/description 合成一条被动技能行（kind=passive，无 CD/AP）。
	# 用户 2026-12-30：愚人众工程兵【百折不挠的至冬人】在图鉴里看不到（它实现为被动反应，不在 data/skills）。
	# 规则：只并 passive 反应（「监视」这类要主动开启的反应不是被动技能）；单位已有同名技能行则不重复
	# （如马克西姆【借机攻击】= 被动技能 maxim_opportunist + 反应 opportunist，图鉴只显示一次）。
	var existing_names: Dictionary = {}
	for sk_raw: Variant in (summary.get("skills", []) as Array):
		if sk_raw is Dictionary:
			existing_names[str((sk_raw as Dictionary).get("name", "")).strip_edges()] = true
	var reaction_rows: Array = _reaction_skill_rows(raw.get("reactions", null), existing_names)
	if not reaction_rows.is_empty():
		var merged_skills: Array = (summary.get("skills", []) as Array).duplicate()
		merged_skills.append_array(reaction_rows)
		summary["skills"] = merged_skills
	(tabs[tab] as Array).append(summary)


## 单位的 reactions 列表 → 图鉴技能行（只收 passive=true 的常驻被动反应；读不到反应配置要报错，禁止静默缺失）。
static func _reaction_skill_rows(raw_reactions: Variant, existing_names: Dictionary) -> Array:
	var rows: Array = []
	if not (raw_reactions is Array):
		return rows
	for raw_id: Variant in (raw_reactions as Array):
		var reaction_id: String = str(raw_id)
		if reaction_id.is_empty():
			continue
		var path: String = REACTIONS_DIR + reaction_id + ".json"
		var data: Variant = _read_json(path)
		if not (data is Dictionary):
			push_error("CodexCatalog: 反应配置缺失或非法：%s" % path)
			continue
		var reaction: Dictionary = data as Dictionary
		if not bool(reaction.get("passive", false)):
			continue
		var label: String = str(reaction.get("label", reaction_id))
		if label.strip_edges().is_empty():
			label = reaction_id
		if existing_names.has(label.strip_edges()):
			continue
		rows.append({
			"id": reaction_id,
			"name": label,
			"kind": "passive",
			"cd": 0,
			"ap": 0,
			"icon": "",
			"description": str(reaction.get("description", "")),
			"quote": "",
			"is_reaction": true,
		})
	return rows


## 某单位 config/id 是否有图鉴条目（敌情简报把敌人名字做成超链接前的判定）。
## 只读判定：缺失/无 codex 块/非法 tab 一律 false（不报错，因为有些单位本来就不进图鉴）。
static func has_entry(unit_id: String) -> bool:
	if unit_id.is_empty():
		return false
	var path: String = UNITS_DIR + unit_id + ".json"
	if not FileAccess.file_exists(path):
		return false
	var raw: Variant = _read_json(path)
	if not (raw is Dictionary):
		return false
	var unit: Dictionary = raw as Dictionary
	var codex: Variant = unit.get("codex", null)
	if not (codex is Dictionary):
		return false
	if str(unit.get("id", "")) != unit_id:
		return false
	return TABS.has(str((codex as Dictionary).get("tab", "")))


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
