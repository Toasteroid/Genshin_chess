extends SceneTree
## 真实点击：靶场第一次瞄准时，必须显示探身后的瞄准线 + 探身箭头。
## 不走「直接调用 preview」的捷径；点的是真实 BattleScene 的 on_click。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 靶场探身点击预览 ===")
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
	if actor == null or scene.scenario.targets == null or scene.scenario.targets.cells().is_empty():
		_finish()
		return
	var target_cell: Vector2i = scene.scenario.targets.cells()[0]
	var actor_cell: Vector2i = target_cell + Vector2i(-4, 0)
	var cover_cell: Vector2i = target_cell + Vector2i(-3, 0)
	_check("目标附近可放置射手", scene.grid.is_inside(actor_cell))
	if not scene.grid.is_inside(actor_cell):
		_finish()
		return
	scene.grid.place_unit(actor.unit_id, actor_cell)
	scene.grid.set_cell_kind(cover_cell, CellKind.Type.IMPASSABLE_COVER)
	scene.selection.pick_unit(actor)
	scene.intents.target_intents.armed_slot = ""
	scene.intents.on_click(target_cell)
	await _frames(2)
	_check("第一次点击进入靶场瞄准", scene.intents.target_intents.aimed_target_cell == target_cell)
	_check("瞄准线从探身判定位置出发", scene.board_view.has_aim_line()
		and scene.board_view.aim_line_start() != actor_cell)
	_check("显示探身箭头", scene.board_view.has_peek_arrow())
	_check("瞄准线终点是靶子", scene.board_view.aim_line_end() == target_cell)
	_finish()


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
