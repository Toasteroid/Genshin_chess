class_name VolumeFingerprint
extends RefCounted
## 每章内容指纹（DEVELOPMENT.md §8）：只改本章 → 本章指纹变、别章不变；
## 改 shared 内容 → **所有引用它的章**指纹一起变（强制评审）。
##
## 指纹 = 本章私有内容 + 本章关卡/剧本 + 它引用到的（含 shared 的）内容，全部规范化后 SHA256。
## 规范化只取语义：键排序、丢掉 "_" 开头的注释字段。

const VolumeAuditClass = preload("res://scripts/systems/assembly/volume_audit.gd")

const CONTENT_KINDS: Array[String] = [
	"units", "skills", "weapons", "hediffs", "ai", "target_profiles", "maps", "story",
]


## 读真实仓库算出所有卷的指纹：{volume: sha}
static func build() -> Dictionary:
	return build_from(VolumeAuditClass.load_snapshot())


## 对一份快照算指纹（测试注入伪造数据用）。
static func build_from(snapshot: Dictionary) -> Dictionary:
	var manifest: Dictionary = snapshot.get("manifest", {}) as Dictionary
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var content: Dictionary = snapshot.get("content", {}) as Dictionary
	var owners: Dictionary = _owners(content)
	var out: Dictionary = {}
	for volume: String in volumes:
		if volume == "shared":
			continue
		out[volume] = _fingerprint_of(volume, content, owners, snapshot)
	out["shared"] = _fingerprint_shared(content, owners)
	return out


## 一卷的指纹：自己拥有的内容 + 自己的 campaign 节点 + 引用闭包（含 shared）。
static func _fingerprint_of(volume: String, content: Dictionary, owners: Dictionary,
		snapshot: Dictionary) -> String:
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
	parts.sort()
	return _sha(parts)


## shared 池的指纹：所有 shared 内容的规范哈希（共享内容一改就变）。
static func _fingerprint_shared(content: Dictionary, owners: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: String in CONTENT_KINDS:
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		for id: String in bucket:
			if str((owners.get(kind, {}) as Dictionary).get(id, "")) != "shared":
				continue
			parts.append("%s:%s=%s" % [kind, id, canonical(bucket[id])])
	parts.sort()
	return _sha(parts)


## 引用闭包：本章内容引用到的所有内容（含 shared，递归一层层跟）。
static func _reference_closure(volume: String, content: Dictionary, owners: Dictionary) -> Array[String]:
	var out: Array[String] = []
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
		var bucket: Dictionary = content.get(kind, {}) as Dictionary
		if not bucket.has(id):
			continue
		var data: Dictionary = bucket[id] as Dictionary
		var owner: String = str((owners.get(kind, {}) as Dictionary).get(id, ""))
		if owner == "shared":
			out.append("%s:%s=%s" % [kind, id, canonical(data)])
		for ref: Array in VolumeAuditClass._refs(kind, data):
			queue.append([str(ref[0]), str(ref[1])])
	return out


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
