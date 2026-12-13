class_name VolumeScope
extends RefCounted
## 章节作用域（DEVELOPMENT.md §7.2 第 3 道防线）：一个战斗只允许加载「本卷 + shared」的内容。
##
## 与静态审计的分工：
##   VolumeAudit   —— 提交前，扫全库关系（跨章引用、共享池、进度声明）。
##   VolumeScope   —— 开战前，按**这张关卡实际引用到的 id** 再核一遍（拦住静态漏网/运行期拼装）。
## 失败语义：**拒绝开战**并留痕（控制台 + HUD + Reject），绝不「跳过这个单位继续打」。

const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")

## 本关卡所属卷（空 = 没声明，等于不可用）
var volume: String = ""
## 允许出现的卷：{本卷, shared}
var allowed: Array[String] = []
## 违规记录：[{code, detail}]
var violations: Array[Dictionary] = []
## 测试用：覆盖「某个 id 属于哪一卷」的查表（默认查 ContentRegistry）
var owners_override: Dictionary = {}


## 建立作用域；返回 setup 之后的违规（缺 volume 也会记一条）。
func setup(level_volume: String) -> Array[Dictionary]:
	violations.clear()
	volume = level_volume
	allowed.clear()
	if not volume.is_empty():
		allowed.append(volume)
		allowed.append("shared")
	if volume.is_empty():
		violations.append(_v("V0", "关卡没有声明 volume 归属"))
	return violations


func is_valid() -> bool:
	return violations.is_empty() and not volume.is_empty()


func allows(owner_volume: String) -> bool:
	return allowed.has(owner_volume)


## 某个内容 id 是否允许在本局出现。
func allows_content(kind: String, id: String) -> bool:
	if id.is_empty():
		return true
	var owner: String = volume_of(kind, id)
	if owner.is_empty():
		return true   # 查不到归属：交给静态审计/校验器报，不在这里二次判死
	return allows(owner)


## 一条内容属于哪一卷（可被 owners_override 覆盖，供测试注入）。
func volume_of(kind: String, id: String) -> String:
	var family: Dictionary = owners_override.get(kind, {}) as Dictionary
	if family.has(id):
		return str(family[id])
	return ContentRegistryClass.volume_of(kind, id)


