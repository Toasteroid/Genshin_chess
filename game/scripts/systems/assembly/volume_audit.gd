class_name VolumeAudit
extends RefCounted
## 章节隔离静态审计（DEVELOPMENT.md §7.2 第 1 道防线）。
##
## 只做**关系**检查（归属是否存在由 ContentValidator 负责）：
##   V2 volN 的内容只能引用 volN 或 shared（内容依赖禁止跨章）
##   V3 shared 只能引用 shared（共享池不许偷偷依赖某章私有内容）
##   V4 campaign 节点的 volume 必须与它 level_path 指向的 map 一致
##   V5 每个声明了 levels 的卷，其关卡必须在 campaign 里有节点
##   V6 独立剧本文件必须登记在声明卷的 story_files 里
##   V7 剧本/波次里的单位引用同样受 V2/V3 约束（由 _refs 统一抽取）
##   V8 跨章 requires 必须在该卷的 unlocks_from 里声明（进度依赖允许，但要声明）
##
## 纯函数：不依赖场景/UI，可对**注入的快照**审计（测试用伪造数据证明检查器有效）。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const MANIFEST_PATH: String = "res://data/content_manifest.json"
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"

## 内容种类 → 目录（与 content_manifest.categories 对齐，story 单独）
const DIR_KINDS: Dictionary = {
	"units": "res://data/units",
	"skills": "res://data/skills",
	"weapons": "res://data/weapons",
	"hediffs": "res://data/hediffs",
	"ai": "res://data/ai/profiles",
	"target_profiles": "res://data/combat/target_profiles",
	"maps": "res://data/maps",
	"story": "res://data/story",
}


## 读真实仓库并审计。
static func audit() -> Array[Dictionary]:
	return audit_snapshot(load_snapshot())


## 从磁盘构建审计快照（测试也可自行构造同样结构）。
static func load_snapshot() -> Dictionary:
	var manifest: Dictionary = ConfigLoader.read_json(MANIFEST_PATH)
	var campaign: Dictionary = ConfigLoader.read_json(CAMPAIGN_PATH)
	var content: Dictionary = {}
	for kind: String in DIR_KINDS:
		var dir_path: String = DIR_KINDS[kind]
		var bucket: Dictionary = {}
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir != null:
			for file: String in dir.get_files():
				if not file.ends_with(".json") or file.begins_with("_"):
					continue
				var data: Dictionary = ConfigLoader.read_json(dir_path + "/" + file)
				if data.is_empty():
					continue
				var key: String = str(data.get("id", file.trim_suffix(".json")))
				bucket[key] = data
		content[kind] = bucket
	return {"manifest": manifest, "campaign": campaign, "content": content}


## 审计一份快照：{ manifest, campaign, content{kind: {id: data}} }。
static func audit_snapshot(snapshot: Dictionary) -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	var manifest: Dictionary = snapshot.get("manifest", {}) as Dictionary
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	if volumes.is_empty():
		errors.append(_err("V0", "", "content_manifest", "缺少 volumes 章节归属表（schema_version >= 2）"))
		return errors
	var content: Dictionary = snapshot.get("content", {}) as Dictionary
	var owners: Dictionary = _index_owners(content)
	_check_references(owners, content, errors)
	_check_campaign(snapshot, owners, volumes, errors)
	_check_story_registration(content, volumes, errors)
	_check_unlock_declarations(snapshot, owners, volumes, errors)
	return errors


## kind → { id: volume }
static func _index_owners(content: Dictionary) -> Dictionary:
	var owners: Dictionary = {}
	for kind: String in content:
		var bucket: Dictionary = content[kind] as Dictionary
		var per_kind: Dictionary = {}
		for id: String in bucket:
			var data: Dictionary = bucket[id] as Dictionary
			per_kind[id] = str(data.get("volume", ""))
		owners[kind] = per_kind
	return owners


