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
const ContentFamilies = preload("res://scripts/systems/assembly/content_families.gd")
const MANIFEST_PATH: String = "res://data/content_manifest.json"
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
## 资产归属声明（边界① 2026-12-07）：哪些美术/音频是本卷私有、哪些是多章共享。
const ASSET_OWNERSHIP_PATH: String = "res://data/content/asset_ownership.json"
const ASSET_PREFIX: String = "res://assets/"

## 内容种类 → 目录（**由 ContentFamilies 派生**，边界④ 2026-12-07：一族只登记一次）。
static var DIR_KINDS: Dictionary = {}

## data/ 下允许出现的顶层目录（同样派生）。V9 用它拦「没登记的新内容族」。
static var KNOWN_DATA_FAMILIES: Array[String] = []


static func _static_init() -> void:
	DIR_KINDS = ContentFamilies.owned_dirs()
	KNOWN_DATA_FAMILIES = ContentFamilies.all_data_dir_names()


## 读真实仓库并审计。
static func audit() -> Array[Dictionary]:
	var snapshot: Dictionary = load_snapshot()
	var errors: Array[Dictionary] = audit_snapshot(snapshot)
	errors.append_array(data_family_errors(data_family_dirs()))
	var table: Dictionary = snapshot.get("asset_ownership", {}) as Dictionary
	if table.is_empty():
		errors.append(_err("V10", "", ASSET_OWNERSHIP_PATH,
			"缺少资产归属声明表（所有章共用的美术/音频必须声明 shared）：" + ASSET_OWNERSHIP_PATH))
	return errors


## 读资产归属声明表（空 = 缺失/损坏，由调用方报错，不静默）。
static func load_asset_ownership() -> Dictionary:
	return ConfigLoader.read_json(ASSET_OWNERSHIP_PATH)


## res://data 下真实的顶层目录名（排序稳定）。
static func data_family_dirs() -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open("res://data")
	if dir == null:
		return out
	for sub: String in dir.get_directories():
		out.append(sub)
	out.sort()
	return out


## V9：data/ 下的顶层目录必须是已登记的内容族（公开给测试注入目录名）。
static func data_family_errors(dirs: Array) -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	for name: Variant in dirs:
		var dir_name: String = str(name)
		if KNOWN_DATA_FAMILIES.has(dir_name):
			continue
		errors.append(_err("V9", "", "data/" + dir_name,
			"未登记的内容族目录 data/%s：请在 VolumeAudit.KNOWN_DATA_FAMILIES / DIR_KINDS / "
			% dir_name + "VolumeFingerprint.CONTENT_KINDS / ContentValidator.VOLUME_CONTENT_DIRS 四处登记，"
			+ "并决定它属于哪一卷（还是全局共享）"))
	return errors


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
	return {"manifest": manifest, "campaign": campaign, "content": content,
		"asset_ownership": ConfigLoader.read_json(ASSET_OWNERSHIP_PATH)}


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
	var asset_table: Dictionary = snapshot.get("asset_ownership", {}) as Dictionary
	if not asset_table.is_empty():
		errors.append_array(asset_ownership_errors(asset_refs_by_volume(content, owners), asset_table))
	return errors


# ---------------------------------------------------------------- 边界①：资产归属（V10）

## 收集一份内容 JSON 里引用的所有资产路径（res://assets/…）。**唯一实现**：指纹也调这里。
static func collect_asset_paths(value: Variant, out: Dictionary) -> void:
	if value is Dictionary:
		var dict: Dictionary = value as Dictionary
		for key: Variant in dict:
			collect_asset_paths(dict[key], out)
		return
	if value is Array:
		for entry: Variant in (value as Array):
			collect_asset_paths(entry, out)
		return
	if value is String:
		var text: String = str(value)
		if text.begins_with(ASSET_PREFIX):
			out[text] = true


