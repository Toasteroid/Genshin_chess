extends RefCounted
## 内容族**单一登记表**（DEVELOPMENT.md §4/§7.2，边界④ 2026-12-07 补齐）。
##
## 背景：以前「一个内容族」要分别登记在四处：VolumeAudit.DIR_KINDS / VolumeFingerprint.CONTENT_KINDS /
## ContentValidator.VOLUME_CONTENT_DIRS / ContentRegistry.VOLUME_DIRS（外加 V9 的目录白名单）。
## 结果 equipments / reactions 两个族只填了零处 —— 整族漏审计，而没有任何自动流程会红。
## 现在：**只改这张表**，四处由它派生；test_volume_audit 有一致性守卫（派生表漂移 = 红）。
##
## owned = true：有卷归属（每个文件必须写 volume），进快照/审计/指纹/校验器；
## owned = false：全局共享数据族（不属于任何一章；改动会让**每一卷**指纹一起变）。

const FAMILIES: Dictionary = {
	# —— 有卷归属的内容族（顺序只影响遍历，指纹片段最终会排序） ——
	"units": {"dir": "res://data/units", "owned": true},
	"skills": {"dir": "res://data/skills", "owned": true},
	"weapons": {"dir": "res://data/weapons", "owned": true},
	"hediffs": {"dir": "res://data/hediffs", "owned": true},
	"ai": {"dir": "res://data/ai/profiles", "owned": true},
	"target_profiles": {"dir": "res://data/combat/target_profiles", "owned": true},
	"equipments": {"dir": "res://data/equipments", "owned": true},
	"reactions": {"dir": "res://data/reactions", "owned": true},
	"maps": {"dir": "res://data/maps", "owned": true},
	"story": {"dir": "res://data/story", "owned": true},
	# vol6 作乱：高价值物品文案池/图片池（每级 items 按 tier 分组；每文件必须显式 volume）
	"valuables": {"dir": "res://data/valuables", "owned": true},
	# —— 全局共享数据族（没有 volume 字段） ——
	"ui": {"dir": "res://data/ui", "owned": false},
	"fx": {"dir": "res://data/fx", "owned": false},
	"campaign": {"dir": "res://data/campaign", "owned": false},
}

## data/ 下不是「内容族」的目录（非内容：测试夹具 / 编辑器样例 / 开发矩阵 / 归属声明表）。
const NON_CONTENT_DIRS: Array[String] = ["tests", "mapgen", "dev", "content"]

## 全局数据里**不进指纹**的例外：campaign 节点逐卷归属、归属表本身新增一章必然要改。
const GLOBAL_FINGERPRINT_EXCEPTIONS: Array[String] = [
	"res://data/campaign/",
	"res://data/content_manifest.json",
]


## 有卷归属的族名（顺序稳定）。
static func owned_kinds() -> Array[String]:
	var out: Array[String] = []
	for kind: String in FAMILIES:
		if bool((FAMILIES[kind] as Dictionary).get("owned", false)):
			out.append(kind)
	return out


static func global_kinds() -> Array[String]:
	var out: Array[String] = []
	for kind: String in FAMILIES:
		if not bool((FAMILIES[kind] as Dictionary).get("owned", false)):
			out.append(kind)
	return out


## kind -> 目录（不带尾斜杠），给 VolumeAudit.DIR_KINDS。
static func owned_dirs() -> Dictionary:
	var out: Dictionary = {}
	for kind: String in FAMILIES:
		var entry: Dictionary = FAMILIES[kind] as Dictionary
		if bool(entry.get("owned", false)):
			out[kind] = str(entry.get("dir", ""))
	return out


## kind -> 目录（带尾斜杠），给 ContentRegistry.VOLUME_DIRS。
static func volume_dirs() -> Dictionary:
	var out: Dictionary = {}
	for kind: String in owned_dirs():
		out[kind] = str(owned_dirs()[kind]) + "/"
	return out


## 有卷归属的族目录列表，给 ContentValidator.VOLUME_CONTENT_DIRS。
static func volume_content_dirs() -> Array[String]:
	var out: Array[String] = []
	for kind: String in owned_dirs():
		out.append(str(owned_dirs()[kind]))
	return out


## V9 白名单：data/ 下允许出现的**全部顶层目录名**（内容族 + 非内容）。
## 注意取的是顶层段而不是末段：ai → data/ai/profiles 的顶层是 "ai"，target_profiles 的顶层是 "combat"。
static func all_data_dir_names() -> Array[String]:
	var seen: Dictionary = {}
	for kind: String in FAMILIES:
		var dir: String = str((FAMILIES[kind] as Dictionary).get("dir", ""))
		var top: String = dir.trim_prefix("res://data/").split("/")[0]
		if not top.is_empty():
			seen[top] = true
	for name: String in NON_CONTENT_DIRS:
		seen[name] = true
	var out: Array[String] = []
	for name: Variant in seen:
		out.append(str(name))
	out.sort()
	return out


## 全局数据指纹的排除清单：有卷归属的族目录 + 非内容目录 + 例外。
static func global_data_excludes() -> Array[String]:
	var out: Array[String] = []
	for kind: String in owned_dirs():
		out.append(str(owned_dirs()[kind]) + "/")
	for name: String in NON_CONTENT_DIRS:
		out.append("res://data/%s/" % name)
	out.append_array(GLOBAL_FINGERPRINT_EXCEPTIONS)
	out.sort()
	return out


## 某族的目录（找不到返回空串）。
static func dir_of(kind: String) -> String:
	var entry: Dictionary = FAMILIES.get(kind, {}) as Dictionary
	return str(entry.get("dir", ""))
