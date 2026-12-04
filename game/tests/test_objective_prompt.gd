extends SceneTree
## 目标提示：与波次条同宽、不透明底板、完成按钮可点击。

var _checks: int = 0
var _failures: int = 0
var _completed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 目标提示完成按钮 ===")
	var view: StoryView = StoryView.new()
	get_root().add_child(view)
	await _frames(2)
	view.show_objective("寻找一个合适位置的掩体")
	await _frames(2)
	_check("目标提示显示", view.has_objective())
	var rect: Rect2 = view.get_node("ObjectivePanel").get_global_rect()
	_check("目标提示与波次条同宽（%.0f）" % rect.size.x, is_equal_approx(rect.size.x, 252.0))
	_check("目标提示不再高透明", view.get_node("ObjectivePanel").modulate.a >= 0.98)
	_check("目标提示有完成按钮", view.objective_done_button() != null)
	view.objective_completed.connect(func() -> void: _completed += 1)
	view.objective_done_button().emit_signal("pressed")
	await _frames(2)
	_check("点完成后隐藏", not view.has_objective())
	_check("完成信号发出", _completed == 1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
