class_name TimelineRunner
extends Node
## 通用时间轴执行器：按每个事件的 at（秒）依次等待，到点发出 event_reached。
## 只负责计时与派发：不认识任何具体事件含义，也不引用任何 UI 或玩法脚本。

signal event_reached(event: Dictionary)

var _events: Array[Dictionary] = []
var _start_msec: int = 0
var _running: bool = false
var _canceled: bool = false


func start(events: Array[Dictionary], start_msec: int = -1) -> void:
	_events = events.duplicate()
	_events.sort_custom(_is_earlier)
	_start_msec = Time.get_ticks_msec() if start_msec < 0 else start_msec
	_canceled = false
	_running = true
	_run()


func cancel() -> void:
	_canceled = true
	_running = false


func is_playing() -> bool:
	return _running


func _run() -> void:
	for event: Dictionary in _events:
		var remaining: float = float(event.get("at", 0.0)) - _elapsed()
		if remaining > 0.0:
			await get_tree().create_timer(remaining).timeout
		if _canceled or not is_inside_tree():
			return
		event_reached.emit(event)
	_running = false


func _elapsed() -> float:
	return float(Time.get_ticks_msec() - _start_msec) / 1000.0


func _is_earlier(a: Dictionary, b: Dictionary) -> bool:
	return float(a.get("at", 0.0)) < float(b.get("at", 0.0))