## V2/V3/V7：引用方向
static func _check_references(owners: Dictionary, content: Dictionary, errors: Array[Dictionary]) -> void:
	for kind: String in content:
		var bucket: Dictionary = content[kind] as Dictionary
		for id: String in bucket:
			var data: Dictionary = bucket[id] as Dictionary
			var from_volume: String = str(data.get("volume", ""))
			if from_volume.is_empty():
				continue   # 归属缺失由 ContentValidator 报
			for ref: Array in _refs(kind, data):
				var target_kind: String = str(ref[0])
				var target_id: String = str(ref[1])
				if not owners.has(target_kind):
					continue
				var family: Dictionary = owners[target_kind] as Dictionary
				if not family.has(target_id):
					continue   # 引用不存在由各自校验器报
				var to_volume: String = str(family[target_id])
				if to_volume.is_empty() or to_volume == from_volume:
					continue
				if to_volume == "shared":
					continue
				var path: String = "%s:%s -> %s:%s" % [kind, id, target_kind, target_id]
				if from_volume == "shared":
					errors.append(_err("V3", "shared", path,
						"共享内容引用了章私有内容（%s 属于 %s）：共享池必须只依赖共享" % [target_id, to_volume]))
				else:
					errors.append(_err("V2", from_volume, path,
						"跨章内容引用：%s 属于 %s，不能引用 %s 的私有内容" % [id, from_volume, to_volume]))


