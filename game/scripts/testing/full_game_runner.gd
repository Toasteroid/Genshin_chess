extends Node
## 10 连跑：妖精村**完整流程**（开场 → 尾声对话），全程真实像素点击。
##
## 为什么不用 change_scene 切尾声：演示里把战斗场景的换场景关掉，
## 由本脚本手动装载 house.tscn 并点完尾声对白，这样整条链路都在同一个「真机窗口」里跑完，
## 失败也能立刻保留现场（不靠自动切场景把证据冲掉）。
##
## 启动：project_run(mode="custom", scene="res://scenes/tests/full_run_demo.tscn")

const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const HOUSE_SCENE: String = "res://scenes/battle/house.tscn"
const TUTORIAL_FLOW: String = "res://data/tests/full_flow_fairy_tutorial.json"
const AFTER_FLOW: String = "res://data/tests/full_story_after_tutorial.json"

## 要连跑几遍（用户目标：10 遍）
@export var runs: int = 10
## 每遍失败后是否继续（默认停，保留现场）
@export var stop_on_failure: bool = true

var ok_runs: int = 0
var failed_runs: Array[int] = []
## 每遍的度量：{run, wave1, wave2, wave3, total}（回合数；wave3 = 演出章节开始时的回合）
var metrics: Array[Dictionary] = []
var _wave_rounds: Dictionary = {}
var _battle: Node = null
var _house: Control = null
var _driver = null
var _overlay: Label = null


func _ready() -> void:
	_build_overlay()
	_log("FULLRUN start：目标 %d 遍连续跑通" % runs)
	for index: int in runs:
		var run_id: int = index + 1
		_set_status("第 %d/%d 遍：装载关卡…" % [run_id, runs])
		var ok: bool = await _run_once(run_id)
		if ok:
			ok_runs += 1
			_log("run %d/%d OK（累计连成 %d）" % [run_id, runs, ok_runs])
		else:
			failed_runs.append(run_id)
			_log("run %d/%d FAIL（累计连成 %d）" % [run_id, runs, ok_runs])
			if stop_on_failure:
				break
	_log_metrics_summary()
	if failed_runs.is_empty():
		_log("FULLRUN 全部通过：%d/%d" % [ok_runs, runs])
	else:
		_log("FULLRUN 中止：通过 %d/%d，失败轮次 %s" % [ok_runs, runs, str(failed_runs)])
	_set_status("FULLRUN 结束：%d/%d" % [ok_runs, runs])
	print("[FULLRUN] DONE ok=%d total=%d failed=%s" % [ok_runs, runs, str(failed_runs)])


func _run_once(run_id: int) -> bool:
	_cleanup()
	_wave_rounds.clear()
	_battle = load(BATTLE_SCENE).instantiate()
	_battle.level_id = "fairy_village_01"
	# 换场景由本脚本接管（见文件头），否则驱动会随场景一起被释放
	_battle.story_scene_change_enabled = false
	# 关掉表现动画：只影响「播多久」，不影响逻辑、输入链与断言（AGENTS §9.5）
	_battle.pacing_enabled = false
	add_child(_battle)
	await _frames(8)
	if _battle.session == null:
		_log("run %d: 战斗会话没建起来" % run_id)
		return false
	_driver = Driver.new()
	add_child(_driver)
	_driver.setup(_battle, _build_flow())
	var state: Dictionary = {"done": false, "ok": false}
	_driver.finished.connect(func(ok: bool) -> void:
		state["done"] = true
		state["ok"] = ok)
	_driver.start()
	var until: int = Time.get_ticks_msec() + 15 * 60 * 1000
	while not bool(state["done"]) and Time.get_ticks_msec() < until:
		_set_status("第 %d/%d 遍：第 %d 回合（wave %s）" % [run_id, runs,
			_battle.session.round_number() if _battle.session != null else -1,
			str(_battle.wave_director.current_wave_id()) if _battle.wave_director != null else "-"])
		_track_progress()
		await _frames(6)
	if not bool(state["done"]):
		_log("run %d: 超时（15 分钟）" % run_id)
		return false
	if not bool(state["ok"]):
		_log("run %d: 剧本/战斗流程失败" % run_id)
		return false
	_track_progress()
	var total_round: int = _battle.session.round_number() if _battle.session != null else -1
	var entry: Dictionary = {
		"run": run_id,
		"wave1": int(_wave_rounds.get(1, 0)),
		"wave2": int(_wave_rounds.get(2, 0)),
		"wave3": int(_wave_rounds.get(3, 0)),
		"total": total_round,
	}
	metrics.append(entry)
	print("[METRICS] run=%d wave1=%d wave2=%d wave3=%d total=%d" % [
		entry["run"], entry["wave1"], entry["wave2"], entry["wave3"], entry["total"]])
	# 尾声：战斗里已请求切到 house.tscn（演示拦截），这里手动装载并点完
	return await _run_ending(run_id)


