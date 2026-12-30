extends RefCounted
## 剧本控制流 digest（边界③ 2026-12-07 补齐）。
##
## 为什么需要它：原来的每章 digest 只跑**战斗**（把 script 整段删掉再自动对局），
## 所以「换了一句台词 / 漏了一个 spawn_unit / 等待类型写错 / SKIP 该补跑的没补」这类
## 剧本回归在自己的门禁里完全看不见（只有人手点才可能发现）。
##
## 做法：用一个「所有条件都成立」的桩世界把 StoryRunner 完整走一遍，记录
##   · 章节边界（chapter_started / chapter_completed / finished / stopped）
##   · 每一条 action_requested 的动作 + 参数（规范化）
##   · 每章的 SKIP 补跑摘要（replayed / derived 数量：跳过时世界副作用是否还补齐）
## 然后算 sha256。它比「把 script 原文哈希一遍」多出来的价值：走的是**控制流**
## （章节推进、wait 类型、对话阻塞、chapter_done/level_clear 分支），不是文本。
##
## 覆盖边界（写清，不假装）：**不渲染**（镜头/立绘/CG/台词时长/音效听感），也不跑战斗；
## 战斗分支由 volume_digest 的对局部分覆盖。表现观感仍由每章手测清单兜底。

const ScriptWorldClass = preload("res://scripts/systems/script/script_world.gd")
const StoryRunnerClass = preload("res://scripts/systems/script/story_runner.gd")
const ScriptDefinitionClass = preload("res://scripts/systems/script/script_definition.gd")
const StorySkipPlannerClass = preload("res://scripts/systems/script/story_skip_planner.gd")

const TICK_SECONDS: float = 0.1
const MAX_TICKS: int = 4000
const MAX_LOG: int = 4000


## 「所有条件都成立」的桩世界：把剧本的可达路径全部走完，专门用来记录动作序列。
class WalkWorld extends "res://scripts/systems/script/script_world.gd":
	var runner = null
	## 等待可见性闸门：同一段等待**第一次**被问时回答「还没满足」，第二次起满足。
	## 为什么需要它：如果所有条件都同步成立，runner 会在同一个 tick 里跨过整段剧本，
	## 等待条件（等哪个单位/哪一波/哪个旗标）根本不会出现在日志里 —— 那正是最容易写错、
	## 也最该被 digest 抓住的一类回归。
	var _signature: String = ""
	var _polls: int = 0

	func _gate() -> bool:
		var wait: Dictionary = _wait()
		var sig: String = "" if wait.is_empty() else JSON.stringify(wait)
		if sig != _signature:
			_signature = sig
			_polls = 0
		_polls += 1
		return _polls >= 2

	func dialogue_busy() -> bool:
		return not _gate()
	func unit_at(_unit_id: int, _cell: Vector2i, _radius: int = 0) -> bool:
		return _gate()
	## 桩：相对锚点（bug 10 阿廖莎相对薇斯纳 cell_reached）必须给有效锚点格，
	## 否则 StoryRunner 在调用 unit_at 之前就因锚点 (-1,-1) 直接返回 false → 剧本永远走不完。
	## 单位位置本身不参与 digest（unit_at 由 _gate 统一放行）。
	func unit_cell(_unit_id: int) -> Vector2i:
		return Vector2i.ZERO
	func unit_alive(_unit_id: int) -> bool:
		return _gate()
	func alive_count(_side: int) -> int:
		return 99 if _gate() else 0
	func wave_cleared(_wave_id: int) -> bool:
		return _gate()
	## 桩：「剩下 count 个靶子」这类等待，直接按它要的数字回答（否则 count≠0 的等待永不成立）
	func targets_remaining() -> int:
		if not _gate():
			return int(_wait().get("count", 0)) + 1
		return int(_wait().get("count", 0))
	func flag(_name: String) -> bool:
		return _gate()
	func set_flag(_name: String) -> void:
		pass
	func kill_count(_side: int) -> int:
		var want: int = maxi(int(_wait().get("count", 99)), 0)
		return want if _gate() else maxi(want - 1, 0)
	func event_count(_filters: Dictionary) -> int:
		var want: int = maxi(int(_wait().get("count", 1)), 0)
		return want if _gate() else maxi(want - 1, 0)
	func unit_dead(_config_id: String) -> bool:
		return _gate()
	func ap_spent(_unit_id: int) -> int:
		return 99 if _gate() else 0
	func weapon_fired(_unit_id: int, _slot: String) -> bool:
		return _gate()
	## 带 ap 条件的等待：返回剧本此刻正在等的那个 ap（桩世界让条件成立，不改战斗状态）
	func weapon_fired_ap(_unit_id: int, _slot: String) -> int:
		if runner != null:
			var waiting: Dictionary = runner.current_wait()
			if waiting.has("ap"):
				return int(waiting["ap"])
		return 0
	func aim_armed(_unit_id: int, _slot: String) -> bool:
		return _gate()
	## 桩：「用不超过 max_ap 的代价移动过」—— 按它要的上限回答（>0 且 <= max_ap）
	func moved_ap(_unit_id: int) -> int:
		if not _gate():
			return 0
		return maxi(1, int(_wait().get("max_ap", 1)))
	func region_entered(_cells: Array, _units: Array) -> bool:
		return _gate()
	func reloaded(_unit_id: int) -> bool:
		return _gate()
	func interact_pressed(_unit_id: int, _target: String, _key: String = "F") -> bool:
		return _gate()
	func chapter_seconds() -> float:
		return 99999.0

	## 当前正在等待的原始配置（桩靠它回答「它想看到什么」）。
	func _wait() -> Dictionary:
		if runner == null:
			return {}
		return runner.current_wait()


