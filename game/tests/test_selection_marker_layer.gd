extends SceneTree
## 红色四角标必须在小人/武器之下，但仍在地面高亮之上。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 选中四角图层 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.set_process(false)
	_check("场景有 BoardView", scene.board_view != null)
	_check("场景有 UnitViewLayer", scene.unit_layer != null)
	_check("四角标存在", scene.selection_marker != null)
	if scene.selection_marker != null and scene.board_view != null:
		_check("四角标挂在 BoardView 上", scene.selection_marker.get_parent() == scene.board_view)
	if scene.board_view != null and scene.unit_layer != null:
		_check("BoardView 绘制顺序在 UnitViewLayer 之前（%d < %d）" % [
			scene.board_view.get_index(), scene.unit_layer.get_index()],
			scene.board_view.get_index() < scene.unit_layer.get_index())
	scene._set_selection_marker(Vector2i(48, 45))
	await _frames(1)
	_check("设置选中格不报错", scene.selection_marker != null)
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
