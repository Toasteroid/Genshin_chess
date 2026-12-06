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
	if volume.is_empty():
		setup(str(level_data.get("volume", "")))
	else:
		allowed.clear()
		allowed.append(volume)
		allowed.append("shared")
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
