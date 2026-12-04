class_name ContentMigration
extends RefCounted
## 内容版本迁移入口：旧内容先迁移到当前 schema，再进入 Registry/Validator。
## 当前只有 v1；后续升级在这里追加 v1->v2，而不是散落在各加载器里。

const CURRENT_SCHEMA_VERSION: int = 1
const CURRENT_MAP_SCHEMA_VERSION: int = 2


static func migrate_unit(data: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var version: int = int(out.get("schema_version", 0))
	if version < 1:
		# v0 旧单位：补默认 schema 与 AI profile。
		out["schema_version"] = 1
		out["ai_profile"] = str(out.get("ai_profile", "default"))
		print("[内容迁移] %s：v0 -> v1" % source)
	elif version > CURRENT_SCHEMA_VERSION:
		push_error("ContentMigration: 单位 schema 版本过新 %s: %d" % [source, version])
		return {}
	return out


static func migrate_map(data: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var version: int = int(out.get("schema_version", 0))
	if version < 1:
		out["schema_version"] = 1
		print("[内容迁移] %s：v0 -> v1" % source)
	elif version > CURRENT_MAP_SCHEMA_VERSION:
		push_error("ContentMigration: 地图 schema 版本过新 %s: %d" % [source, version])
		return {}
	return out


static func migrate_skill(data: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var version: int = int(out.get("schema_version", 0))
	if version < 1:
		out["schema_version"] = 1
		print("[内容迁移] %s：v0 -> v1" % source)
	elif version > CURRENT_SCHEMA_VERSION:
		push_error("ContentMigration: 技能 schema 版本过新 %s: %d" % [source, version])
		return {}
	return out
