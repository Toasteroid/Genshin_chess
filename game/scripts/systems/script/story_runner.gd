class_name StoryRunner
extends RefCounted

## 「连续对话段」允许穿过的 op：对白 + 纯演出装饰（不改变世界状态、不影响流程）。
const DIALOGUE_CONTINUES: Array[String] = ["say", "narrate", "set_background", "camera", "sfx"]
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


## 跳过本章剩余（SKIP 用）：**表现丢掉、世界副作用补上**。
## 具体补跑哪些动作由 StorySkipPlanner 决定（按 op 分类表 + wait 推导），
## 这里只负责「把规划出来的动作按顺序发出去」，然后算本章完成。
## 这样新增章节/新 op 不需要改 runner，只要在规划器里登记分类。
func skip_chapter() -> void:
	if not _running:
		return
	var skipped_id: String = current_chapter()
	action_requested.emit({"op": "chapter_restart", "chapter": skipped_id, "skipped": true})
	if definition != null and _chapter >= 0 and _chapter < definition.chapters.size():
		var chapter: Dictionary = definition.chapters[_chapter] as Dictionary
		for raw_action: Variant in StorySkipPlanner.plan(chapter):
			action_requested.emit(raw_action as Dictionary)
		var summary: Dictionary = StorySkipPlanner.report(chapter)
		print("[SKIP] %s：补跑 %s，丢弃 %d 个表现动作，推导 %s" % [
			skipped_id, str(summary["replayed"]), (summary["dropped"] as Array).size(),
			str(summary["derived"])])
	_complete_chapter()

## 跳过「当前连续对话段」（SKIP 在剧情中的语义）：
## 从这个位置开始，连续丢 say/narrate，直到遇到**非对话动作**就停下（不完成本章、不补跑世界副作用）。
## 与 skip_chapter 的区别：那个是"跳到下一个章节节点"，这个是"把眼下这段对话看完/跳完"。
## 返回丢掉的句数（0 = 当前位置不是对话段，调用方应走章节跳过或什么都不做）。
func skip_dialogue_run() -> int:
	if not _running or definition == null:
		return 0
	var skipped: int = 0
	while _chapter >= 0 and _chapter < definition.chapters.size():
		var steps: Array = (definition.chapters[_chapter] as Dictionary).get("steps", [])
		if _step >= steps.size():
			break
		var step: Dictionary = steps[_step]
		var op: String = str(step.get("op", ""))
		# 「连续对话」不只 say/narrate：换背景/镜头/音效是同一次对话的演出装饰，不该把它切成两段。
		# 遇到任何世界/流程动作（battle_start/objective_set/spawn/wait…）才算这段对话结束。
		if not DIALOGUE_CONTINUES.has(op):
			break
		_step += 1
		if op == "say" or op == "narrate":
			skipped += 1
	if skipped > 0:
		_waiting = {}          # 丢掉"等对话播完"的等待
		_wait_base = _seconds
		print("[SKIP] 连续对白 %d 句（不跳章节，章节仍是 %s）" % [skipped, current_chapter()])
		_advance()             # 对话段结束后正常继续（遇到非对话步/等待就停）
	return skipped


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
