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
	_test_equipment_and_reaction_ownership()
	_test_unknown_content_family_is_rejected()
	_test_family_table_is_single_source()
	_test_asset_ownership()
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


## 内容族覆盖：装备(equipments)与反应(reactions)必须受审计（2026-12-07 补齐）。
## 旧实现的两个缺口：
##   ① 单位的 equipment.armor / equipment.gear 被当成 weapons 查归属 —— 查不到就跳过，
##      等于「vol1 单位装备 vol2 私有护甲」永远不会报错；
##   ② 单位/武器的 reactions 列表**完全没抽取** —— shared 内容可以偷偷依赖某章私有反应。
func _test_equipment_and_reaction_ownership() -> void:
	_check("审计覆盖 equipments 内容族", VolumeAuditClass.DIR_KINDS.has("equipments"))
	_check("审计覆盖 reactions 内容族", VolumeAuditClass.DIR_KINDS.has("reactions"))
	# ① vol1 单位装备 vol2 私有护甲 -> V2
	var snap: Dictionary = _base_snapshot()
	snap.content.equipments["vol2_armor"] = {"id": "vol2_armor", "volume": "vol2", "slot": "armor"}
	snap.content.units["vol1_unit"]["equipment"] = {"armor": "vol2_armor"}
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V2 抓到「vol1 单位装备 vol2 护甲」（%s）" % _brief(errors), _has_code(errors, "V2"))
	# ② shared 单位授予 vol2 私有反应 -> V3
	var snap2: Dictionary = _base_snapshot()
	snap2.content.reactions["vol2_reaction"] = {"id": "vol2_reaction", "volume": "vol2"}
	snap2.content.units["shared_unit"] = {"id": "shared_unit", "volume": "shared",
		"reactions": ["vol2_reaction"]}
	var errors2: Array = VolumeAuditClass.audit_snapshot(snap2)
	_check("V3 抓到「shared 单位授予 vol2 反应」（%s）" % _brief(errors2), _has_code(errors2, "V3"))
	# ③ shared 武器授予 vol2 私有反应 -> V3
	var snap3: Dictionary = _base_snapshot()
	snap3.content.reactions["vol2_reaction"] = {"id": "vol2_reaction", "volume": "vol2"}
	snap3.content.weapons["shared_weapon"]["reactions"] = ["vol2_reaction"]
	var errors3: Array = VolumeAuditClass.audit_snapshot(snap3)
	_check("V3 抓到「shared 武器授予 vol2 反应」（%s）" % _brief(errors3), _has_code(errors3, "V3"))


## V9（元守卫）：新内容族必须登记，否则它不在任何一张归属/指纹/审计表里 —— 等于隔离网看不见它。
## 这一条专门防「以后又加一个新目录（equipments / reactions 就是这么漏掉的）却没人想起章节归属」。
func _test_unknown_content_family_is_rejected() -> void:
	var family_errors: Array = VolumeAuditClass.data_family_errors(
		["units", "skills", "brand_new_family_without_ownership"])
	_check("V9 抓到「未登记的内容族目录」（%s）" % _brief(family_errors),
		_has_code(family_errors, "V9"))
	var real_errors: Array = VolumeAuditClass.data_family_errors(VolumeAuditClass.data_family_dirs())
	var v9: Array = []
	for error: Dictionary in real_errors:
		if str(error.get("code", "")) == "V9":
			v9.append(error)
	_check("真实仓库 data/ 下所有目录都已登记（未登记 %d）" % v9.size(), v9.is_empty())


