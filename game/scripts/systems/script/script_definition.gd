class_name ScriptDefinition
extends RefCounted
## 剧本数据（纯数据 + 校验，无 Node / 无 UI / 无战斗依赖）。
##
## 格式见 doc/关卡说明/妖精村/剧本协议.md：
##   { "version": 1, "retry": "chapter", "chapters": [ { "id", "title", "steps": [ ... ] } ] }
## 一个 step 要么是 **等待**（wait），要么是 **动作**（op）：
##   { "wait": { "type": "cell_reached", ... } }
##   { "op": "say", "speaker": "...", "text": "...", "advance": "click" }

const TRIGGERS: Array[String] = [
	"chapter_start", "time", "cell_reached", "interact", "press_key", "wave_cleared",
	"kill_count", "targets_remaining", "flag", "weapon_fired", "aim_armed", "ap_spent_at_least", "level_start",
	"moved", "reloaded", "region_entered",
]
const ACTIONS: Array[String] = [
	"say", "narrate", "objective_set", "objective_clear", "wait", "camera", "move_unit",
	"spawn_unit", "remove_unit", "set_background", "scene_change", "gate", "bgm", "sfx",
	"chapter_done", "level_clear", "battle_start", "enemies_leave", "remove_targets", "beacon", "lead_unit", "refill_ammo",
	"input_lock", "cine", "wave_force_clear",
	# 内部动作：重试本章 / 本章被跳过时由 runner 发出，场景据此回滚本章副作用（AGENTS §8.3 状态所有权）
	"chapter_restart",
]

var version: int = 0
var retry: String = "chapter"
var chapters: Array = []
var errors: Array[String] = []


static func from_dict(data: Variant) -> ScriptDefinition:
	var definition := ScriptDefinition.new()
	definition._load(data)
	return definition


func is_valid() -> bool:
	return errors.is_empty() and not chapters.is_empty()


func _load(data: Variant) -> void:
	if not (data is Dictionary):
		errors.append("script 不是对象")
		return
	var dict: Dictionary = data
	version = int(dict.get("version", 0))
	if version != 1:
		errors.append("script.version 只能是 1（实际 %s）" % str(dict.get("version", "缺")))
	retry = str(dict.get("retry", "chapter"))
	if retry != "chapter" and retry != "level":
		errors.append("script.retry 只能是 chapter / level（实际 %s）" % retry)
	var raw_chapters: Variant = dict.get("chapters", [])
	if not (raw_chapters is Array) or (raw_chapters as Array).is_empty():
		errors.append("script.chapters 必须是非空数组")
		return
	var seen: Dictionary = {}
	for index: int in (raw_chapters as Array).size():
		var raw: Variant = (raw_chapters as Array)[index]
		if not (raw is Dictionary):
			errors.append("第 %d 章不是对象" % index)
			continue
		var chapter: Dictionary = raw
		var id: String = str(chapter.get("id", ""))
		if id.is_empty():
			errors.append("第 %d 章缺 id" % index)
			continue
		if seen.has(id):
			errors.append("章节 id 重复：%s" % id)
			continue
		seen[id] = true
		var steps: Variant = chapter.get("steps", [])
		if not (steps is Array):
			errors.append("章节 %s 的 steps 不是数组" % id)
			continue
		chapters.append({"id": id, "title": str(chapter.get("title", id)), "steps": _validate_steps(id, steps)})


func _validate_steps(chapter_id: String, steps: Array) -> Array:
	var out: Array = []
	for index: int in steps.size():
		var raw: Variant = steps[index]
		if not (raw is Dictionary):
			errors.append("%s[%d] 不是对象" % [chapter_id, index])
			continue
		var step: Dictionary = raw
		if step.has("wait") and step.has("op"):
			errors.append("%s[%d] 同时有 wait 和 op（只能二选一）" % [chapter_id, index])
			continue
		if step.has("wait"):
			var wait: Variant = step["wait"]
			if not (wait is Dictionary):
				errors.append("%s[%d].wait 不是对象" % [chapter_id, index])
				continue
			var kind: String = str((wait as Dictionary).get("type", ""))
			if kind not in TRIGGERS:
				errors.append("%s[%d].wait.type 非法：%s" % [chapter_id, index, kind])
				continue
			out.append({"wait": wait})
			continue
		var op: String = str(step.get("op", ""))
		if op not in ACTIONS:
			errors.append("%s[%d].op 非法：%s" % [chapter_id, index, op])
			continue
		if op == "say" and str(step.get("text", "")).is_empty():
			errors.append("%s[%d] say 缺 text" % [chapter_id, index])
			continue
		out.append(step)
	return out
