extends SceneTree
## StoryRunner 守卫（纯逻辑，无 UI / 无战斗场景）。
## 覆盖：章节推进、等待触发、say 要等对话播完、重试本章、SKIP 本章、非法数据被拒。

const Definition = preload("res://scripts/systems/script/script_definition.gd")
const Runner = preload("res://scripts/systems/script/story_runner.gd")
const World = preload("res://scripts/systems/script/script_world.gd")

var _checks: int = 0
var _failures: int = 0


class FakeWorld extends "res://scripts/systems/script/script_world.gd":
	var cells: Dictionary = {}
	var flags: Dictionary = {}
	var waves: Dictionary = {}
	var busy: bool = false
	var interact: Dictionary = {}
	var kills: Dictionary = {}
	var seconds_since_chapter: float = 0.0

	func unit_at(unit_id: int, cell: Vector2i, radius: int = 0) -> bool:
		return cells.get(unit_id, null) != null and _near(cells[unit_id], cell, radius)

	func _near(a: Vector2i, b: Vector2i, radius: int) -> bool:
		return maxi(absi(a.x - b.x), absi(a.y - b.y)) <= radius

	func flag(name: String) -> bool:
		return bool(flags.get(name, false))

	func set_flag(name: String) -> void:
		flags[name] = true

	func wave_cleared(wave_id: int) -> bool:
		return bool(waves.get(wave_id, false))

	func interact_pressed(unit_id: int, target: String, key: String = "F") -> bool:
		return bool(interact.get("%d|%s|%s" % [unit_id, target, key], false))

	func dialogue_busy() -> bool:
		return busy

	func chapter_seconds() -> float:
		return seconds_since_chapter

	func kill_count(side: int) -> int:
		return int(kills.get(side, 0))

	func targets_remaining() -> int:
		return int(flags.get("targets", 0))

	var moved: Dictionary = {}
	var reloaded_units: Dictionary = {}
	var fired: Dictionary = {}
	var fired_ap: Dictionary = {}

	func moved_ap(unit_id: int) -> int:
		return int(moved.get(unit_id, 0))

	func reloaded(unit_id: int) -> bool:
		return bool(reloaded_units.get(unit_id, false))

	func weapon_fired(unit_id: int, slot: String) -> bool:
		return bool(fired.get("%d|%s" % [unit_id, slot], false))

	func weapon_fired_ap(unit_id: int, slot: String) -> int:
		return int(fired_ap.get("%d|%s" % [unit_id, slot], -1))


func _initialize() -> void:
	print("=== 剧本运行时（StoryRunner）===")
	_test_definition_validation()
	_test_chapter_flow()
	_test_say_waits_for_dialogue()
	_test_wait_triggers()
	_test_weapon_fired_ap()
	_test_retry_and_skip()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_definition_validation() -> void:
	var bad: Definition = Definition.from_dict({"version": 2, "chapters": []})
	_check("version 只能 1", not bad.is_valid() and _has(bad.errors, "version"))
	var dup: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "a", "steps": []}, {"id": "a", "steps": []},
	]})
	_check("章节 id 不能重复", not dup.is_valid() and _has(dup.errors, "重复"))
	var badop: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "a", "steps": [{"op": "teleport_everything"}]},
	]})
	_check("未知 op 被拒", not badop.is_valid() and _has(badop.errors, "op 非法"))
	var badwait: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "a", "steps": [{"wait": {"type": "pray"}}]},
	]})
	_check("未知 wait 被拒", not badwait.is_valid() and _has(badwait.errors, "wait.type 非法"))
	var both: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "a", "steps": [{"op": "say", "text": "x", "wait": {"type": "flag", "name": "f"}}]},
	]})
	_check("wait 与 op 不能同时出现", not both.is_valid())
	var ok: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "a", "title": "教学一", "steps": [{"op": "say", "text": "你好"}]},
	]})
	_check("合法数据通过校验", ok.is_valid() and ok.chapters.size() == 1)


