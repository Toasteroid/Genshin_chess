class_name CodexCatalog
extends RefCounted
## 图鉴数据装配：角色/ NPC 两页。
## 有单位 JSON 的读配置；只有人物技能文档的 NPC 读 data/codex/npc_docs.json。

const UNITS_DIR: String = "res://data/units/"
const CODEX_PATH: String = "res://data/codex/codex.json"
const NPC_DOCS_PATH: String = "res://data/codex/npc_docs.json"
const AVATAR_DIR: String = "res://assets/ui/avatar/avatar_circle/"
const SKILL_ASSET_DIR: String = "res://assets/ui/char_skill_assets/"
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")

const NAME_EN_FALLBACK: Dictionary = {
	"visage": "Visage Petrov III",
	"prasatige": "Prasatige Novia VI",
	"vodyanitsa": "Vodyanitsa",
	"fatui_7thguard_arsonist": "7th Guard Arsonist",
	"fatui_7thguard_captain": "7th Guard Captain",
	"fatui_guerrilla": "Fatui Guerrilla",
	"fatui_line_infantry": "Fatui Line Infantry",
}
const AVATAR_FALLBACK: Dictionary = {
	"alyosha": "Alyosha",
	"visage": "Visage",
	"prasatige": "Prasatige",
	"vodyanitsa": "Vodyanitsa-support",
	"vesna": "Vesna-strike",
}


static func load_tabs() -> Dictionary:
	var codex: Dictionary = _read_json(CODEX_PATH) as Dictionary
	var doc_entries: Dictionary = {}
	for entry: Dictionary in (_read_json(NPC_DOCS_PATH) as Array):
		doc_entries[str(entry.get("id", ""))] = entry
	var characters: Array = []
	for id: Variant in (codex.get("characters", []) as Array):
		var summary: Dictionary = _summary_of(str(id), doc_entries)
		if not summary.is_empty():
			characters.append(summary)
	var npcs: Array = []
	for id: Variant in (codex.get("npcs", []) as Array):
		var summary: Dictionary = _summary_of(str(id), doc_entries)
		if not summary.is_empty():
			npcs.append(summary)
	var enemies: Array = []
	for id: Variant in (codex.get("enemies", []) as Array):
		var summary: Dictionary = _summary_of(str(id), doc_entries)
		if not summary.is_empty():
			enemies.append(summary)
	return {"characters": characters, "npcs": npcs, "enemies": enemies}


static func _summary_of(id: String, doc_entries: Dictionary) -> Dictionary:
	var unit_path: String = UNITS_DIR + id + ".json"
	if FileAccess.file_exists(unit_path):
		var raw: Variant = _read_json(unit_path)
		if not (raw is Dictionary):
			push_error("CodexCatalog: 单位配置不是 JSON 对象：%s" % unit_path)
			return {}
		# 单位 JSON 的 skills 是技能 id 字符串数组；不展开的话详情页会把 String 当 Dictionary 用
		# （真机报错：fill_detail: Trying to assign value of type 'String' to a variable of type 'Dictionary'）
		var summary: Dictionary = ContentRegistryClass.expand_skills(raw as Dictionary)
		summary["cell"] = Vector2i.ZERO
		summary["weapon"] = ""
		if str(summary.get("name_en", "")).is_empty():
			summary["name_en"] = str(NAME_EN_FALLBACK.get(id, id))
		var avatar_key: String = str(summary.get("avatar", ""))
		if avatar_key.is_empty() or not ResourceLoader.exists(AVATAR_DIR + avatar_key + ".png"):
			summary["avatar"] = str(AVATAR_FALLBACK.get(id, avatar_key))
		return summary
	if doc_entries.has(id):
		var doc: Dictionary = (doc_entries[id] as Dictionary).duplicate(true)
		doc["cell"] = Vector2i.ZERO
		_apply_doc_skill_icons(doc)
		return doc
	push_error("CodexCatalog: 图鉴条目不存在：%s" % id)
	return {}


## 文档 NPC 的技能图标：assets/ui/char_skill_assets/npc_<English>/skill1..3.png
static func _apply_doc_skill_icons(doc: Dictionary) -> void:
	var english: String = str(doc.get("name_en", ""))
	if english.is_empty():
		return
	var folder: String = "npc_" + english.replace(" ", "_")
	var dir_path: String = SKILL_ASSET_DIR + folder + "/"
	var skills: Array = doc.get("skills", []) as Array
	for index: int in skills.size():
		var path: String = dir_path + "skill%d.png" % (index + 1)
		if ResourceLoader.exists(path):
			(skills[index] as Dictionary)["icon"] = path
		else:
			push_warning("CodexCatalog: 技能图标缺失 %s" % path)


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("CodexCatalog: 文件不存在 %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("CodexCatalog: JSON 解析失败 %s" % path)
	return parsed