## 按一张关卡数据核一遍：本卷 + shared 之外的单位/武器一律记违规。
func check_level(level_data: Dictionary) -> Array[Dictionary]:
	_refresh_allowed(level_data)
	_check_entries(level_data.get("units", []), "关卡 units")
	for wave: Variant in (level_data.get("waves", []) as Array):
		if wave is Dictionary:
			_check_entries((wave as Dictionary).get("units", []), "关卡 waves")
	_check_entries(level_data.get("idle_units", []), "关卡 idle_units")
	var script: Dictionary = level_data.get("script", {}) as Dictionary
	for chapter: Variant in (script.get("chapters", []) as Array):
		if not (chapter is Dictionary):
			continue
		for step: Variant in ((chapter as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "spawn_unit":
				_check_entries([((step as Dictionary).get("entry", {}))], "剧本 spawn_unit")
	return violations


# ---------------------------------------------------------------- 边界②：引用链（2026-12-07）

## 运行期**引用链**核验：不只查关卡直接引用的单位/武器，还要沿
## 「单位 → 技能 / 主副武器 / 护甲·小道具 / 反应 / AI profile → 技能 Hediff」再走一遍。
## 静态审计（VolumeAudit）仍是第一道防线；这一层保证「手改数据、没跑 check_volumes」时也**拒绝开战**。
func check_content_chain(level_data: Dictionary) -> Array[Dictionary]:
	_refresh_allowed(level_data)
	for config_id: String in _level_unit_configs(level_data):
		_check_unit_chain(config_id)
	return _dedupe(violations)


## 关卡里出现的所有「单位配置 id」（初始 / 波次 / 引导 NPC / 剧本 spawn）。
func _level_unit_configs(level_data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	_collect_config_ids(level_data.get("units", []), out)
	for wave: Variant in (level_data.get("waves", []) as Array):
		if wave is Dictionary:
			_collect_config_ids((wave as Dictionary).get("units", []), out)
	_collect_config_ids(level_data.get("idle_units", []), out)
	var script: Dictionary = level_data.get("script", {}) as Dictionary
	for chapter: Variant in (script.get("chapters", []) as Array):
		if not (chapter is Dictionary):
			continue
		for step: Variant in ((chapter as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "spawn_unit":
				_collect_config_ids([((step as Dictionary).get("entry", {}))], out)
	return out


func _collect_config_ids(entries: Variant, out: Array[String]) -> void:
	if not (entries is Array):
		return
	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var config_id: String = str((entry as Dictionary).get("config", ""))
		if not config_id.is_empty() and not out.has(config_id):
			out.append(config_id)


## 一个单位配置的整条引用链。
func _check_unit_chain(config_id: String) -> void:
	# 单位本身越界已经在 check_level 报过，不重复
	if not allows_content("units", config_id):
		return
	var config: Dictionary = ContentRegistryClass.load_unit_config(config_id)
	if config.is_empty():
		violations.append(_v("V2", "单位配置读不到：%s（无法判定章节归属，拒绝开战）" % config_id))
		return
	var equipment: Dictionary = config.get("equipment", {}) as Dictionary
	# 空槽在数据里是 JSON null（不是缺键）：str(null) 会变成 "null" 去查 weapons/null.json，
	# 于是每个没配副武器的单位都会喷一条假错误。空槽 = 没有引用，直接跳过。
	for slot: String in ["main", "side"]:
		var weapon_id: Variant = equipment.get(slot, "")
		if weapon_id == null:
			continue
		_check_kind("weapons", str(weapon_id), "单位 %s 的 %s 武器" % [config_id, slot])
	for slot: String in ["armor", "gear"]:
		var gear_id: Variant = equipment.get(slot, "")
		if gear_id == null:
			continue
		_check_kind("equipments", str(gear_id), "单位 %s 的 %s 装备" % [config_id, slot])
	_check_kind("ai", str(config.get("ai_profile", "")), "单位 %s 的 AI profile" % config_id)
	for raw: Variant in (config.get("reactions", []) as Array):
		_check_kind("reactions", str(raw), "单位 %s 的反应" % config_id)
	for raw: Variant in (config.get("skills", []) as Array):
		if not (raw is String):
			continue   # 内嵌技能对象没有独立 id/归属，交给静态审计的 schema 校验
		var skill_id: String = str(raw)
		if not _check_kind("skills", skill_id, "单位 %s 的技能" % config_id):
			continue
		_check_skill_hediffs(skill_id)


## 技能 → Hediff（引用链第二层）。
func _check_skill_hediffs(skill_id: String) -> void:
	var skill: Dictionary = ContentRegistryClass.load_skill(skill_id)
	if skill.is_empty():
		return
	_check_kind("hediffs", str(skill.get("hediff", "")), "技能 %s 的 hediff" % skill_id)
	_check_kind("hediffs", str(skill.get("apply_hediff", "")), "技能 %s 的 apply_hediff" % skill_id)
	for raw: Variant in (skill.get("hediffs", []) as Array):
		_check_kind("hediffs", str(raw), "技能 %s 的 hediffs" % skill_id)


## 若该 id 存在归属且不属于本卷：记一条违规并返回 false。
func _check_kind(kind: String, id: String, where: String) -> bool:
	if id.is_empty():
		return true
	if allows_content(kind, id):
		return true
	violations.append(_v("V2", "%s：%s 属于 %s（本局只允许 %s）" % [
		where, id, volume_of(kind, id), str(allowed)]))
	return false


func _refresh_allowed(level_data: Dictionary) -> void:
	if volume.is_empty():
		setup(str(level_data.get("volume", "")))
		return
	if allowed.is_empty():
		allowed.append(volume)
		allowed.append("shared")


## 同一段详情只留一条（引用链会重复走到同一个 id）。
func _dedupe(source: Array[Dictionary]) -> Array[Dictionary]:
	var seen: Dictionary = {}
	var out: Array[Dictionary] = []
	for item: Dictionary in source:
		var key: String = str(item.get("code", "")) + "|" + str(item.get("detail", ""))
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out


func _check_entries(entries: Variant, where: String) -> void:
	if not (entries is Array):
		return
	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var dict: Dictionary = entry as Dictionary
		var config_id: String = str(dict.get("config", ""))
		if not config_id.is_empty() and not allows_content("units", config_id):
			violations.append(_v("V2", "%s：单位 %s 属于 %s（本局只允许 %s）" % [
				where, config_id, volume_of("units", config_id), str(allowed)]))
		var weapon_id: String = str(dict.get("main_weapon", ""))
		if not weapon_id.is_empty() and not allows_content("weapons", weapon_id):
			violations.append(_v("V2", "%s：武器 %s 属于 %s（本局只允许 %s）" % [
				where, weapon_id, volume_of("weapons", weapon_id), str(allowed)]))


func _v(code: String, detail: String) -> Dictionary:
	return {"code": code, "detail": detail}
