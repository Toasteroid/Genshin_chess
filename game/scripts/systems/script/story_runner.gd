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
## 剧本是否宣布了「通关」（level_clear）。与 finished_once 分开：
## chapter_done 走完最后一步也算 finished，但只有 level_clear 才代表「本关通过、可以结算退出」。
var level_cleared: bool = false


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
## 剧本是否已经播到结局（只读查询：验收脚本/测试要判断"点完了没有"）。
## 起点是 false：剧本没开始也不算播完。
var finished_once: bool = false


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
	# 本章里有 level_clear：跳过必须**真的记通关**（规划器 emit 出去没人接，因为它只在
	# _execute 内部处理）。否则最后一章按 SKIP 永远不记通关、画面停在战斗结束那里
	# （2026-12-13 真机报障，两次）。
	var clears_level: bool = false
	if definition != null and _chapter >= 0 and _chapter < definition.chapters.size():
		for step: Variant in ((definition.chapters[_chapter] as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "level_clear":
				clears_level = true
				break
	if clears_level:
		_running = false
		finished_once = true
		level_cleared = true
		finished.emit()
		return
	_complete_chapter()

func _enter_chapter(index: int) -> void:
	if definition == null or index < 0 or index >= definition.chapters.size():
		_running = false
		finished_once = true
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
			finished_once = true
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
			finished_once = true
			level_cleared = true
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
			var reached_cell: Vector2i = _cell_of(_waiting)
			# 相对锚点（用户 2026-12-30 第 2 轮 bug 10）：阿廖莎要走到「薇斯纳正下方 2 格」——
			# 薇斯纳的战中位置是动态的，剧本写不出绝对格；用 relative_to + offset 由世界接口现取锚点格。
			if _waiting.has("relative_to"):
				var anchor_cell: Vector2i = world.unit_cell(int(_waiting.get("relative_to", 0)))
				if anchor_cell.x < 0 or anchor_cell.y < 0:
					return false
				var off: Variant = _waiting.get("offset", [0, 0])
				var off_cell: Vector2i = Vector2i.ZERO
				if off is Array and (off as Array).size() == 2:
					off_cell = Vector2i(int((off as Array)[0]), int((off as Array)[1]))
				reached_cell = anchor_cell + off_cell
			var wait_unit: int = int(_waiting.get("unit", 0))
			if world.unit_at(wait_unit, reached_cell, int(_waiting.get("radius", 0))):
				return true
			# 死亡但在棋盘上走位的单位（bug 9 元帅 death_visual=stand）：unit_at 把死亡视为不在场，
			# 这里用逻辑格补判（unit_cell 对「死亡但仍登记在 grid」的单位返回其格；已撤场返回 (-1,-1)）。
			var cell_now: Vector2i = world.unit_cell(wait_unit)
			if cell_now.x < 0 or cell_now.y < 0:
				return false
			var radius: int = int(_waiting.get("radius", 0))
			return maxi(absi(cell_now.x - reached_cell.x), absi(cell_now.y - reached_cell.y)) <= radius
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
		"event_count":
			return world.event_count(_waiting) >= int(_waiting.get("count", 1))
		"unit_dead":
			# 等某个配置的敌方单位阵亡（vol5 决战：必须击杀巴格拉米扬元帅才进入下一章，用户 2026-12-30 bug 10）
			return world.unit_dead(str(_waiting.get("config", "")))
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
