class_name VolumeFingerprint
extends RefCounted
## 每章内容指纹（DEVELOPMENT.md §8）：只改本章 → 本章指纹变、别章不变；
## 改 shared 内容 → **所有引用它的章**指纹一起变（强制评审）。
##
## 指纹 = 本章私有内容 + 本章关卡/剧本 + 它引用到的（含 shared 的）内容
##        + 它引用到的**资产字节**（美术/音频）
##        + **全局共享数据**（data/ 下不属于任何一章的内容族）
##        全部规范化后 SHA256。
##
## 为什么要有「资产字节」与「全局共享数据」两段（2026-12-07 补齐）：
##   旧实现只哈希内容 JSON。于是「为了第二章把一张共享贴图改了」「往共享表里加一条
##   只服务第二章的规则」都不会让第一章的指纹变化 —— 章节互串可以完全绕过隔离网。
##   地图 118 条资产引用、单位的小人/头像、技能的图标都在这一层。

const VolumeAuditClass = preload("res://scripts/systems/assembly/volume_audit.gd")
const ContentFamilies = preload("res://scripts/systems/assembly/content_families.gd")

## 参与指纹的内容族（**由 ContentFamilies 派生**，边界④：一族只登记一次）。
static var CONTENT_KINDS: Array[String] = []

## 章节内容里出现的 res://assets/… 都算「本章要用到的美术/音频」。
const ASSET_PREFIX: String = "res://assets/"
## 全局共享数据片段的键前缀（也用作「本模块已具备资产/全局数据覆盖」的能力标记）。
const GLOBAL_DATA_PREFIX: String = "global:"

## 全局共享数据：整个 data/ 下除下列目录/文件之外的 *.json（所有章都可能用到）。
## 同样由 ContentFamilies 派生（有卷归属的族目录 + 非内容目录 + 例外）。
static var GLOBAL_DATA_EXCLUDES: Array[String] = []


static func _static_init() -> void:
	CONTENT_KINDS = ContentFamilies.owned_kinds()
	GLOBAL_DATA_EXCLUDES = ContentFamilies.global_data_excludes()


## 读真实仓库算出所有卷的指纹：{volume: sha}
static func build() -> Dictionary:
	return build_from(VolumeAuditClass.load_snapshot())


## 对一份快照算指纹（测试注入伪造数据用）。
## options（都可缺省，缺省 = 读磁盘）：
##   asset_hashes: {res://assets/…: 摘要}  覆盖指定资产的字节摘要（测试用）
##   global_text:  {res://data/…: 文本}      覆盖指定全局共享数据的内容（测试用）
static func build_from(snapshot: Dictionary, options: Dictionary = {}) -> Dictionary:
	var manifest: Dictionary = snapshot.get("manifest", {}) as Dictionary
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var content: Dictionary = snapshot.get("content", {}) as Dictionary
	var owners: Dictionary = _owners(content)
	var globals: Array[String] = global_parts(options)
	var asset_cache: Dictionary = {}
	var out: Dictionary = {}
	for volume: String in volumes:
		if volume == "shared":
			continue
		out[volume] = _fingerprint_of(volume, content, owners, snapshot, globals, asset_cache, options)
	out["shared"] = _fingerprint_shared(content, owners, globals, asset_cache, options)
	return out