## 记录「每波清空时的回合数」与「wave_3 演出开始的回合数」。
func _track_progress() -> void:
	if _battle == null or not is_instance_valid(_battle):
		return
	if _battle.wave_director != null and _battle.session != null:
		for value: Variant in _battle.wave_director.cleared:
			var wave_id: int = int(value)
			if not _wave_rounds.has(wave_id):
				_wave_rounds[wave_id] = _battle.session.round_number()
	if _battle.story_runner != null and _battle.session != null:
		if _battle.story_runner.current_chapter() == "wave_3" and not _wave_rounds.has(3):
			_wave_rounds[3] = _battle.session.round_number()


## 汇总：每波平均回合数 + 三波总回合数（用户口径：每波平均 Round、三波次总 Round）。
func _log_metrics_summary() -> void:
	if metrics.is_empty():
		print("[METRICS] SUM runs=0")
		return
	var sum: Dictionary = {"wave1": 0, "wave2": 0, "wave3": 0, "total": 0}
	for entry: Dictionary in metrics:
		for key: String in sum.keys():
			sum[key] += int(entry.get(key, 0))
	var count: int = metrics.size()
	print("[METRICS] SUM runs=%d wave1_avg=%.1f wave2_avg=%.1f wave3_avg=%.1f total_avg=%.1f (%s)" % [
		count, float(sum["wave1"]) / count, float(sum["wave2"]) / count,
		float(sum["wave3"]) / count, float(sum["total"]) / count, str(metrics)])
	_log("METRICS 平均：第1波 %.1f / 第2波 %.1f / 第3波 %.1f / 三波总计 %.1f 回合" % [
		float(sum["wave1"]) / count, float(sum["wave2"]) / count,
		float(sum["wave3"]) / count, float(sum["total"]) / count])


## 尾声场景：点完所有对白，直到 HouseScene.finished。
func _run_ending(run_id: int) -> bool:
	_house = load(HOUSE_SCENE).instantiate()
	_house.return_on_finish = false
	_house.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_house)
	await _frames(8)
	var until: int = Time.get_ticks_msec() + 4 * 60 * 1000
	var clicks: int = 0
	while Time.get_ticks_msec() < until:
		if _house == null or not is_instance_valid(_house):
			_log("run %d: 尾声场景没了" % run_id)
			return false
		if bool(_house.finished):
			_log("run %d: 尾声对话播完（%d 次点击）" % [run_id, clicks])
			return true
		if _house.view != null and _house.view.is_busy():
			await _click_center()
			clicks += 1
			continue
		await _frames(2)
	_log("run %d: 尾声超时（%d 次点击）" % [run_id, clicks])
	return false


func _build_flow() -> Dictionary:
	var tutorial: Dictionary = ConfigLoader.read_json(TUTORIAL_FLOW)
	var after: Dictionary = ConfigLoader.read_json(AFTER_FLOW)
	if tutorial.is_empty() or after.is_empty():
		push_error("[FULLRUN] 流程文件读不到：%s / %s" % [TUTORIAL_FLOW, AFTER_FLOW])
		return {"id": "empty", "steps": []}
	var steps: Array = (tutorial.get("steps", []) as Array).duplicate(true)
	steps.append_array((after.get("steps", []) as Array).duplicate(true))
	return {"id": "full_story_fairy", "actor_id": 1, "steps": steps}


func _click_center() -> void:
	var viewport: Viewport = get_viewport()
	var pos: Vector2 = viewport.get_visible_rect().size * 0.5
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	viewport.push_input(down, true)
	await _frames(1)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	viewport.push_input(up, true)
	await _frames(1)


func _cleanup() -> void:
	if _driver != null and is_instance_valid(_driver):
		_driver.queue_free()
	_driver = null
	if _battle != null and is_instance_valid(_battle):
		_battle.queue_free()
	_battle = null
	if _house != null and is_instance_valid(_house):
		_house.queue_free()
	_house = null


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _build_overlay() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 210
	add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(18, 224)
	panel.size = Vector2(560, 60)
	layer.add_child(panel)
	_overlay = Label.new()
	_overlay.add_theme_font_size_override("font_size", 15)
	panel.add_child(_overlay)


func _set_status(text: String) -> void:
	if _overlay != null:
		_overlay.text = text


func _log(text: String) -> void:
	print("[FULLRUN] " + text)
	_set_status(text)
