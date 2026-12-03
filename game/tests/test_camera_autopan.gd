extends SceneTree
## 回合开始镜头平移：不是瞬移，0.35s 内到当前行动者。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 回合镜头平移 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(6)
	var actor: UnitState = scene.scenario.unit_by_id(1)
	var target: Vector2 = BoardInteraction.cell_center(scene.grid.get_cell_of(1))
	scene.camera.global_position = Vector2(0, 0)
	scene._focus_camera_on_turn(actor)
	await _frames(1)
	_check("回合开始没有瞬移到目标", not scene.camera.global_position.is_equal_approx(target))
	await create_timer(0.6).timeout
	_check("0.35s 后镜头到达当前行动者（%s）" % str(scene.camera.global_position),
		scene.camera.global_position.distance_to(target) < 4.0)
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