## 一卷的指纹：自己拥有的内容 + 自己的 campaign 节点 + 引用闭包（含 shared）+ 资产 + 全局数据。
static func _fingerprint_of(volume: String, content: Dictionary, owners: Dictionary,
		snapshot: Dictionary, globals: Array[String], asset_cache: Dictionary,
		options: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: String in CONTENT_KINDS:
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		for id: String in bucket:
			if str((owners.get(kind, {}) as Dictionary).get(id, "")) != volume:
				continue
			parts.append("%s:%s=%s" % [kind, id, canonical(bucket[id])])
	var campaign: Dictionary = snapshot.get("campaign", {}) as Dictionary
	for node: Variant in (campaign.get("nodes", []) as Array):
		if node is Dictionary and str((node as Dictionary).get("volume", "")) == volume:
			parts.append("campaign:%s=%s" % [str((node as Dictionary).get("id", "")), canonical(node)])
	parts.append_array(_reference_closure(volume, content, owners))
	parts.append_array(globals)
	parts.append_array(_asset_parts(_closure_ids(volume, content, owners), content, asset_cache, options))
	parts.sort()
	return _sha(parts)


## shared 池的指纹：所有 shared 内容 + 它引用到的资产 + 全局数据（共享内容一改就变）。
static func _fingerprint_shared(content: Dictionary, owners: Dictionary, globals: Array[String],
		asset_cache: Dictionary, options: Dictionary) -> String:
	var parts: Array[String] = []
	var shared_ids: Array[Array] = []
	for kind: String in CONTENT_KINDS:
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		for id: String in bucket:
			if str((owners.get(kind, {}) as Dictionary).get(id, "")) != "shared":
				continue
			parts.append("%s:%s=%s" % [kind, id, canonical(bucket[id])])
			shared_ids.append([kind, id])
	parts.append_array(globals)
	parts.append_array(_index_parts(options))
	parts.append_array(_asset_parts(shared_ids, content, asset_cache, options))
	parts.sort()
	return _sha(parts)


## 引用闭包：本章内容引用到的所有内容（含 shared，递归一层层跟）的规范哈希。
static func _reference_closure(volume: String, content: Dictionary, owners: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for item: Array in _closure_ids(volume, content, owners):
		var kind: String = str(item[0])
		var id: String = str(item[1])
		if str((owners.get(kind, {}) as Dictionary).get(id, "")) != "shared":
			continue
		out.append("%s:%s=%s" % [kind, id, canonical(_data_of(content, kind, id))])
	return out


## 本章自己的内容 + 它能递归引用到的一切：(kind, id) 列表（顺序不保证）。
## 资产收集与引用闭包共用这一份遍历，避免两处口径漂移。
static func _closure_ids(volume: String, content: Dictionary, owners: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	var seen: Dictionary = {}
	var queue: Array[Array] = []
	for kind: String in CONTENT_KINDS:
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		for id: String in bucket:
			if str((owners.get(kind, {}) as Dictionary).get(id, "")) == volume:
				queue.append([kind, id])
	while not queue.is_empty():
		var item: Array = queue.pop_back()
		var kind: String = str(item[0])
		var id: String = str(item[1])
		var key: String = kind + ":" + id
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
		var data: Dictionary = _data_of(content, kind, id)
		if data.is_empty():
			continue
		for ref: Array in VolumeAuditClass._refs(kind, data):
			queue.append([str(ref[0]), str(ref[1])])
	return out


## 某卷引用到的资产路径（诊断与测试用；排序稳定）。
static func asset_paths_of(snapshot: Dictionary, volume: String) -> Array[String]:
	var content: Dictionary = snapshot.get("content", {}) as Dictionary
	var owners: Dictionary = _owners(content)
	return asset_paths_of_ids(_closure_ids(volume, content, owners), content)


## 给定 (kind, id) 列表，收集它们引用的资产路径（res://assets/…），排序稳定。
static func asset_paths_of_ids(ids: Array[Array], content: Dictionary) -> Array[String]:
	var found: Dictionary = {}
	for item: Array in ids:
		var data: Dictionary = _data_of(content, str(item[0]), str(item[1]))
		if data.is_empty():
			continue
		_collect_asset_paths(data, found)
	var out: Array[String] = []
	for path: Variant in found:
		out.append(str(path))
	out.sort()
	return out


## 资产字节摘要：文件 → sha256(内容)；目录 → 目录内所有文件；前缀式路径（小人贴图
## naked_male → naked_male_front.png…）→ 所有命中前缀的文件。找不到 = "missing"（稳定值）。
static func asset_digest_of(path: String) -> String:
	var files: Array[String] = _asset_files(path)
	if files.is_empty():
		return "missing"
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for file: String in files:
		ctx.update((file + "=").to_utf8_buffer())
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(file)
		if bytes.size() > 0:
			ctx.update(bytes)
	return ctx.finish().hex_encode()


## 内容族索引（**加载驱动**）：weapons / hediffs / equipments / reactions 的 _index.json。
## 它们决定「注册表里有哪些 id」，任何一章往里加一条都会改变所有章看到的注册表内容，
## 所以属于共享基础设施 → 只进 shared 指纹（不进任何单卷，别章内容不该因此重算）。
static func shared_index_paths() -> Array[String]:
	var out: Array[String] = []
	for kind: String in VolumeAuditClass.DIR_KINDS:
		var path: String = str(VolumeAuditClass.DIR_KINDS[kind]) + "/_index.json"
		if FileAccess.file_exists(path):
			out.append(path)
	out.sort()
	return out


static func _index_parts(options: Dictionary = {}) -> Array[String]:
	var overrides: Dictionary = {}
	if options.get("global_text") is Dictionary:
		overrides = options["global_text"] as Dictionary
	var out: Array[String] = []
	for path: String in shared_index_paths():
		var text: String = str(overrides[path]) if overrides.has(path) \
			else FileAccess.get_file_as_string(path)
		out.append("index:%s=%s" % [path, _sha_text(text)])
	return out


## 全局共享数据的文件清单（data/ 下不属于任何一章的 *.json）。
static func global_data_paths() -> Array[String]:
	var out: Array[String] = []
	_walk_json("res://data", out)
	out.sort()
	return out


## 全局共享数据的指纹片段（改任何一条 → 每一卷都变，强制逐卷评审）。
static func global_parts(options: Dictionary = {}) -> Array[String]:
	var overrides: Dictionary = {}
	if options.get("global_text") is Dictionary:
		overrides = options["global_text"] as Dictionary
	var out: Array[String] = []
	for path: String in global_data_paths():
		var text: String = str(overrides[path]) if overrides.has(path) \
			else FileAccess.get_file_as_string(path)
		out.append("global:%s=%s" % [path, _sha_text(text)])
	return out


static func _asset_parts(ids: Array[Array], content: Dictionary, cache: Dictionary,
		options: Dictionary) -> Array[String]:
	var overrides: Dictionary = {}
	if options.get("asset_hashes") is Dictionary:
		overrides = options["asset_hashes"] as Dictionary
	var out: Array[String] = []
	for path: String in asset_paths_of_ids(ids, content):
		var digest: String = ""
		if overrides.has(path):
			digest = str(overrides[path])
		elif cache.has(path):
			digest = str(cache[path])
		else:
			digest = asset_digest_of(path)
			cache[path] = digest
		out.append("asset:%s=%s" % [path, digest])
	return out


static func _collect_asset_paths(value: Variant, out: Dictionary) -> void:
	# 唯一实现放在 VolumeAudit（V10 资产归属也用它），这里只转发，避免两份口径。
	VolumeAuditClass.collect_asset_paths(value, out)


static func _asset_files(path: String) -> Array[String]:
	var out: Array[String] = []
	if FileAccess.file_exists(path):
		out.append(path)
		return out
	if DirAccess.dir_exists_absolute(path):
		_walk_asset_files(path, out)
		out.sort()
		return out
	# 前缀式路径：小人贴图是小人配置里不带后缀的基名（naked_male → naked_male_front.png / _back / _side）
	var dir_path: String = path.get_base_dir()
	var base: String = path.get_file()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for file: String in dir.get_files():
		if file.begins_with(base) and not file.ends_with(".import"):
			out.append(dir_path + "/" + file)
	out.sort()
	return out


static func _walk_asset_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file: String in dir.get_files():
		if file.ends_with(".import"):
			continue
		out.append(dir_path + "/" + file)
	for sub: String in dir.get_directories():
		_walk_asset_files(dir_path + "/" + sub, out)


static func _walk_json(dir_path: String, out: Array[String]) -> void:
	for pattern: String in GLOBAL_DATA_EXCLUDES:
		if dir_path.begins_with(pattern):
			return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file: String in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var path: String = dir_path + "/" + file
		if _is_global_excluded(path):
			continue
		out.append(path)
	for sub: String in dir.get_directories():
		_walk_json(dir_path + "/" + sub, out)


static func _is_global_excluded(path: String) -> bool:
	for pattern: String in GLOBAL_DATA_EXCLUDES:
		if path.begins_with(pattern):
			return true
	return false


static func _data_of(content: Dictionary, kind: String, id: String) -> Dictionary:
	var bucket: Dictionary = content.get(kind, {}) as Dictionary
	return bucket.get(id, {}) as Dictionary


static func _owners(content: Dictionary) -> Dictionary:
	var owners: Dictionary = {}
	for kind: String in content:
		var bucket: Dictionary = content[kind] as Dictionary
		var per_kind: Dictionary = {}
		for id: String in bucket:
			per_kind[id] = str((bucket[id] as Dictionary).get("volume", ""))
		owners[kind] = per_kind
	return owners


## 规范化：键排序、丢掉 "_" 注释键；数字/字符串保持原值。
static func canonical(value: Variant) -> String:
	return JSON.stringify(_normalize(value))


static func _normalize(value: Variant) -> Variant:
	if value is Dictionary:
		var keys: Array = (value as Dictionary).keys()
		keys.sort()
		var out: Dictionary = {}
		for key: Variant in keys:
			var text: String = str(key)
			if text.begins_with("_"):
				continue
			out[text] = _normalize((value as Dictionary)[key])
		return out
	if value is Array:
		var arr: Array = []
		for entry: Variant in (value as Array):
			arr.append(_normalize(entry))
		return arr
	return value


static func _sha(parts: Array[String]) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for part: String in parts:
		ctx.update((part + "\n").to_utf8_buffer())
	return ctx.finish().hex_encode()


static func _sha_text(text: String) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode()
