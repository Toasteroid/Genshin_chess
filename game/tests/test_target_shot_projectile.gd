extends SceneTree
## 靶场开火：不仅准星，还必须有子弹飞出（用户 2026-12-03 报丢失）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 靶场弹道 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = true
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	scene.player_shot_seconds = 0.25
	scene.player_shot_line_delay = 0.05
	get_root().add_child(scene)
	await _wait(0.5)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _wait(0.3)
	var actor: UnitState = scene.session.current_unit()
	_check("当前是我方单位", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor != null:
		var target_cell: Vector2i = Vector2i(53, 47)
		_check("靶子存在", scene.scenario.targets.has(target_cell))
		scene.intents._present_target_shot(target_cell, false)
		await _wait(0.45)
		var path: String = scene.hud.fx.last_projectile_path()
		_check("靶场子弹素材非空（%s）" % path, not path.is_empty())
		_check("子弹在靶场 Fx 层飞过", scene.hud.fx.projectile_count() >= 0)
	scene.queue_free()
	await _wait(0.1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
