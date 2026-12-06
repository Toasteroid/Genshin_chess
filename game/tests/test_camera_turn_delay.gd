extends SceneTree
## 我方行动完 -> 镜头延迟 1 秒再切下一个人（用户 2026-12-06）
##   ① 上一手是我方时，下一个 TURN_START 的镜头延迟 = 1.0；
##   ② 延迟期间镜头真的不动，1 秒后才对焦到新行动者；
##   ③ pacing_enabled=false（测试/快进）不等待。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 我方行动后镜头延迟 1 秒 ===")
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)

	# ① 延迟规则
	scene.note_turn_end_side(UnitState.Side.PLAYER)
	_check("我方行动完后延迟 = 1.0（%.2f）" % scene.camera_delay_for_next_turn(),
		absf(scene.camera_delay_for_next_turn() - 1.0) < 0.001)
	scene.note_turn_end_side(UnitState.Side.ENEMY)
	_check("敌方行动完后不延迟（%.2f）" % scene.camera_delay_for_next_turn(),
		scene.camera_delay_for_next_turn() == 0.0)

	# ② 延迟对焦：0.4s 内镜头不动，1.4s 后已经移动
	var actor: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			actor = unit
			break
	_check("找到我方单位", actor != null)
	if actor == null:
		scene.queue_free()
		_quit()
		return
	var camera_pos: Vector2 = scene.camera.global_position
	var cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var target: Vector2 = BoardInteraction.cell_center(cell)
	if camera_pos.distance_to(target) < 1.0:
		# 已经在对焦点上就看不出延迟：先挪开镜头
		scene.camera_controller.pan_by(Vector2(600.0, 400.0))
		await _frames(2)
		camera_pos = scene.camera.global_position
	scene.pacing_enabled = true
	var start_pos: Vector2 = scene.camera.global_position
	scene._focus_camera_on_turn(actor, 1.0)
	await _frames(24)   # ~0.4s
	var mid_pos: Vector2 = scene.camera.global_position
	_check("延迟期间镜头还没切过去（位移 %.1f）" % start_pos.distance_to(mid_pos),
		start_pos.distance_to(mid_pos) < 5.0)
	await _wait(1.2)
	var end_pos: Vector2 = scene.camera.global_position
	_check("1 秒后镜头已对焦到新行动者（位移 %.1f）" % start_pos.distance_to(end_pos),
		start_pos.distance_to(end_pos) > 5.0)

	# ③ pacing 关闭时立即对焦
	scene.pacing_enabled = false
	scene.camera_controller.pan_by(Vector2(-500.0, -300.0))
	await _frames(2)
	var before_fast: Vector2 = scene.camera.global_position
	scene._focus_camera_on_turn(actor, 1.0)
	await _wait(0.6)   # 平滑对焦本身 0.35s；关键是「没有等那 1 秒」
	var moved_fast: float = before_fast.distance_to(scene.camera.global_position)
	_check("pacing 关闭时立即对焦（0.6s 位移 %.1f）" % moved_fast, moved_fast > 100.0)

	scene.queue_free()
	await _frames(1)
	_quit()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
