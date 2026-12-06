extends SceneTree
## 每章内容指纹（DEVELOPMENT.md §8）：
##   ① 真实仓库与基线一致；
##   ② 只改 vol2 私有内容 → vol1 指纹**字节不变**、vol2 变；
##   ③ 改 shared 内容 → 引用它的章（vol1/vol2）**同时变**（强制评审）。

const Fingerprint = preload("res://scripts/systems/assembly/volume_fingerprint.gd")
const BASE_Audit = preload("res://scripts/systems/assembly/volume_audit.gd")
const BASELINE: String = "res://tests/fixtures/volume_fingerprints.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 每章内容指纹 ===")
	_test_matches_baseline()
	_test_private_change_does_not_leak()
	_test_shared_change_ripples()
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


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