## 抽取一条内容对其它内容的引用：[kind, id]
static func _refs(kind: String, data: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	match kind:
		"units":
			var equipment: Dictionary = data.get("equipment", {}) as Dictionary
			for slot: String in ["main", "side", "armor", "gear"]:
				var weapon_id: String = str(equipment.get(slot, ""))
				if not weapon_id.is_empty():
					out.append(["weapons", weapon_id])
			for skill_id: Variant in (data.get("skills", []) as Array):
				out.append(["skills", str(skill_id)])
			var ai_id: String = str(data.get("ai_profile", ""))
			if not ai_id.is_empty():
				out.append(["ai", ai_id])
		"skills":
			for key: String in ["hediff", "apply_hediff"]:
				var hediff_id: String = str(data.get(key, ""))
				if not hediff_id.is_empty():
					out.append(["hediffs", hediff_id])
			for hediff_id: Variant in (data.get("hediffs", []) as Array):
				out.append(["hediffs", str(hediff_id)])
		"maps":
			_collect_unit_entries(data.get("units", []), out)
			for wave: Variant in (data.get("waves", []) as Array):
				if wave is Dictionary:
					_collect_unit_entries((wave as Dictionary).get("units", []), out)
			_collect_unit_entries(data.get("idle_units", []), out)
			out.append_array(_story_refs(data.get("script", {})))
		"story":
			out.append_array(_story_refs(data))
	return out


static func _collect_unit_entries(entries: Variant, out: Array[Array]) -> void:
	if not (entries is Array):
		return
	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var dict: Dictionary = entry as Dictionary
		var config_id: String = str(dict.get("config", ""))
		if not config_id.is_empty():
			out.append(["units", config_id])
		var weapon_id: String = str(dict.get("main_weapon", ""))
		if not weapon_id.is_empty():
			out.append(["weapons", weapon_id])


## 剧本里的内容引用（spawn_unit.entry / lead_unit 的 unit 是运行时 unit_id，不算内容引用）
static func _story_refs(script: Variant) -> Array[Array]:
	var out: Array[Array] = []
	if not (script is Dictionary):
		return out
	for chapter: Variant in ((script as Dictionary).get("chapters", []) as Array):
		if not (chapter is Dictionary):
			continue
		for step: Variant in ((chapter as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "spawn_unit":
				_collect_unit_entries([((step as Dictionary).get("entry", {}))], out)
	return out


## V4/V5：campaign 节点 ←→ 关卡文件
static func _check_campaign(snapshot: Dictionary, owners: Dictionary, volumes: Dictionary,
		errors: Array[Dictionary]) -> void:
	var campaign: Dictionary = snapshot.get("campaign", {}) as Dictionary
	var map_owners: Dictionary = owners.get("maps", {}) as Dictionary
	var levels_in_campaign: Dictionary = {}
	for node: Variant in (campaign.get("nodes", []) as Array):
		if not (node is Dictionary):
			continue
		var dict: Dictionary = node as Dictionary
		var node_id: String = str(dict.get("id", ""))
		var node_volume: String = str(dict.get("volume", ""))
		var level_path: String = str(dict.get("level_path", ""))
		var level_id: String = level_path.get_file().trim_suffix(".json")
		levels_in_campaign[level_id] = true
		if node_volume.is_empty():
			errors.append(_err("V4", "", "campaign:" + node_id, "节点缺 volume（必须显式声明）"))
			continue
		if not map_owners.has(level_id):
			continue   # 关卡缺失由 ContentValidator/CampaignGraph 报
		var map_volume: String = str(map_owners[level_id])
		if map_volume != node_volume:
			errors.append(_err("V4", node_volume, "campaign:%s -> maps:%s" % [node_id, level_id],
				"节点属于 %s，但关卡文件属于 %s" % [node_volume, map_volume]))
	for key: String in volumes:
		if key == "shared":
			continue
		var entry: Dictionary = volumes[key] as Dictionary
		for level_id: Variant in (entry.get("levels", []) as Array):
			if not levels_in_campaign.has(str(level_id)):
				errors.append(_err("V5", key, "campaign",
					"volumes[%s] 声明的关卡 %s 在 campaign 里没有节点" % [key, str(level_id)]))


## V6：独立剧本文件必须登记在声明卷的 story_files
static func _check_story_registration(content: Dictionary, volumes: Dictionary,
		errors: Array[Dictionary]) -> void:
	var story: Dictionary = content.get("story", {}) as Dictionary
	for id: String in story:
		var data: Dictionary = story[id] as Dictionary
		var volume: String = str(data.get("volume", ""))
		if volume.is_empty():
			continue
		var entry: Dictionary = volumes.get(volume, {}) as Dictionary
		var declared: Array = entry.get("story_files", []) as Array
		var path: String = "res://data/story/%s.json" % id
		if not declared.has(path):
			errors.append(_err("V6", volume, "story:" + id,
				"独立剧本 %s 未登记在 volumes[%s].story_files" % [path, volume]))


## V8：跨章 requires 必须声明 unlocks_from
static func _check_unlock_declarations(snapshot: Dictionary, owners: Dictionary, volumes: Dictionary,
		errors: Array[Dictionary]) -> void:
	var campaign: Dictionary = snapshot.get("campaign", {}) as Dictionary
	var node_volumes: Dictionary = {}
	for node: Variant in (campaign.get("nodes", []) as Array):
		if node is Dictionary:
			node_volumes[str((node as Dictionary).get("id", ""))] = str((node as Dictionary).get("volume", ""))
	for node: Variant in (campaign.get("nodes", []) as Array):
		if not (node is Dictionary):
			continue
		var dict: Dictionary = node as Dictionary
		var node_id: String = str(dict.get("id", ""))
		var node_volume: String = str(dict.get("volume", ""))
		if node_volume.is_empty():
			continue
		var declared: Array = (volumes.get(node_volume, {}) as Dictionary).get("unlocks_from", []) as Array
		for required_id: Variant in (dict.get("requires", []) as Array):
			var from_volume: String = str(node_volumes.get(str(required_id), ""))
			if from_volume.is_empty() or from_volume == node_volume:
				continue
			if not declared.has(from_volume):
				errors.append(_err("V8", node_volume, "campaign:" + node_id,
					"跨章进度依赖 %s（属于 %s）未在 volumes[%s].unlocks_from 声明" % [str(required_id), from_volume, node_volume]))


static func _err(code: String, volume: String, path: String, detail: String) -> Dictionary:
	return {"code": code, "volume": volume, "path": path, "detail": detail}
