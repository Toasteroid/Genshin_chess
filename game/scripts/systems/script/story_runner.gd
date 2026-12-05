class_name StoryRunner
extends RefCounted
## 剧本运行时（纯逻辑，无 Node / 无 UI / 无战斗依赖）。
##
## 依赖方向：StoryRunner → ScriptDefinition（数据）+ ScriptWorld（只读接口）。
## 它**不做**的事：不播动画、不弹对话、不生成单位、不改战斗状态；
## 需要表现或改状态时只发 action_requested，由场景（ui 层）执行。
##
## 用法：
##   runner.setup(ScriptDefinition.from_dict(level["script"]), world)
##   runner.start()
##   每帧 runner.tick(delta)
##   场景接 runner.action_requested 执行动作；say 动作要等对话播完（world.dialogue_busy() == false）

signal chapter_started(chapter_id: String)
signal chapter_completed(chapter_id: String)
signal action_requested(action: Dictionary)
signal finished()
signal stopped(reason: String)

var definition: ScriptDefinition = null
var world: ScriptWorld = null

var _chapter: int = -1
var _step: int = 0
var _waiting: Dictionary = {}
var _wait_base: float = 0.0
var _seconds: float = 0.0
var _running: bool = false


func setup(p_definition: ScriptDefinition, p_world: ScriptWorld) -> bool:
	if p_definition == null or not p_definition.is_valid():
		return false
	if p_world == null:
		return false
	definition = p_definition
	world = p_world
	return true


func start() -> void:
	if definition == null or world == null:
		return
	_running = true
	_enter_chapter(0)


## 从指定章节开始（失败重试「当前章节」用）；找不到返回 false。
func start_at_chapter(chapter_id: String) -> bool:
	if definition == null or world == null:
		return false
	for index: int in definition.chapters.size():
		if str((definition.chapters[index] as Dictionary).get("id", "")) == chapter_id:
			_running = true
			_enter_chapter(index)
			return true
	return false


func is_running() -> bool:
	return _running


func current_chapter() -> String:
	if definition == null or _chapter < 0 or _chapter >= definition.chapters.size():
		return ""
	return str((definition.chapters[_chapter] as Dictionary).get("id", ""))


func current_step() -> int:
	return _step


## 当前正在等待的原始 wait 配置（空 = 没在等）；只读副本，表现层用来画目标格。
func current_wait() -> Dictionary:
	return _waiting.duplicate(true)


func tick(delta: float) -> void:
	if not _running:
		return
	_seconds += delta
	_advance()


## 本章重试：回到本章开头（场景收到 chapter_restart 后回滚本章副作用）。
func retry_chapter() -> void:
	if not _running:
		return
	var id := current_chapter()
	action_requested.emit({"op": "chapter_restart", "chapter": id})
	_enter_chapter(_chapter)


## 跳过本章时**必须落地**的世界副作用。
## 为什么（用户 2026-12-05）：跳过教学段后，后面章节依赖的前提全没了 ——
##   跳过「主副武器射击」-> 练习靶没被清 -> 行进间射击的 targets_remaining 判定错；
##   跳过「行进间射击」-> 它末尾的 battle_start 没跑 -> 波次永远不刷。
## 所以 SKIP 不是「什么都不做」，而是「对话/等待/镜头丢掉，世界副作用补上」。
const WORLD_OPS: Array[String] = [
	"spawn_unit", "remove_unit", "remove_targets", "enemies_leave",
	"battle_start", "refill_ammo",
	# 流程动作：跳过本章也不能把"进入下一阶段"吞掉（例如最后一章的尾声切换）
	"scene_change",
]


## 跳过本章剩余（SKIP 用）：先把本章的**世界副作用**快进一遍，再算本章完成。
func skip_chapter() -> void:
	if not _running:
		return
	var skipped_id: String = current_chapter()
	action_requested.emit({"op": "chapter_restart", "chapter": skipped_id, "skipped": true})
	if definition != null and _chapter >= 0 and _chapter < definition.chapters.size():
		var steps: Array = (definition.chapters[_chapter] as Dictionary).get("steps", []) as Array
		# ① 世界副作用：刷/撤/清靶/开战/补弹
		for raw_step: Variant in steps:
			var step: Dictionary = raw_step as Dictionary
			if WORLD_OPS.has(str(step.get("op", ""))):
				# 补跑是"尽力而为"：例如本章的 enemies_leave 在场上已经没敌人时不算失败
				var replay: Dictionary = step.duplicate(true)
				replay["world_skip"] = true
				action_requested.emit(replay)
		# ② 本章在等的「前一波已清空」也要补上：
		#    否则下一波（trigger=wave_cleared）永远不会刷 —— 跳过战斗章节的死结。
		for raw_step: Variant in steps:
			var step: Dictionary = raw_step as Dictionary
			var wait: Variant = step.get("wait", null)
			if wait is Dictionary and str((wait as Dictionary).get("type", "")) == "wave_cleared":
				action_requested.emit({
					"op": "wave_force_clear",
					"wave": int((wait as Dictionary).get("wave", 0)),
				})
	_complete_chapter()


