extends SceneTree
## 通用战斗朝向：8 方向归一到 4 张立绘；右/左/上/下必须一致，斜向允许邻近主轴。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 通用开火朝向 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	var view: UnitView = scene.unit_views.view_of(1)
	var base: Vector2i = scene.grid.get_cell_of(1)
	view.face_toward_world(BoardInteraction.cell_center(base + Vector2i(1, 0)))
	_check("向右射击朝右（%s）" % view.facing(), view.facing() == "east")
	view.face_toward_world(BoardInteraction.cell_center(base + Vector2i(-1, 0)))
	_check("向左射击朝左（%s）" % view.facing(), view.facing() == "west")
	view.face_toward_world(BoardInteraction.cell_center(base + Vector2i(0, -1)))
	_check("向上射击朝上（%s）" % view.facing(), view.facing() == "north")
	view.face_toward_world(BoardInteraction.cell_center(base + Vector2i(0, 1)))
	_check("向下射击朝下（%s）" % view.facing(), view.facing() == "south")
	view.face_toward_world(BoardInteraction.cell_center(base + Vector2i(-2, -1)))
	_check("左上射击不朝右（%s）" % view.facing(), view.facing() in ["west", "north"])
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
