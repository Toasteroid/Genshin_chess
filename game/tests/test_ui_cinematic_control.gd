extends SceneTree
## 演出控制件契约（用户 2026-12-05）：
##   A. 演出输入锁：演出期间玩家只能看着，点棋盘/按键都不生效，且**必须留痕**（不静默）。
##   B. 镜头跟随：跟随某个单位时，镜头逐帧推向它所在格；停止跟随后不再动。
##
## 运行：godot --headless --path game -s res://tests/test_ui_cinematic_control.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	print("=== 演出控制件契约（输入锁 / 镜头跟随）===")
	_run.call_deferred()


func _run() -> void:
	var a = await _spawn()
	if a != null:
		await _test_input_lock(a)
	var b = await _spawn()
	if b != null:
		await _test_camera_follow(b)
	_finish()


func _spawn():
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		_check("场景可加载", false)
		return null
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	for unit: UnitState in scene.scenario.units:
		unit.land()
	return scene


# ---------------------------------------------------------------- A. 输入锁

func _test_input_lock(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	_check("有当前我方单位（前置）", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		return
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var target_cell: Vector2i = _walkable_near(scene, from_cell)
	_check("找到一个可走的相邻格（%s）" % str(target_cell), target_cell != from_cell)
	if target_cell == from_cell:
		return

	# ---- 上锁：点击必须无效 + 留痕 + 技能栏收起
	var before_reject: int = Reject.recent().size()
	scene.set_input_locked(true)
	_check("上锁后 input_locked = true", scene.input_locked)
	_check("上锁后技能栏收起", scene.hud.skill_bar != null and not scene.hud.skill_bar.visible)
	scene._on_click(target_cell)
	await process_frame
	_check("上锁期间点棋盘不会移动（仍在 %s）" % str(scene.grid.get_cell_of(actor.unit_id)),
		scene.grid.get_cell_of(actor.unit_id) == from_cell)
	var rejects: Array = Reject.recent()
	_check("上锁期间被拦下会留痕（%d -> %d）" % [before_reject, rejects.size()],
		rejects.size() > before_reject)
	var last: String = str(rejects[rejects.size() - 1]) if not rejects.is_empty() else ""
	_check("留痕内容含「演出中不能操作」（%s）" % last, last.contains("演出中不能操作"))

	# ---- 真实输入入口：on_input 的早退同样不能静默（鼠标按下要留痕，移动不许刷日志）
	var before_mouse: int = Reject.recent().size()
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(400.0, 300.0)
	scene.intents.on_input(click, scene.camera)
	var after_click: int = Reject.recent().size()
	_check("演出中鼠标点击也留痕（%d -> %d）" % [before_mouse, after_click], after_click > before_mouse)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(420.0, 320.0)
	scene.intents.on_input(motion, scene.camera)
	_check("演出中鼠标移动不刷日志（%d -> %d）" % [after_click, Reject.recent().size()],
		Reject.recent().size() == after_click)

	# ---- 解锁：同一格点击要能走
	scene.set_input_locked(false)
	_check("解锁后技能栏恢复", scene.hud.skill_bar != null and scene.hud.skill_bar.visible)
	scene._on_click(target_cell)
	await process_frame
	_check("解锁后点同一格能走（%s -> %s）" % [str(from_cell), str(scene.grid.get_cell_of(actor.unit_id))],
		scene.grid.get_cell_of(actor.unit_id) != from_cell)


func _walkable_near(scene, cell: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var probe: Vector2i = cell + offset
		if scene.grid.get_occupant(probe) < 0 \
				and not CellKind.blocks_movement(scene.grid.cell_kind_at(probe)):
			return probe
	return cell


# ---------------------------------------------------------------- B. 镜头跟随

func _test_camera_follow(_scene) -> void:
	# 用**大棋盘**测：16×10 的 3v3 地图比视口还小，镜头会被夹死在中心（跟随看起来"不动"）。
	var camera: Camera2D = Camera2D.new()
	get_root().add_child(camera)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(200, 200))
	var controller = load("res://scripts/ui/battle/camera_controller.gd").new()
	get_root().add_child(controller)
	_check("相机控制器 setup 成功", controller.setup(camera, grid, Vector2(1920, 1080)))
	var cell: Vector2i = Vector2i(100, 100)
	controller.follow_unit(func() -> Vector2i: return cell)
	_check("进入跟随状态", controller.is_following())
	controller._process(0.016)
	# 目标格换到远处，镜头应当追过去
	cell = Vector2i(106, 100)
	var before: Vector2 = camera.global_position
	for frame: int in 60:
		controller._process(0.016)
	var after: Vector2 = camera.global_position
	var expected: Vector2 = Vector2(cell.x * BoardInteraction.CELL_SIZE + BoardInteraction.CELL_SIZE * 0.5,
		cell.y * BoardInteraction.CELL_SIZE + BoardInteraction.CELL_SIZE * 0.5)
	_check("镜头朝目标格移动了（%s -> %s）" % [str(before), str(after)],
		after.distance_to(before) > 1.0)
	_check("镜头靠近目标格（距 %.1f px）" % after.distance_to(expected),
		after.distance_to(expected) < before.distance_to(expected))
	controller.stop_follow()
	_check("停止跟随后不再跟随", not controller.is_following())
	var frozen: Vector2 = camera.global_position
	for frame: int in 20:
		await process_frame
		frame += 0
	_check("停止跟随后镜头不再自己动", camera.global_position.distance_to(frozen) < 0.5)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _finish() -> void:
	for scene: Node in _scenes:
		if is_instance_valid(scene):
			scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
