extends SceneTree
## 维萨戈波次 spawn：落点必须在村里，且有 UnitView + 小人 + 玩家阵营。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 维萨戈出场 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	scene.story_runner.start_at_chapter("wave_1")
	await _frames(20)
	var visage: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.config_id == "visage":
			visage = unit
			break
	_check("维萨戈已生成", visage != null)
	if visage != null:
		_check("维萨戈不在左上角（%s）" % str(scene.grid.get_cell_of(visage.unit_id)),
			scene.grid.get_cell_of(visage.unit_id) == Vector2i(48, 42))
		_check("维萨戈是玩家阵营", visage.side == UnitState.Side.PLAYER)
		_check("维萨戈不是剧本待机", not visage.is_scripted_idle())
		var view: UnitView = scene.unit_views.view_of(visage.unit_id)
		_check("维萨戈有 UnitView", view != null)
		_check("维萨戈有小人精灵", view != null and view._pawn != null)
		_check("维萨戈有小人大头像", ResourceLoader.exists(
			"res://assets/ui/avatar/avatar_pic/Visage-strike.png"))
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