## 每卷**自有内容**引用的资产：{volume: [path, ...]}（shared 内容的资产天然共享，不参与这里）。
static func asset_refs_by_volume(content: Dictionary, owners: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in DIR_KINDS:
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		for id: String in bucket:
			var owner: String = str((owners.get(kind, {}) as Dictionary).get(id, ""))
			if owner.is_empty() or owner == "shared":
				continue
			var found: Dictionary = {}
			collect_asset_paths(bucket[id], found)
			if found.is_empty():
				continue
			var list: Array = out.get(owner, []) as Array
			for path: Variant in found:
				if not list.has(str(path)):
					list.append(str(path))
			out[owner] = list
	return out


## V10：资产归属。
##   1. 一卷的自有内容引用的资产，只能属于「本卷」或 shared；
##   2. 同一资产被 >=2 卷引用时，必须声明成 shared（否则改一张图同时改两章且无人复核）。
##   3. 声明表结构非法（未知卷 / 非 res://assets/ 规则）也要报，不许静默忽略。
static func asset_ownership_errors(refs_by_volume: Dictionary, table: Dictionary) -> Array[Dictionary]:
	var errors: Array[Dictionary] = []
	var volume_patterns: Dictionary = table.get("volumes", {}) as Dictionary
	var shared_patterns: Array = table.get("shared", []) as Array
	# 结构校验：规则必须指向 res://assets/，卷名不能为空
	for volume: Variant in volume_patterns:
		if str(volume).is_empty():
			errors.append(_err("V10", "", ASSET_OWNERSHIP_PATH, "资产声明里有空卷名"))
		for pattern: Variant in (volume_patterns[volume] as Array):
			if not str(pattern).begins_with(ASSET_PREFIX):
				errors.append(_err("V10", str(volume), ASSET_OWNERSHIP_PATH,
					"资产规则必须以 res://assets/ 开头：%s" % str(pattern)))
	for pattern: Variant in shared_patterns:
		if not str(pattern).begins_with(ASSET_PREFIX):
			errors.append(_err("V10", "shared", ASSET_OWNERSHIP_PATH,
				"资产规则必须以 res://assets/ 开头：%s" % str(pattern)))
	# 规则 1：跨卷资产引用
	var users: Dictionary = {}
	for volume: Variant in refs_by_volume:
		var vol: String = str(volume)
		for path: Variant in (refs_by_volume[volume] as Array):
			var asset: String = str(path)
			users[asset] = int(users.get(asset, 0)) + 1
			var owner: String = asset_owner_of(asset, table)
			if owner.is_empty() or owner == vol or owner == "shared":
				continue
			errors.append(_err("V10", vol, "assets:" + asset,
				"卷 %s 引用了 %s 的私有资产：%s（要么改成本卷副本，要么在 %s 声明 shared）" % [
					vol, owner, asset, ASSET_OWNERSHIP_PATH]))
	# 规则 2：多卷共用但没声明 shared
	for asset: Variant in users:
		if int(users[asset]) < 2:
			continue
		if asset_owner_of(str(asset), table) == "shared":
			continue
		errors.append(_err("V10", "", "assets:" + str(asset),
			"资产被 %d 个卷共用但未声明 shared：%s" % [int(users[asset]), str(asset)]))
	return errors


## 一个资产属于哪一卷（""=未声明，"shared"=共享）。
static func asset_owner_of(path: String, table: Dictionary) -> String:
	var volume_patterns: Dictionary = table.get("volumes", {}) as Dictionary
	for volume: Variant in volume_patterns:
		for pattern: Variant in (volume_patterns[volume] as Array):
			if _asset_pattern_match(path, str(pattern)):
				return str(volume)
	for pattern: Variant in (table.get("shared", []) as Array):
		if _asset_pattern_match(path, str(pattern)):
			return "shared"
	return ""


## 以 / 结尾 = 目录前缀；否则 Godot 通配符。
static func _asset_pattern_match(path: String, pattern: String) -> bool:
	if pattern.ends_with("/"):
		return path.begins_with(pattern)
	return path.match(pattern)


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
			# 主/副武器在 weapons；护甲/小道具在 equipments（2026-12-07 修正：
			# 旧实现把 armor/gear 也当 weapons 查，于是「vol1 单位装备 vol2 私有护甲」永远查不到）。
			for slot: String in ["main", "side"]:
				var weapon_id: String = str(equipment.get(slot, ""))
				if not weapon_id.is_empty():
					out.append(["weapons", weapon_id])
			for slot: String in ["armor", "gear"]:
				var gear_id: String = str(equipment.get(slot, ""))
				if not gear_id.is_empty():
					out.append(["equipments", gear_id])
			for skill_id: Variant in (data.get("skills", []) as Array):
				out.append(["skills", str(skill_id)])
			var ai_id: String = str(data.get("ai_profile", ""))
			if not ai_id.is_empty():
				out.append(["ai", ai_id])
			for reaction_id: Variant in (data.get("reactions", []) as Array):
				out.append(["reactions", str(reaction_id)])
		"weapons":
			# 武器也能授予反应（A-04「角色配置 + 装备」取并集）
			for reaction_id: Variant in (data.get("reactions", []) as Array):
				out.append(["reactions", str(reaction_id)])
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