## 走一遍关卡剧本，返回 {digest, chapters, log_size, ticks, stuck} 或 {error}。
static func of_level(level: Dictionary) -> Dictionary:
	var raw: Variant = level.get("script", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return {"digest": "", "chapters": [], "log_size": 0, "ticks": 0, "stuck": false,
			"note": "no_script"}
	var definition = ScriptDefinitionClass.from_dict(raw)
	if definition == null or not definition.is_valid():
		return {"digest": "", "chapters": [], "log_size": 0, "ticks": 0, "stuck": false,
			"error": str(definition.errors) if definition != null else "definition_null"}
	var world := WalkWorld.new()
	var runner = StoryRunnerClass.new()
	if not runner.setup(definition, world):
		return {"digest": "", "chapters": [], "log_size": 0, "ticks": 0, "stuck": false,
			"error": "runner_setup_failed"}
	world.runner = runner

	var log_lines: Array[String] = []
	runner.chapter_started.connect(func(chapter_id: String) -> void:
		log_lines.append("chapter:" + chapter_id))
	runner.chapter_completed.connect(func(chapter_id: String) -> void:
		log_lines.append("done:" + chapter_id))
	runner.action_requested.connect(func(action: Dictionary) -> void:
		if log_lines.size() < MAX_LOG:
			log_lines.append("op:" + canonical(action)))
	runner.finished.connect(func() -> void:
		log_lines.append("finished"))
	runner.stopped.connect(func(reason: String) -> void:
		log_lines.append("stopped:" + reason))

	runner.start()
	var ticks: int = 0
	var last_wait: String = ""
	while runner.is_running() and ticks < MAX_TICKS and log_lines.size() < MAX_LOG:
		ticks += 1
		runner.tick(TICK_SECONDS)
		# 等待条件本身也是回归面（等错目标/等错波次/等错单位），必须进 digest：
		# 同一段等待只记一次（连续 tick 不重复），否则 digest 会随 ticks 抖动。
		var waiting: Dictionary = runner.current_wait()
		if not waiting.is_empty():
			var wait_key: String = "wait:" + canonical(waiting)
			if wait_key != last_wait:
				last_wait = wait_key
				if log_lines.size() < MAX_LOG:
					log_lines.append(wait_key)

	var chapters: Array = []
	for raw_chapter: Variant in (definition.chapters as Array):
		var chapter: Dictionary = raw_chapter as Dictionary
		var report: Dictionary = StorySkipPlannerClass.report(chapter)
		chapters.append({
			"id": str(chapter.get("id", "")),
			"steps": (chapter.get("steps", []) as Array).size(),
			"skip_replayed": (report.get("replayed", []) as Array).size(),
			"skip_derived": (report.get("derived", []) as Array).size(),
			"skip_dropped": (report.get("dropped", []) as Array).size(),
		})
	var digest: String = _sha(["log:" + "\n".join(log_lines), "chapters:" + canonical(chapters)])
	var result: Dictionary = {"digest": digest, "chapters": chapters, "log_size": log_lines.size(),
		"ticks": ticks, "stuck": runner.is_running()}
	if runner.is_running():
		# 走不动了就点名卡在哪（digest 仍然稳定，但人看得懂）
		result["stuck_at"] = {"chapter": runner.current_chapter(), "wait": runner.current_wait()}
	return result


## 规范化：字典键排序（动作参数顺序不影响 digest），再序列化一次。
static func canonical(value: Variant) -> String:
	return JSON.stringify(_normalize(value))


static func _normalize(value: Variant) -> Variant:
	if value is Dictionary:
		var keys: Array = (value as Dictionary).keys()
		keys.sort()
		var out: Dictionary = {}
		for key: Variant in keys:
			out[str(key)] = _normalize((value as Dictionary)[key])
		return out
	if value is Array:
		var arr: Array = []
		for entry: Variant in (value as Array):
			arr.append(_normalize(entry))
		return arr
	return value


static func _sha(parts: Array[String]) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for part: String in parts:
		ctx.update((part + "\n").to_utf8_buffer())
	return ctx.finish().hex_encode()
