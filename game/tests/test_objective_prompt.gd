extends SceneTree
## 目标提示：与波次条同宽、2026-12-27 花边包线整图固定高度 140（不再随内容增高）、深蓝墨字、完成按钮可点击。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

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
	view.show_objective("普通任务目标")
	await _frames(2)
	_check("普通目标不显示完成按钮", not view.objective_done_button().visible)
	view.show_objective("寻找一个合适位置的掩体", true)
	await _frames(2)
	_check("目标提示显示", view.has_objective())
	var rect: Rect2 = view.get_node("ObjectivePanel").get_global_rect()
	_check("目标提示与波次条同宽（%.0f）" % rect.size.x, is_equal_approx(rect.size.x, 252.0))
	_check("目标提示不再高透明", view.get_node("ObjectivePanel").modulate.a >= 0.98)
	_check("主观目标显示完成按钮", view.objective_done_button() != null
		and view.objective_done_button().visible)
	var short_h: float = rect.size.y
	view.show_objective("点按阿廖莎，随后点按主武器开火按钮", true)
	await _frames(2)
	var long_rect: Rect2 = view.get_node("ObjectivePanel").get_global_rect()
	_check("短/长文本面板高度均固定 140（花边整图最大高度，%.0f -> %.0f）" % [short_h, long_rect.size.y],
		is_equal_approx(short_h, 140.0) and is_equal_approx(long_rect.size.y, 140.0))
	var label: Label = view.get_node("ObjectivePanel/Objective") as Label
	_check("目标文字为晨雪深蓝墨色（浅玻璃底可读）",
		label.get_theme_color("font_color").is_equal_approx(BattleStyleClass.STORY_OBJECTIVE_TEXT_COLOR))
	_check("文字顶部留出间距（%.0f）" % (label.get_global_rect().position.y - long_rect.position.y),
		label.get_global_rect().position.y - long_rect.position.y >= 12.0)
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	var flagged: bool = false
	for chapter: Dictionary in (level.get("script", {}).get("chapters", []) as Array):
		for step: Dictionary in (chapter.get("steps", []) as Array):
			if str(step.get("text", "")) == "寻找一个合适位置的掩体" and bool(step.get("manual_done", false)):
				flagged = true
	_check("掩体任务在数据里标记 manual_done", flagged)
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