## 边界④（2026-12-07）：内容族只能在一处登记。四张表（审计快照 / 指纹 / 归属校验 / 运行时查表）
## 必须**由同一张表派生**，否则「加了新族但只填了一处」会让这个族在某一层彻底隐身。
func _test_family_table_is_single_source() -> void:
	var families = load("res://scripts/systems/assembly/content_families.gd")
	_check("单一内容族表存在（ContentFamilies）", families != null)
	if families == null:
		return
	var owned: Array = families.owned_kinds()
	_check("派生：审计 DIR_KINDS 恰好 = 有卷归属的族（%s）" % str(owned),
		VolumeAuditClass.DIR_KINDS.keys().size() == owned.size()
		and _same_set(VolumeAuditClass.DIR_KINDS.keys(), owned))
	var fingerprint = load("res://scripts/systems/assembly/volume_fingerprint.gd")
	_check("派生：指纹 CONTENT_KINDS 恰好 = 有卷归属的族",
		_same_set(fingerprint.CONTENT_KINDS, owned))
	var validator = load("res://scripts/systems/assembly/content_validator.gd")
	_check("派生：校验器 VOLUME_CONTENT_DIRS 恰好 = 有卷归属的族目录",
		_same_set(validator.VOLUME_CONTENT_DIRS, families.owned_dirs().values()))
	var registry = load("res://scripts/systems/assembly/content_registry.gd")
	_check("派生：运行时 VOLUME_DIRS 恰好 = 有卷归属的族目录（带尾斜杠）",
		_same_set(registry.VOLUME_DIRS.keys(), owned)
		and _same_set(registry.VOLUME_DIRS.values(), families.volume_dirs().values()))
	_check("V9 白名单由同一张表派生（%s）" % str(families.all_data_dir_names()),
		_same_set(VolumeAuditClass.KNOWN_DATA_FAMILIES, families.all_data_dir_names()))


func _same_set(a: Variant, b: Variant) -> bool:
	var left: Array = []
	for item: Variant in (a as Array if a is Array else (a as Dictionary).keys()):
		left.append(str(item))
	var right: Array = []
	for item: Variant in (b as Array if b is Array else (b as Dictionary).keys()):
		right.append(str(item))
	left.sort()
	right.sort()
	return left == right


## 边界①（2026-12-07）：资产归属三态。以前资产**完全不在隔离面**里：
## vol2 可以直接引用 vol1 的私有立绘；两章共用一张图也没人要求声明 shared。
## 规则：一卷的自有内容只能引用「本卷 or shared」的资产；同一资产被 ≥2 卷引用必须声明 shared。
func _test_asset_ownership() -> void:
	var snap: Dictionary = _base_snapshot()
	snap.asset_ownership = {"shared": ["res://assets/tiles/"],
		"volumes": {"vol1": ["res://assets/ui/story/"]}}
	snap.content.units["vol2_unit"] = {"id": "vol2_unit", "volume": "vol2",
		"pawn": {"body": "res://assets/ui/story/vol1_cg"}}
	var errors: Array = VolumeAuditClass.audit_snapshot(snap)
	_check("V10 抓到「vol2 引用 vol1 私有资产」（%s）" % _brief(errors), _has_code(errors, "V10"))

	var snap2: Dictionary = _base_snapshot()
	snap2.asset_ownership = {"shared": [], "volumes": {}}
	snap2.content.units["vol2_unit"] = {"id": "vol2_unit", "volume": "vol2",
		"icon": "res://assets/ui/button/common.png"}
	snap2.content.units["vol1_unit"]["icon"] = "res://assets/ui/button/common.png"
	var errors2: Array = VolumeAuditClass.audit_snapshot(snap2)
	_check("V10 抓到「两卷共用资产未声明 shared」（%s）" % _brief(errors2), _has_code(errors2, "V10"))

	var snap3: Dictionary = _base_snapshot()
	snap3.asset_ownership = {"shared": ["res://assets/ui/button/"], "volumes": {}}
	snap3.content.units["vol2_unit"] = {"id": "vol2_unit", "volume": "vol2",
		"icon": "res://assets/ui/button/common.png"}
	snap3.content.units["vol1_unit"]["icon"] = "res://assets/ui/button/common.png"
	var errors3: Array = VolumeAuditClass.audit_snapshot(snap3)
	_check("声明 shared 后两卷共用 0 违规（%s）" % _brief(errors3), errors3.is_empty())

	_check("真实仓库有资产归属声明表（res://data/content/asset_ownership.json）",
		FileAccess.file_exists(VolumeAuditClass.ASSET_OWNERSHIP_PATH))
	var table: Dictionary = VolumeAuditClass.load_asset_ownership()
	_check("声明表能被解析且 shared 非空（%d 条）" % (table.get("shared", []) as Array).size(),
		not table.is_empty() and not (table.get("shared", []) as Array).is_empty())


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
			"equipments": {"shared_gear": {"id": "shared_gear", "volume": "shared", "slot": "gear"}},
			"reactions": {"shared_reaction": {"id": "shared_reaction", "volume": "shared"}},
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
