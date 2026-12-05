extends SceneTree
## 点击驱动「验证闭环」契约（2026-12-05 偶发竞态的守卫）。
##
## 竞态：点完单位没选中 -> 点开火按钮被拒 -> armed 为空 -> 整段超时。
## 修法：每次点击后**验证结果**并重试。这里直接驱动驱动的三个验证入口。
##
## 运行：godot --headless --path game -s res://tests/test_ui_click_verify.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 点击驱动验证闭环契约 ===")
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	await _frames(3)
	for unit: UnitState in scene.scenario.units:
		unit.land()
	await _frames(1)

	var driver: Node = load("res://scripts/testing/full_flow_click_driver.gd").new()
	driver.setup(scene, {"id": "probe", "actor_id": 1, "steps": []})
	get_root().add_child(driver)
	await _frames(1)

	var actor: UnitState = scene.session.current_unit()
	_check("有当前我方单位（前置）", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		_finish(driver, scene)
		return

	# ① 清掉选中后，_select_actor 必须真的把选中补回来
	scene.selection.clear()
	await _frames(2)
	var selected: bool = await driver._select_actor(actor.unit_id)
	_check("清掉选中后能重新选中（%s）" % str(selected), selected)
	_check("selected_unit_id 真的等于当前单位（%d）" % scene.selection.selected_unit_id,
		scene.selection.selected_unit_id == actor.unit_id)

	# ② 已经选中时再调一次：直接成功（幂等，不做多余点击）
	var again: bool = await driver._select_actor(actor.unit_id)
	_check("已经选中时幂等成功", again)

	# ③ 找不到单位时要如实失败（不许假装成功）
	var ghost: bool = await driver._select_actor(999)
	_check("选中不存在的单位返回 false", not ghost)

	_finish(driver, scene)


func _finish(driver: Node, scene: Node) -> void:
	driver.queue_free()
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
