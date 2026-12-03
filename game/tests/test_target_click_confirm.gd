extends SceneTree
## 靶子左键：第一次只瞄准，不消失；第二次才开火。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 靶子点击瞄准/确认 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(5)
	scene._advance_until_player_turn()
	await _frames(3)
	var actor: UnitState = scene.session.current_unit()
	scene.selection.pick_unit(actor)
	var target: Vector2i = Vector2i(44, 47)
	var before: int = scene.scenario.targets.remaining()
	scene.intents.on_click(target)
	await _frames(4)
	_check("第一次点击后靶子还在（%d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == before)
	_check("第一次点击显示瞄准线", scene.board_view.has_aim_line())
	_check("HUD 提示再点一次", scene.hud.hud_label.text.contains("再点一次"))

	scene.intents.on_click(target)
	await _frames(20)
	_check("第二次点击才销毁靶子（%d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == before - 1)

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
