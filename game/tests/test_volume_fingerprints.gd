extends SceneTree
## 每章内容指纹（DEVELOPMENT.md §8）：
##   ① 真实仓库与基线一致；
##   ② 只改 vol2 私有内容 → vol1 指纹**字节不变**、vol2 变；
##   ③ 改 shared 内容 → 引用它的章（vol1/vol2）**同时变**（强制评审）。

const Fingerprint = preload("res://scripts/systems/assembly/volume_fingerprint.gd")
const BASE_Audit = preload("res://scripts/systems/assembly/volume_audit.gd")
const BASELINE: String = "res://tests/fixtures/volume_fingerprints.json"
## 能力探测用：把指纹脚本当 Script 读常量表（旧实现没有这些常量 → 断言先红）。
const FingerprintScript: Script = preload("res://scripts/systems/assembly/volume_fingerprint.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 每章内容指纹 ===")
	_test_matches_baseline()
	_test_private_change_does_not_leak()
	_test_shared_change_ripples()
	_test_asset_bytes_are_covered()
	_test_global_shared_data_ripples()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_matches_baseline() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	var expected: Dictionary = (parsed as Dictionary).get("volumes", {}) as Dictionary
	var current: Dictionary = Fingerprint.build()
	for volume: String in current:
		_check("%s 指纹与基线一致" % volume, str(current[volume]) == str(expected.get(volume, "")))


## 只改 vol2 私有内容：vol1 必须字节不变
func _test_private_change_does_not_leak() -> void:
	var snap: Dictionary = BASE_Audit.load_snapshot()
	var before: Dictionary = Fingerprint.build_from(snap)
	# 在快照里造一个 vol2：私有地图 + 私有单位 + 私有技能（引用 shared 武器）
	snap.content.maps["vol2_level"] = {"id": "vol2_level", "volume": "vol2",
		"units": [{"config": "vol2_unit", "main_weapon": "sword_01"}]}
	snap.content.units["vol2_unit"] = {"id": "vol2_unit", "volume": "vol2",
		"skills": ["vol2_skill"], "ai_profile": "default"}
	snap.content.skills["vol2_skill"] = {"id": "vol2_skill", "volume": "vol2"}
	snap.manifest.volumes["vol2"] = {"title": "第二卷", "levels": ["vol2_level"],
		"story_files": [], "unlocks_from": ["vol1"]}
	snap.campaign.nodes.append({"id": "vol2_level", "volume": "vol2",
		"level_path": "res://data/maps/vol2_level.json", "requires": ["fairy_village_01"], "next": []})
	var after_add: Dictionary = Fingerprint.build_from(snap)
	_check("新增 vol2 → vol1 指纹字节不变", str(after_add["vol1"]) == str(before["vol1"]))
	_check("新增 vol2 → vol2 有独立指纹", after_add.has("vol2") and not str(after_add["vol2"]).is_empty())
	# 再改 vol2 私有单位数值
	snap.content.units["vol2_unit"]["level1"] = {"hp": 99}
	var after_edit: Dictionary = Fingerprint.build_from(snap)
	_check("改 vol2 私有单位 → vol1 仍不变", str(after_edit["vol1"]) == str(before["vol1"]))
	_check("改 vol2 私有单位 → vol2 变了", str(after_edit["vol2"]) != str(after_add["vol2"]))
	_check("改 vol2 私有单位 → shared 指纹也不变", str(after_edit["shared"]) == str(before["shared"]))


## 改 shared 内容：引用它的卷必须同时变
func _test_shared_change_ripples() -> void:
	var snap: Dictionary = BASE_Audit.load_snapshot()
	var before: Dictionary = Fingerprint.build_from(snap)
	var weapon: Dictionary = (snap.content.weapons as Dictionary)["sword_01"] as Dictionary
	var original_damage: Variant = weapon.get("damage", weapon.get("base_damage", 1))
	weapon["damage"] = int(original_damage) + 1 if original_damage is int else 999
	var after: Dictionary = Fingerprint.build_from(snap)
	_check("改 shared 武器 → shared 指纹变", str(after["shared"]) != str(before["shared"]))
	_check("改 shared 武器 → vol1 指纹同时变（强制评审）", str(after["vol1"]) != str(before["vol1"]))