func _test_chapter_flow() -> void:
	var definition: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"op": "objective_set", "text": "走到沃雅妮莎身边"},
			{"wait": {"type": "flag", "name": "go"}},
		]},
		{"id": "c2", "steps": [{"op": "objective_clear"}]},
	]})
	var world: FakeWorld = FakeWorld.new()
	var runner: Runner = Runner.new()
	var actions: Array = []
	var chapters: Array = []
	runner.action_requested.connect(func(a: Dictionary) -> void: actions.append(a))
	runner.chapter_started.connect(func(id: String) -> void: chapters.append(id))
	_check("setup 成功", runner.setup(definition, world))
	runner.start()
	_check("第一章开始", chapters == ["c1"] and runner.current_chapter() == "c1")
	_check("objective_set 被发出（%s）" % str(actions), _has_op(actions, "objective_set"))
	world.set_flag("go")
	runner.tick(0.1)
	_check("触发满足后第一章结束进第二章", runner.current_chapter() == "c2" and chapters == ["c1", "c2"])
	runner.tick(0.1)
	_check("全部章节跑完 → finished", not runner.is_running())


func _test_say_waits_for_dialogue() -> void:
	var definition: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"op": "say", "speaker": "沃雅妮莎", "text": "你觉得，至冬有几个冬天？", "advance": "click"},
			{"op": "objective_set", "text": "台词播完才设置目标"},
		]},
	]})
	var world: FakeWorld = FakeWorld.new()
	var runner: Runner = Runner.new()
	var actions: Array = []
	runner.action_requested.connect(func(a: Dictionary) -> void: actions.append(a))
	runner.setup(definition, world)
	world.busy = true
	runner.start()
	runner.tick(0.1)
	_check("对话没播完时不往下走", _count_op(actions, "objective_set") == 0)
	world.busy = false
	runner.tick(0.1)
	_check("对话播完后继续（objective_set 出现）", _count_op(actions, "objective_set") == 1)


func _test_wait_triggers() -> void:
	var definition: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"wait": {"type": "cell_reached", "unit": 1, "cell": [48, 45], "radius": 1}},
			{"op": "objective_set", "text": "到了"},
		]},
	]})
	var world: FakeWorld = FakeWorld.new()
	var runner: Runner = Runner.new()
	var actions: Array = []
	runner.action_requested.connect(func(a: Dictionary) -> void: actions.append(a))
	runner.setup(definition, world)
	runner.start()
	runner.tick(0.1)
	_check("没走到时停住", _count_op(actions, "objective_set") == 0)
	world.cells[1] = Vector2i(47, 45)
	runner.tick(0.1)
	_check("走到半径内就继续", _count_op(actions, "objective_set") == 1)

	# 交互 / 波次 / 标记 / 击杀 / 靶子
	var def2: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"wait": {"type": "interact", "unit": 1, "target": "vodyanitsa", "key": "F"}},
			{"wait": {"type": "wave_cleared", "wave": 1}},
			{"wait": {"type": "flag", "name": "done"}},
			{"wait": {"type": "kill_count", "side": 1, "count": 2}},
			{"wait": {"type": "targets_remaining", "count": 0}},
			{"op": "chapter_done"},
		]},
	]})
	var w2: FakeWorld = FakeWorld.new()
	var r2: Runner = Runner.new()
	var a2: Array = []
	r2.action_requested.connect(func(a: Dictionary) -> void: a2.append(a))
	r2.setup(def2, w2)
	r2.start()
	r2.tick(0.1)
	_check("等交互时停住", r2.current_step() == 1)
	w2.interact["1|vodyanitsa|F"] = true
	r2.tick(0.1)
	r2.tick(0.1)
	_check("交互过了等波次（step=%d）" % r2.current_step(), r2.current_step() == 2)
	w2.waves[1] = true
	r2.tick(0.1)
	r2.tick(0.1)
	w2.set_flag("done")
	r2.tick(0.1)
	r2.tick(0.1)
	w2.kills[1] = 2
	r2.tick(0.1)
	r2.tick(0.1)
	w2.flags["targets"] = 0
	r2.tick(0.1)
	_check("所有触发满足后本章完成", not r2.is_running() or r2.current_chapter() == "")

	# moved（≤1 AP）与 reloaded：先不满足，记录后才满足
	var def3: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"wait": {"type": "moved", "unit": 1, "max_ap": 1}},
			{"wait": {"type": "reloaded", "unit": 1}},
			{"op": "chapter_done"},
		]},
	]})
	var w3: FakeWorld = FakeWorld.new()
	var r3: Runner = Runner.new()
	var chapters3: Array = []
	r3.chapter_started.connect(func(id: String) -> void: chapters3.append(id))
	r3.setup(def3, w3)
	r3.start()
	r3.tick(0.1)
	_check("没移动时 moved 不满足", r3.current_step() == 1)
	w3.moved[1] = 2
	r3.tick(0.1)
	_check("移动 2 AP 不满足「≤1 AP」", r3.current_step() == 1)
	w3.moved[1] = 1
	r3.tick(0.1)
	r3.tick(0.1)
	_check("移动 1 AP 后进入 reloaded 等待（step=%d）" % r3.current_step(), r3.current_step() == 2)
	w3.reloaded_units[1] = true
	r3.tick(0.1)
	_check("换弹后本章完成", not r3.is_running())


