extends SceneTree
## 非法开火：必须先校验，再决定是否播放准星/弹道；顶部提醒可见并自动消失。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 非法开火提示 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(6)
	scene.session.set_victory_enabled(false)
	if scene.story_view != null:
		scene.story_view.visible = false
	if scene.session.current_unit() == null:
		await scene._advance_until_player_turn()
		await _frames(2)
	var actor: UnitState = scene.session.current_unit()
	_check("有可操控单位", actor != null)
	if actor == null:
		return
	# 顶部提醒可见，并在短时间后自动隐藏
	scene.hud.show_toast("测试提醒", 0.1)
	await _frames(1)
	_check("顶部提醒出现", scene.hud.toast_panel.visible
		and scene.hud.toast_label.text == "测试提醒")
	await create_timer(0.6).timeout
	_check("顶部提醒自动消失", not scene.hud.toast_panel.visible)

	# 造一条被全身掩体挡住的射击：瞄准到靶子，但不应该播准星/弹道
	_check("本关有靶子", scene.scenario.targets != null and not scene.scenario.targets.cells().is_empty())
	if scene.scenario.targets == null or scene.scenario.targets.cells().is_empty():
		return
	var target_cell: Vector2i = scene.scenario.targets.cells()[0]
	# 把射手放到靶子旁边，再在中间塞一格全身掩体，确保是「有靶子但没视线」。
	var near: Vector2i = target_cell + Vector2i(-3, 0)
	if not scene.grid.is_terrain_walkable(near):
		near = target_cell + Vector2i(0, -3)
	if not scene.grid.is_terrain_walkable(near):
		near = target_cell + Vector2i(3, 0)
	scene.grid.place_unit(actor.unit_id, near)
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var delta: Vector2i = target_cell - from_cell
	var mid: Vector2i = from_cell
	if absi(delta.x) >= absi(delta.y):
		mid = from_cell + Vector2i(signi(delta.x), 0)
	else:
		mid = from_cell + Vector2i(0, signi(delta.y))
	scene.grid.set_cell_kind(mid, CellKind.Type.IMPASSABLE_COVER)
	scene.selection.pick_unit(actor)
	scene.presentation_log.clear()
	var ap_before: int = actor.get_ap()
	var hp_before: int = scene.scenario.targets.hp(target_cell)
	await scene.intents.target_intents.try_target_shot(target_cell, false)
	await _frames(2)
	_check("非法开火显示顶部提醒",
		scene.hud.toast_panel.visible and scene.hud.toast_label.text.contains("开火不成立"))
	_check("非法开火没有播放准星/弹道",
		not scene.presentation_log.has("target_shot_present"))
	_check("非法开火不扣 AP", actor.get_ap() == ap_before)
	_check("非法开火不伤靶子", scene.scenario.targets.hp(target_cell) == hp_before)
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
