class_name WaveDirector
extends RefCounted
## 波次底层（只做状态机，不碰场景/UI/渲染）。
## 用法（战斗侧适配器）：
##   director.setup_from_contract(level_contract)
##   director.start()                  → 立刻可刷的波次
##   director.notify_wave_cleared(id)  → 上报某波已清空
##   director.drain_ready()            → 取走「触发条件已满足、尚未刷出」的波次
##   director.mark_spawned(id)         → 刷完后登记
## 触发类型：flow_start（进入战斗流程后，见 mark_flow_started）/ start（开局立即）
##           / wave_cleared（前一波清空）/ turn（第 N 回合开始）。

signal wave_spawn_requested(wave_id: int, units: Array)
signal all_waves_cleared()

const TRIGGER_FLOW_START: String = "flow_start"
const TRIGGER_START: String = "start"
const TRIGGER_WAVE_CLEARED: String = "wave_cleared"
const TRIGGER_TURN: String = "turn"

var waves: Array[Dictionary] = []
var errors: Array[String] = []
var spawned: Array[int] = []
var cleared: Array[int] = []
var _started: bool = false
## 战斗流程是否已开始（进入第一个我方回合时由战斗场景置真；flow_start 波次等它）
var _flow_started: bool = false


func setup_from_contract(contract) -> bool:
	if contract == null:
		errors = ["没有关卡契约"]
		return false
	return setup_from_waves(contract.waves)


func setup_from_waves(raw_waves: Array) -> bool:
	waves.clear()
	errors.clear()
	spawned.clear()
	cleared.clear()
	_started = false
	_flow_started = false
	for entry: Variant in raw_waves:
		if not (entry is Dictionary):
			continue
		var trigger: Dictionary = entry.get("trigger", {}) if entry.get("trigger", {}) is Dictionary else {}
		waves.append({
			"id": int(entry.get("id", 0)),
			"trigger": trigger,
			"trigger_type": str(trigger.get("type", "")),
			"scripted": str(entry.get("scripted", "")),
			"units": (entry.get("units", []) as Array).duplicate(true),
		})
	_validate()
	for message: String in errors:
		push_error("WaveDirector: " + message)
	return errors.is_empty()


## 开局：把 trigger=start 的波次放进发牌队列（flow_start 波次不会在这里出）。
func start() -> Array[Dictionary]:
	_started = true
	return drain_ready()


## 进入战斗流程（战斗场景在第一个我方回合开始时调用一次）。幂等：重复调用不会重复放波。
func mark_flow_started() -> void:
	_flow_started = true


## 战斗流程是否已开始（只读，供 UI/测试查询）。
func is_flow_started() -> bool:
	return _flow_started


## 取走所有「触发条件已满足、还没刷出」的波次；调用方负责真正生成单位并回 mark_spawned。
func drain_ready(current_turn: int = 1) -> Array[Dictionary]:
	var ready: Array[Dictionary] = []
	if not _started:
		return ready
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if spawned.has(wave_id):
			continue
		if not _trigger_met(wave, current_turn):
			continue
		ready.append(wave)
	# 一次取走多个时不在这里 mark：调用方刷完再 mark_spawned，避免「刷失败但状态已推进」
	for wave: Dictionary in ready:
		wave_spawn_requested.emit(int(wave.get("id", 0)), (wave.get("units", []) as Array))
	return ready


func mark_spawned(wave_id: int) -> void:
	if not spawned.has(wave_id):
		spawned.append(wave_id)


## 上报某波已清空（重复上报会被忽略）。
func notify_wave_cleared(wave_id: int) -> void:
	if not cleared.has(wave_id):
		cleared.append(wave_id)


## 章节快照：已刷/已清/是否启动/是否进入战斗流程
func to_snapshot() -> Dictionary:
	return {
		"spawned": spawned.duplicate(),
		"cleared": cleared.duplicate(),
		"started": _started,
		"flow_started": _flow_started,
	}


func restore_snapshot(data: Dictionary) -> void:
	spawned.clear()
	cleared.clear()
	for id: Variant in (data.get("spawned", []) as Array):
		spawned.append(int(id))
	for id: Variant in (data.get("cleared", []) as Array):
		cleared.append(int(id))
	_started = bool(data.get("started", false))
	_flow_started = bool(data.get("flow_started", false))


func is_finished() -> bool:
	if waves.is_empty():
		return true
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if not spawned.has(wave_id) or not cleared.has(wave_id):
			return false
	return true


## 当前波次 = 已刷出的最大波次 id（还没刷过返回 0）。只读，供波次 HUD 用。
func current_wave_id() -> int:
	var current: int = 0
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if spawned.has(wave_id):
			current = maxi(current, wave_id)
	return current


func remaining_wave_count() -> int:
	var count: int = 0
	for wave: Dictionary in waves:
		if not spawned.has(int(wave.get("id", 0))):
			count += 1
	return count


func next_wave_id() -> int:
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if not spawned.has(wave_id):
			return wave_id
	return -1


func _trigger_met(wave: Dictionary, current_turn: int) -> bool:
	match str(wave.get("trigger_type", "")):
		TRIGGER_FLOW_START:
			return _flow_started
		TRIGGER_START:
			return true
		TRIGGER_WAVE_CLEARED:
			var source: int = int((wave.get("trigger", {}) as Dictionary).get("wave", -1))
			return cleared.has(source)
		TRIGGER_TURN:
			var at: int = int((wave.get("trigger", {}) as Dictionary).get("at", 1))
			return current_turn >= at
		_:
			return false


func _validate() -> void:
	var ids: Dictionary = {}
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if wave_id <= 0:
			errors.append("波次 id 必须 > 0")
		elif ids.has(wave_id):
			errors.append("重复的波次 id：%d" % wave_id)
		ids[wave_id] = true
		var trigger_type: String = str(wave.get("trigger_type", ""))
		if not [TRIGGER_FLOW_START, TRIGGER_START, TRIGGER_WAVE_CLEARED, TRIGGER_TURN].has(trigger_type):
			errors.append("波次 %d 的触发类型非法：%s" % [wave_id, trigger_type])
		elif trigger_type == TRIGGER_WAVE_CLEARED and not ids.has(int((wave.get("trigger", {}) as Dictionary).get("wave", -1))):
			errors.append("波次 %d 引用了不存在的前置波次" % wave_id)
		if int(wave.get("id", 0)) <= 0:
			continue
	# 第二遍：wave_cleared 只能引用**定义顺序在前**的波次（防止环形依赖）
	for index: int in waves.size():
		var wave: Dictionary = waves[index]
		if str(wave.get("trigger_type", "")) != TRIGGER_WAVE_CLEARED:
			continue
		var source: int = int((wave.get("trigger", {}) as Dictionary).get("wave", -1))
		var source_index: int = -1
		for search: int in waves.size():
			if int(waves[search].get("id", 0)) == source:
				source_index = search
		if source_index < 0 or source_index >= index:
			errors.append("波次 %d 的前置波次必须先定义：%d" % [int(wave.get("id", 0)), source])