func _test_weapon_fired_ap() -> void:
	var definition: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"wait": {"type": "weapon_fired", "unit": 1, "slot": "main", "ap": 1}},
			{"op": "objective_set", "text": "AP1 主武器已开火"},
		]},
	]})
	var world: FakeWorld = FakeWorld.new()
	var runner: Runner = Runner.new()
	var actions: Array = []
	runner.action_requested.connect(func(a: Dictionary) -> void: actions.append(a))
	runner.setup(definition, world)
	runner.start()
	world.fired["1|main"] = true
	world.fired_ap["1|main"] = 2
	runner.tick(0.1)
	_check("AP=2 开火不满足 AP=1 条件", _count_op(actions, "objective_set") == 0)
	world.fired_ap["1|main"] = 1
	runner.tick(0.1)
	_check("AP=1 开火满足武器条件", _count_op(actions, "objective_set") == 1)


func _test_retry_and_skip() -> void:
	var definition: Definition = Definition.from_dict({"version": 1, "chapters": [
		{"id": "c1", "steps": [
			{"op": "objective_set", "text": "第一步"},
			{"wait": {"type": "flag", "name": "never"}},
			{"op": "objective_set", "text": "不会到"},
		]},
		{"id": "c2", "steps": [{"op": "level_clear"}]},
	]})
	var world: FakeWorld = FakeWorld.new()
	var runner: Runner = Runner.new()
	var actions: Array = []
	var chapters: Array = []
	runner.action_requested.connect(func(a: Dictionary) -> void: actions.append(a))
	runner.chapter_started.connect(func(id: String) -> void: chapters.append(id))
	runner.setup(definition, world)
	runner.start()
	runner.retry_chapter()
	_check("重试本章：回到 c1 并发出 chapter_restart", runner.current_chapter() == "c1" and _has_op(actions, "chapter_restart"))
	runner.skip_chapter()
	_check("SKIP：本章算完成，进下一章（%s）" % runner.current_chapter(), runner.current_chapter() == "c2")
	runner.tick(0.1)
	_check("最后一章 level_clear 后结束", not runner.is_running())


func _has(errors: Array, needle: String) -> bool:
	for error: String in errors:
		if error.contains(needle):
			return true
	return false


func _has_op(actions: Array, op: String) -> bool:
	return _count_op(actions, op) > 0


func _count_op(actions: Array, op: String) -> int:
	var n: int = 0
	for action: Dictionary in actions:
		if str(action.get("op", "")) == op:
			n += 1
	return n


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
