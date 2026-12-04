extends SceneTree
## 移动表现：真实寻路路径必须被逐格播放，而不是起点→终点直线。
## 守的是「路径日志」：旧实现只有 move_sync，新实现才有 move_path。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 移动路径播放 ===")
	var scene = load("res://scenes/tests/battle_visage_ui.tscn").instantiate()
	scene.pacing_enabled = true
	scene.auto_advance = false
	scene.move_seconds = 0.01
	get_root().add_child(scene)
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.session.set_victory_enabled(false)
	if scene.session.current_unit() == null:
		await scene._advance_until_player_turn()
		await _frames(2)
	var actor: UnitState = scene.session.current_unit()
	_check("有可操控单位", actor != null)
	if actor == null:
		return
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var target_cell: Vector2i = from_cell
	var path: Array[Vector2i] = []
	for dy: int in range(-3, 4):
		for dx: int in range(-3, 4):
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = from_cell + Vector2i(dx, dy)
			if not scene.grid.is_inside(cell):
				continue
			var candidate: Array[Vector2i] = scene.pathfinder.find_path(from_cell, cell, actor.is_flying())
			if candidate.size() >= 2:
				target_cell = cell
				path = candidate
				break
		if not path.is_empty():
			break
	_check("找到至少 2 格的可行路径（%s）" % str(path), not path.is_empty())
	if path.is_empty():
		return
	scene.presentation_log.clear()
	var started_ms: int = Time.get_ticks_msec()
	await scene.intents.try_move(target_cell)
	var elapsed: float = float(Time.get_ticks_msec() - started_ms) / 1000.0
	await _frames(2)
	_check("走位日志记录了 move_path（%s）" % str(scene.presentation_log),
		scene.presentation_log.has("move_path"))
	_check("单位落到目标格", scene.grid.get_cell_of(actor.unit_id) == target_cell)
	# 单格耗时 0.01s；旧实现是固定总时长，路径 6 格不会达到这个下界。
	_check("移动时长随路径增长（%.2fs >= %.2fs）" % [elapsed, path.size() * 0.005],
		elapsed >= float(path.size()) * 0.005)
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
