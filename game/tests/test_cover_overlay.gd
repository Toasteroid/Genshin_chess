extends SceneTree
## 掩体边界开关：真实场景按钮 + 半/全掩体数据 + 开关状态。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 掩体边界开关 ===")
	var scene = load("res://scenes/tests/battle_visage_ui.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(6)
	scene.session.set_victory_enabled(false)
	if scene.story_view != null:
		scene.story_view.visible = false
	_check("场景有掩体按钮", scene.hud != null and scene.hud.cover_button != null)
	_check("默认不显示掩体边界", not scene.board_view.is_cover_visible())
	scene.hud.cover_button.emit_signal("pressed")
	await _frames(2)
	_check("点按钮后显示掩体边界", scene.board_view.is_cover_visible())
	_check("按钮状态为开", scene.hud.cover_button.button_pressed)
	_check("识别到半掩体", not scene.board_view.cover_half_cells().is_empty())
	_check("识别到全掩体", not scene.board_view.cover_full_cells().is_empty())
	scene.hud.cover_button.emit_signal("pressed")
	await _frames(2)
	_check("再点关闭", not scene.board_view.is_cover_visible())
	_check("按钮状态为关", not scene.hud.cover_button.button_pressed)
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
