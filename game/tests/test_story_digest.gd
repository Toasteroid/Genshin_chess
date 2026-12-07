extends SceneTree
## 剧本控制流 digest（边界③ 2026-12-07）：
##   ① 确定性：同一份数据两次算出的 digest 相同；
##   ② 真实关卡能走完（不死等），章节数与数据一致，动作记录非空；
##   ③ 敏感性：改台词 / 改等待条件 / 删一步 —— digest 必须变（否则这个 oracle 是摆设）；
##   ④ SKIP 摘要：每章都有 skip 统计，且至少有章节真有「补跑」（跳过时世界副作用不会被吞）。
## 覆盖边界（写清）：不渲染镜头/立绘/CG/音效，战斗分支由 volume_digest 的对局覆盖。

const StoryDigestClass = preload("res://scripts/systems/script/story_digest.gd")
const LEVEL_PATH: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 剧本控制流 digest ===")
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_PATH))
	_check("关卡能解析（%s）" % LEVEL_PATH, not level.is_empty())
	var first: Dictionary = StoryDigestClass.of_level(level)
	var second: Dictionary = StoryDigestClass.of_level(level)
	_test_determinism(first, second)
	_test_coverage(level, first)
	_test_sensitivity(level, first)
	_test_skip_summary(first)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_determinism(a: Dictionary, b: Dictionary) -> void:
	_check("digest 非空（%s）" % str(a.get("digest", "")).left(12), not str(a.get("digest", "")).is_empty())
	_check("同一份数据两次 digest 相同", str(a.get("digest", "")) == str(b.get("digest", "")))
	_check("剧本能走完（stuck=%s，卡在 %s）" % [str(a.get("stuck")), str(a.get("stuck_at", {}))],
		not bool(a.get("stuck", true)))


func _test_coverage(level: Dictionary, result: Dictionary) -> void:
	var script: Dictionary = level.get("script", {}) as Dictionary
	var data_chapters: int = (script.get("chapters", []) as Array).size()
	var walked: Array = result.get("chapters", []) as Array
	_check("走到的章节数 == 数据里的章节数（%d）" % data_chapters, walked.size() == data_chapters)
	_check("动作/等待记录非空（%d 条）" % int(result.get("log_size", 0)), int(result.get("log_size", 0)) >= 20)
	var with_steps: int = 0
	for chapter: Dictionary in walked:
		if int(chapter.get("steps", 0)) > 0:
			with_steps += 1
	_check("每章都有步骤（%d/%d）" % [with_steps, walked.size()], with_steps == walked.size())


## 敏感性：改一处就应该变；三种改法分别覆盖「台词」「等待条件」「步骤数量」。
func _test_sensitivity(level: Dictionary, base_result: Dictionary) -> void:
	var baseline: String = str(base_result.get("digest", ""))

	var said: Dictionary = level.duplicate(true)
	if _mutate_first_say(said):
		var changed: Dictionary = StoryDigestClass.of_level(said)
		_check("改一句台词 → digest 变", str(changed.get("digest", "")) != baseline)
	else:
		_check("关卡里有 say 步骤（无法构造敏感性用例）", false)

	var waited: Dictionary = level.duplicate(true)
	if _mutate_first_wait(waited):
		var changed: Dictionary = StoryDigestClass.of_level(waited)
		_check("改一个等待条件类型 → digest 变", str(changed.get("digest", "")) != baseline)
	else:
		_check("关卡里有 wait 步骤（无法构造敏感性用例）", false)

	var removed: Dictionary = level.duplicate(true)
	if _remove_one_step(removed):
		var changed: Dictionary = StoryDigestClass.of_level(removed)
		_check("删掉一步 → digest 变", str(changed.get("digest", "")) != baseline)
	else:
		_check("关卡章节里有可删的步骤（无法构造敏感性用例）", false)


func _test_skip_summary(result: Dictionary) -> void:
	var walked: Array = result.get("chapters", []) as Array
	var has_summary: bool = true
	var replayed_any: bool = false
	for chapter: Dictionary in walked:
		if not chapter.has("skip_replayed"):
			has_summary = false
		if int(chapter.get("skip_replayed", 0)) > 0:
			replayed_any = true
	_check("每章都有 SKIP 补跑摘要", has_summary)
	_check("至少一章在跳过时真有世界副作用要补跑（否则摘要没意义）", replayed_any)


func _mutate_first_say(level: Dictionary) -> bool:
	for chapter: Dictionary in (level.get("script", {}).get("chapters", []) as Array):
		for step: Dictionary in (chapter.get("steps", []) as Array):
			if str(step.get("op", "")) == "say":
				step["text"] = str(step.get("text", "")) + "（改）"
				return true
	return false


func _mutate_first_wait(level: Dictionary) -> bool:
	for chapter: Dictionary in (level.get("script", {}).get("chapters", []) as Array):
		for step: Dictionary in (chapter.get("steps", []) as Array):
			if step.has("wait") and step["wait"] is Dictionary:
				var wait: Dictionary = step["wait"]
				var current: String = str(wait.get("type", ""))
				wait["type"] = "flag" if current != "flag" else "kill_count"
				wait["name"] = "digest_probe_flag"
				wait["count"] = 1
				return true
	return false


func _remove_one_step(level: Dictionary) -> bool:
	for chapter: Dictionary in (level.get("script", {}).get("chapters", []) as Array):
		var steps: Array = chapter.get("steps", []) as Array
		if steps.size() > 1:
			steps.remove_at(steps.size() - 1)
			return true
	return false


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
