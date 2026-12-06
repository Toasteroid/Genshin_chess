extends SceneTree
## 章节隔离静态审计（DEVELOPMENT.md §7.2）：
##   ① 真实仓库 0 违规；② 5 类伪造跨章引用逐条命中错误码（证明检查器真的会抓）。
## 运行：godot --headless --path game -s res://tests/test_volume_audit.gd

const VolumeAuditClass = preload("res://scripts/systems/assembly/volume_audit.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 章节隔离静态审计 ===")
	_test_real_repo()
	_test_forged_cross_volume()
	_test_shared_must_not_depend_on_private()
	_test_campaign_volume_mismatch()
	_test_story_registration()
	_test_cross_volume_unlock_declaration()
	_test_valid_snapshot_has_no_error()
	_finish()


## 真实仓库：0 违规
func _test_real_repo() -> void:
	var errors: Array = VolumeAuditClass.audit()
	_check("真实仓库审计 0 违规（%s）" % _brief(errors), errors.is_empty())


## V2：vol2 的关卡引用 vol1 私有单位
func _test_forged_cross_volume() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.content.maps["vol2_level"] = {
		"id": "vol2_level", "volume": "vol2",
		"units": [{"config": "vol1_unit", "main_weapon": "shared_weapon"}],
	}
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V2 抓到「vol2 关卡引用 vol1 单位」（%s）" % _brief(errors), _has_code(errors, "V2"))


## V3：shared 单位引用 vol2 技能
func _test_shared_must_not_depend_on_private() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.content.skills["vol2_skill"] = {"id": "vol2_skill", "volume": "vol2"}
	snap.content.units["shared_unit"] = {
		"id": "shared_unit", "volume": "shared",
		"skills": ["vol2_skill"], "ai_profile": "shared_ai",
	}
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V3 抓到「shared 引用 vol2 技能」（%s）" % _brief(errors), _has_code(errors, "V3"))


## V4：campaign 节点卷号与关卡文件不一致
func _test_campaign_volume_mismatch() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.campaign.nodes.append({
		"id": "vol2_level", "volume": "vol2", "level_path": "res://data/maps/vol1_level.json",
		"requires": [], "next": [],
	})
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V4 抓到「节点 vol2 指向 vol1 关卡」（%s）" % _brief(errors), _has_code(errors, "V4"))


## V6：独立剧本没登记 story_files
func _test_story_registration() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.content.story["vol2_story"] = {"version": 1, "volume": "vol2", "chapters": []}
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V6 抓到「vol2 剧本未登记 story_files」（%s）" % _brief(errors), _has_code(errors, "V6"))


## V8：跨章 requires 未声明 unlocks_from
func _test_cross_volume_unlock_declaration() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.content.maps["vol2_level"] = {"id": "vol2_level", "volume": "vol2", "units": []}
	snap.campaign.nodes.append({
		"id": "vol2_level", "volume": "vol2", "level_path": "res://data/maps/vol2_level.json",
		"requires": ["vol1_level"], "next": [],
	})
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V8 抓到「跨章 requires 未声明」（%s）" % _brief(errors), _has_code(errors, "V8"))


## 正例：一个完全合规的双卷快照必须 0 违规（防止审计「见谁都红」）
func _test_valid_snapshot_has_no_error() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.content.maps["vol2_level"] = {
		"id": "vol2_level", "volume": "vol2",
		"units": [{"config": "vol2_unit", "main_weapon": "shared_weapon"}],
	}
	snap.content.units["vol2_unit"] = {
		"id": "vol2_unit", "volume": "vol2", "skills": ["vol2_skill"], "ai_profile": "shared_ai",
	}
	snap.content.skills["vol2_skill"] = {"id": "vol2_skill", "volume": "vol2"}
	snap.manifest.volumes["vol2"] = {"title": "第二卷", "levels": ["vol2_level"],
		"story_files": [], "unlocks_from": ["vol1"]}
	snap.campaign.nodes.append({
		"id": "vol2_level", "volume": "vol2", "level_path": "res://data/maps/vol2_level.json",
		"requires": ["vol1_level"], "next": [],
	})
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("合规双卷快照 0 违规（%s）" % _brief(errors), errors.is_empty())


## 最小双卷快照：vol1 单位/技能/关卡 + shared 武器/AI
func _base_snapshot() -> Dictionary:
	return {
		"manifest": {
			"schema_version": 2,
			"volumes": {
				"shared": {"title": "公共"},
				"vol1": {"title": "第一卷", "levels": ["vol1_level"], "story_files": [], "unlocks_from": []},
			},
		},
		"campaign": {
			"nodes": [{
				"id": "vol1_level", "volume": "vol1",
				"level_path": "res://data/maps/vol1_level.json", "requires": [], "next": [],
			}],
		},
		"content": {
			"units": {"vol1_unit": {"id": "vol1_unit", "volume": "vol1",
				"skills": ["vol1_skill"], "ai_profile": "shared_ai"}},
			"skills": {"vol1_skill": {"id": "vol1_skill", "volume": "vol1"}},
			"weapons": {"shared_weapon": {"id": "shared_weapon", "volume": "shared"}},
			"hediffs": {},
			"ai": {"shared_ai": {"id": "shared_ai", "volume": "shared"}},
			"target_profiles": {},
			"maps": {"vol1_level": {"id": "vol1_level", "volume": "vol1",
				"units": [{"config": "vol1_unit", "main_weapon": "shared_weapon"}]}},
			"story": {},
		},
	}


func _has_code(errors: Array, code: String) -> bool:
	for error: Dictionary in errors:
		if str(error.get("code", "")) == code:
			return true
	return false


func _brief(errors: Array) -> String:
	if errors.is_empty():
		return "无"
	var parts: PackedStringArray = PackedStringArray()
	for i: int in mini(errors.size(), 3):
		var error: Dictionary = errors[i]
		parts.append("%s@%s" % [str(error.get("code", "")), str(error.get("path", ""))])
	return " / ".join(parts)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
