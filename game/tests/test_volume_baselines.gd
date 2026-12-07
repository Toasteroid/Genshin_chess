extends SceneTree
## 章节基线覆盖守卫（DEVELOPMENT.md §8）：每章都必须有
##   ① 内容指纹条目；② 战斗 digest 条目；③ 手测清单文件；
## 防止「新开一章但忘了建基线」让隔离系统空转。

const MANIFEST: String = "res://data/content_manifest.json"
const FINGERPRINTS: String = "res://tests/fixtures/volume_fingerprints.json"
const DIGEST: String = "res://tests/fixtures/volume_digest.json"
const CHECKLIST_REL: String = "doc/关卡说明"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 章节基线覆盖 ===")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var fingerprints: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(FINGERPRINTS)) as Dictionary).get("volumes", {}) as Dictionary
	var digest: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(DIGEST)) as Dictionary).get("volumes", {}) as Dictionary
	_check("manifest 有 shared 池", volumes.has("shared"))
	var real_volumes: int = 0
	for volume: String in volumes:
		if volume == "shared":
			continue
		real_volumes += 1
		_check("%s 有内容指纹基线" % volume, fingerprints.has(volume))
		_check("%s 有战斗 digest 基线" % volume, digest.has(volume))
		var entry: Dictionary = digest.get(volume, {}) as Dictionary
		var level_ok: bool = true
		for level_id: Variant in ((volumes[volume] as Dictionary).get("levels", []) as Array):
			if not entry.has(str(level_id)):
				level_ok = false
		_check("%s 的每个关卡都在 digest 基线里" % volume, level_ok)
	_check("至少有一章（%d）" % real_volumes, real_volumes >= 1)
	# 手测清单路径以 manifest 的 checklist 为准（目录名不一定等于 title，例如 vol1 = 妖精村）
	for volume: String in volumes:
		if volume == "shared":
			continue
		var entry: Dictionary = volumes[volume] as Dictionary
		var checklist: String = str(entry.get("checklist", ""))
		_check("%s 声明了手测清单路径（%s）" % [volume, checklist], not checklist.is_empty())
		if checklist.is_empty():
			continue
		_check("%s 的手测清单存在（%s）" % [volume, checklist], _rel_file_exists(checklist))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 仓库根 = res:// 的上一级（文档在 game/ 之外，DEVELOPMENT.md 也在根）
func _checklist_path(folder: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").path_join(CHECKLIST_REL).path_join(folder).path_join("手测清单.md").simplify_path()


## 仓库相对路径（doc/…）是否存在。
func _rel_file_exists(relative_path: String) -> bool:
	return FileAccess.file_exists(
		ProjectSettings.globalize_path("res://").path_join("..").path_join(relative_path).simplify_path())


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