## 资产字节（2026-12-07 补齐）：只盯 JSON 的指纹看不见「为了第二章改了一张共享贴图」。
## 旧实现只哈希内容 JSON → 换个 PNG 就悄悄改变第一章的画面，指纹一言不发。
func _test_asset_bytes_are_covered() -> void:
	var has_capability: bool = FingerprintScript.get_script_constant_map().has("ASSET_PREFIX")
	_check("指纹覆盖资产字节（Fingerprint.ASSET_PREFIX 存在）", has_capability)
	if not has_capability:
		return
	var snap: Dictionary = _snapshot_with_vol2()
	var paths: Array = Fingerprint.asset_paths_of(snap, "vol1")
	_check("vol1 至少引用一个资产（%d 个）" % paths.size(), paths.size() > 0)
	if paths.is_empty():
		return
	# 挑一个**只有 vol1 引用**的资产：共享资产（例如两卷都用的 BGM）本来就该两边一起变，
	# 拿它做「vol2 不变」的对拍会变成假红（2026-12-13 vol2 引入 bgm 后暴露）。
	var vol2_paths: Array = Fingerprint.asset_paths_of(snap, "vol2")
	var vol2_set: Dictionary = {}
	for item: Variant in vol2_paths:
		vol2_set[str(item)] = true
	var path: String = ""
	for candidate: Variant in paths:
		if not vol2_set.has(str(candidate)):
			path = str(candidate)
			break
	_check("vol1 有独有资产可做对拍（%s）" % path, not path.is_empty())
	if path.is_empty():
		return
	var a: Dictionary = Fingerprint.build_from(snap, {"asset_hashes": {path: "AAAA"}})
	var b: Dictionary = Fingerprint.build_from(snap, {"asset_hashes": {path: "BBBB"}})
	_check("改一个 vol1 引用的资产字节 → vol1 指纹变（%s）" % path, str(a["vol1"]) != str(b["vol1"]))
	_check("同一改动 → 不引用该资产的 vol2 指纹不变", str(a.get("vol2", "")) == str(b.get("vol2", "")))


## 全局共享数据（2026-12-07 补齐）：data/ 下不属于任何一章的内容族（ui / codex / skill_effects…）
## 是「所有章都能用到」的共享面。旧实现完全不看它们 —— 新内容族可以绕过章节归属而不被发现。
func _test_global_shared_data_ripples() -> void:
	var has_capability: bool = FingerprintScript.get_script_constant_map().has("GLOBAL_DATA_PREFIX")
	_check("指纹覆盖全局共享数据（Fingerprint.GLOBAL_DATA_PREFIX 存在）", has_capability)
	if not has_capability:
		return
	var paths: Array = Fingerprint.global_data_paths()
	_check("全局共享数据至少一条（%d 条）" % paths.size(), paths.size() > 0)
	if paths.is_empty():
		return
	var path: String = str(paths[0])
	var snap: Dictionary = _snapshot_with_vol2()
	var a: Dictionary = Fingerprint.build_from(snap, {"global_text": {path: "AAAA"}})
	var b: Dictionary = Fingerprint.build_from(snap, {"global_text": {path: "BBBB"}})
	_check("改全局共享数据 → vol1 指纹变（%s）" % path, str(a["vol1"]) != str(b["vol1"]))
	_check("改全局共享数据 → shared 指纹也变", str(a["shared"]) != str(b["shared"]))
	# 内容族索引（weapons/hediffs/equipments/reactions 的 _index.json）是**加载驱动**：
	# 往里面加一条别人章的 id，会改变所有章的注册表内容，所以必须落在 shared 指纹里。
	var index_path: String = "res://data/weapons/_index.json"
	_check("shared 指纹覆盖内容族索引（%s）" % index_path,
		Fingerprint.shared_index_paths().has(index_path))
	var c: Dictionary = Fingerprint.build_from(snap, {"global_text": {index_path: "AAAA"}})
	var d: Dictionary = Fingerprint.build_from(snap, {"global_text": {index_path: "BBBB"}})
	_check("改内容族索引 → shared 指纹变", str(c["shared"]) != str(d["shared"]))
	_check("改内容族索引 → vol1 指纹不变（不是它引用到的内容）", str(c["vol1"]) == str(d["vol1"]))


## 快照 + 一个合规的 vol2（私有地图/单位/技能，引用 shared 武器），用于「别章不变」对照。
func _snapshot_with_vol2() -> Dictionary:
	var snap: Dictionary = BASE_Audit.load_snapshot()
	snap.content.maps["vol2_level"] = {"id": "vol2_level", "volume": "vol2",
		"units": [{"config": "vol2_unit", "main_weapon": "sword_01"}]}
	snap.content.units["vol2_unit"] = {"id": "vol2_unit", "volume": "vol2",
		"skills": ["vol2_skill"], "ai_profile": "default"}
	snap.content.skills["vol2_skill"] = {"id": "vol2_skill", "volume": "vol2"}
	snap.manifest.volumes["vol2"] = {"title": "第二卷", "levels": ["vol2_level"],
		"story_files": [], "unlocks_from": ["vol1"]}
	snap.campaign.nodes.append({"id": "vol2_level", "volume": "vol2",
		"level_path": "res://data/maps/vol2_level.json",
		"requires": ["fairy_village_01"], "next": []})
	return snap


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
