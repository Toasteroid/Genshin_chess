extends SceneTree
## SKIP 规划器（StorySkipPlanner）契约 —— 这是「跳过模块」本身的守卫。
##
## 用户 2026-12-05 关注点：SKIP 不能是"每章手写一遍模拟"，而要是一个可复用机制：
## 读一章里所有会造成世界副作用的动作，一键补跑。这个套件就把这份分类表和规划算法钉住。
##
## 运行：godot --headless --path game -s res://tests/test_story_skip_planner.gd

const LEVEL: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== SKIP 规划器契约 ===")
	_test_full_classification()
	_test_policies()
	_test_plan_order_and_shape()
	_test_derive_from_wait()
	_test_report()
	_test_real_chapter()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## ① 每个剧本动作都必须被分类（新增 op 忘了登记 -> 这里红）。
func _test_full_classification() -> void:
	var missing: Array = StorySkipPlanner.unclassified_ops(ScriptDefinition.ACTIONS)
	_check("ScriptDefinition.ACTIONS 全部被分类（缺：%s）" % str(missing), missing.is_empty())
	_check("分类表非空（%d 条）" % StorySkipPlanner.classified_ops().size(),
		StorySkipPlanner.classified_ops().size() >= ScriptDefinition.ACTIONS.size())


## ② 关键动作的取舍方向必须正确。
func _test_policies() -> void:
	var replay: Array[String] = ["spawn_unit", "remove_unit", "remove_targets", "enemies_leave",
		"battle_start", "refill_ammo", "move_unit", "scene_change"]
	var drop: Array[String] = ["say", "narrate", "objective_set", "objective_clear", "camera",
		"lead_unit", "beacon", "input_lock", "cine", "chapter_done"]
	for op: String in replay:
		_check("%s 是补跑" % op, StorySkipPlanner.policy_of(op) == StorySkipPlanner.Policy.REPLAY)
	for op: String in drop:
		_check("%s 是丢弃" % op, StorySkipPlanner.policy_of(op) == StorySkipPlanner.Policy.DROP)


## ③ 规划结果：按原顺序、带 world_skip 标记、不含表现动作。
func _test_plan_order_and_shape() -> void:
	var chapter: Dictionary = {
		"id": "probe",
		"steps": [
			{"op": "spawn_unit", "entry": {"config": "visage"}},
			{"op": "say", "text": "别说话"},
			{"op": "remove_targets", "cells": [[1, 1]]},
			{"op": "narrate", "text": "旁白"},
			{"op": "battle_start"},
			{"wait": {"type": "wave_cleared", "wave": 1}},
		],
	}
	var plan: Array = StorySkipPlanner.plan(chapter)
	var ops: Array = []
	for raw: Variant in plan:
		ops.append(str((raw as Dictionary).get("op", "")))
	_check("补跑序列按原顺序（%s）" % str(ops),
		ops == ["spawn_unit", "remove_targets", "battle_start", "wave_force_clear"])
	var all_flagged: bool = true
	for raw: Variant in plan:
		if not bool((raw as Dictionary).get("world_skip", false)):
			all_flagged = false
	_check("每个补跑动作都带 world_skip 标记", all_flagged)
	var has_dropped: bool = false
	for raw: Variant in plan:
		if str((raw as Dictionary).get("op", "")) in ["say", "narrate"]:
			has_dropped = true
	_check("表现动作不会进补跑序列", not has_dropped)


## ④ 从 wait 推导补跑动作：等「第 N 波清空」-> 补 wave_force_clear。
func _test_derive_from_wait() -> void:
	var chapter: Dictionary = {"id": "probe", "steps": [{"wait": {"type": "wave_cleared", "wave": 2}}]}
	var plan: Array = StorySkipPlanner.plan(chapter)
	_check("等第 2 波清空 -> 推导出 wave_force_clear(2)",
		plan.size() == 1 and str((plan[0] as Dictionary).get("op", "")) == "wave_force_clear"
		and int((plan[0] as Dictionary).get("wave", 0)) == 2)
	var other: Dictionary = {"id": "probe", "steps": [{"wait": {"type": "time", "seconds": 1.0}}]}
	_check("其它 wait 不推导出任何动作", StorySkipPlanner.plan(other).is_empty())


## ⑤ 摘要：补跑/丢弃/推导各多少。
func _test_report() -> void:
	var chapter: Dictionary = {"id": "probe", "steps": [
		{"op": "battle_start"},
		{"op": "say", "text": "x"},
		{"op": "narrate", "text": "y"},
		{"wait": {"type": "wave_cleared", "wave": 1}},
	]}
	var report: Dictionary = StorySkipPlanner.report(chapter)
	_check("摘要：补跑 1 个（%s）" % str(report["replayed"]),
		(report["replayed"] as Array) == ["battle_start"])
	_check("摘要：丢弃 2 个（%s）" % str(report["dropped"]),
		(report["dropped"] as Array).size() == 2)
	_check("摘要：推导 1 个（%s）" % str(report["derived"]),
		(report["derived"] as Array) == ["wave_force_clear"])


## ⑥ 真实章节：妖精村的教学三必须补跑 battle_start + refill_ammo + remove_targets。
func _test_real_chapter() -> void:
	var raw: Dictionary = ConfigLoader.read_json(LEVEL)
	var chapters: Array = (raw.get("script", {}) as Dictionary).get("chapters", []) as Array
	var t3: Dictionary = {}
	for raw_ch: Variant in chapters:
		if str((raw_ch as Dictionary).get("id", "")) == "tutorial_3":
			t3 = raw_ch as Dictionary
			break
	_check("读到教学三章节", not t3.is_empty())
	if t3.is_empty():
		return
	var report: Dictionary = StorySkipPlanner.report(t3)
	var replayed: Array = report["replayed"]
	_check("教学三补跑含 battle_start（不补就不刷怪）", replayed.has("battle_start"))
	_check("教学三不再补跑 refill_ammo（用户 2026-12-06 移除）", not replayed.has("refill_ammo"))
	var level_text: String = FileAccess.get_file_as_string(LEVEL)
	_check("关卡数据里没有 refill_ammo", not level_text.contains("refill_ammo"))
	_check("教学三补跑含 remove_targets（清练习靶）", replayed.has("remove_targets"))
	_check("教学三不补跑对白/镜头", not replayed.has("say") and not replayed.has("camera"))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