func _enter_chapter(index: int) -> void:
	if definition == null or index < 0 or index >= definition.chapters.size():
		_running = false
		finished.emit()
		return
	_chapter = index
	_step = 0
	_waiting = {}
	_seconds = 0.0
	var chapter: Dictionary = definition.chapters[_chapter]
	chapter_started.emit(str(chapter.get("id", "")))
	action_requested.emit({"op": "objective_clear"})
	_advance()


func _complete_chapter() -> void:
	if definition == null or _chapter < 0:
		return
	chapter_completed.emit(current_chapter())
	_enter_chapter(_chapter + 1)


func _advance() -> void:
	var guard: int = 0
	while _running and guard < 512:
		guard += 1
		if not _waiting.is_empty():
			if _wait_satisfied():
				_waiting = {}
				continue
			return
		if _chapter < 0 or _chapter >= definition.chapters.size():
			_running = false
			finished.emit()
			return
		var steps: Array = (definition.chapters[_chapter] as Dictionary).get("steps", [])
		if _step >= steps.size():
			_complete_chapter()
			continue
		var step: Dictionary = steps[_step]
		_step += 1
		if step.has("wait"):
			_waiting = step["wait"] as Dictionary
			_wait_base = _seconds
			continue
		_execute(step)
	if guard >= 512:
		_running = false
		stopped.emit("剧本推进步数超限（疑似死循环）")


func _execute(step: Dictionary) -> void:
	var op: String = str(step.get("op", ""))
	match op:
		"chapter_done":
			_complete_chapter()
		"level_clear":
			_running = false
			finished.emit()
		"wait":
			_waiting = {"type": "time", "seconds": float(step.get("seconds", 0.0))}
			_wait_base = _seconds
		"say", "narrate":
			action_requested.emit(step)
			# 台词要逐句播完才往下走（表现层通过 world.dialogue_busy 报忙闲）
			_waiting = {"type": "dialogue"}
			_wait_base = _seconds
		_:
			action_requested.emit(step)


func _wait_satisfied() -> bool:
	var kind: String = str(_waiting.get("type", ""))
	match kind:
		"dialogue":
			return world != null and not world.dialogue_busy()
		"time":
			return _seconds - _wait_base >= float(_waiting.get("seconds", 0.0))
		"chapter_start":
			return true
		"level_start":
			return true
		"cell_reached":
			return world.unit_at(int(_waiting.get("unit", 0)), _cell_of(_waiting), int(_waiting.get("radius", 0)))
		"interact":
			return world.interact_pressed(int(_waiting.get("unit", 0)), str(_waiting.get("target", "")), str(_waiting.get("key", "F")))
		"press_key":
			return world.interact_pressed(int(_waiting.get("unit", 0)), "", str(_waiting.get("key", "F")))
		"wave_cleared":
			return world.wave_cleared(int(_waiting.get("wave", 0)))
		"kill_count":
			return world.kill_count(int(_waiting.get("side", 1))) >= int(_waiting.get("count", 0))
		"targets_remaining":
			return world.targets_remaining() == int(_waiting.get("count", 0))
		"region_entered":
			return world.region_entered(_waiting.get("cells", []) as Array,
				_waiting.get("units", []) as Array)
		"flag":
			return world.flag(str(_waiting.get("name", "")))
		"weapon_fired":
			var unit_id: int = int(_waiting.get("unit", 0))
			var slot: String = str(_waiting.get("slot", "main"))
			if not world.weapon_fired(unit_id, slot):
				return false
			# 可选条件：开火前 AP（例如教学「AP=1 时主武器射击」）。
			if _waiting.has("ap"):
				return world.weapon_fired_ap(unit_id, slot) == int(_waiting.get("ap", -1))
			return true
		"aim_armed":
			return world.aim_armed(int(_waiting.get("unit", 0)), str(_waiting.get("slot", "main")))
		"ap_spent_at_least":
			return world.ap_spent(int(_waiting.get("unit", 0))) >= int(_waiting.get("ap", 1))
		"moved":
			var moved_cost: int = world.moved_ap(int(_waiting.get("unit", 0)))
			return moved_cost > 0 and moved_cost <= int(_waiting.get("max_ap", 1))
		"reloaded":
			return world.reloaded(int(_waiting.get("unit", 0)))
		_:
			stopped.emit("未知等待类型：%s" % kind)
			_running = false
			return false


func _cell_of(params: Dictionary) -> Vector2i:
	var cell: Variant = params.get("cell", [0, 0])
	if cell is Array and (cell as Array).size() == 2:
		return Vector2i(int((cell as Array)[0]), int((cell as Array)[1]))
	return Vector2i.ZERO
