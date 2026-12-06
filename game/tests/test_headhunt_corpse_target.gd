extends SceneTree
## 维萨戈【枭首】（用户 2026-12-06）：
##   ① 点了技能，相邻的敌人尸体格要用绿虚线高亮（board_view.corpse_cells）；
##   ② 真的**点尸体格**就能发动（以前要求点目标单位，尸体没有单位 -> 永远放不出来）；
##   ③ 发动后尸体消失、获得「持有头颅」。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 枭首：点尸体格发动 + 绿虚线高亮 ===")
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)

	var visage: UnitState = _find_visage(scene)
	_check("找到维萨戈", visage != null and str(visage.config_id) == "visage")
	if visage == null:
		scene.queue_free()
		_quit()
		return

	# 造一具相邻的尸体：先杀一个敌人，再把维萨戈挪到尸体旁边
	var victim: UnitState = _first_enemy(scene)
	var victim_cell: Vector2i = scene.grid.get_cell_of(victim.unit_id)
	victim.force_death()
	await _frames(4)
	var corpse_cell: Vector2i = victim_cell
	if not scene.session.corpses.has(corpse_cell):
		for raw: Vector2i in scene.session.corpses.cells():
			corpse_cell = raw
			break
	_check("场上有尸体（%s）" % str(corpse_cell), corpse_cell.x >= 0)
	var stand_cell: Vector2i = _free_neighbour(scene, corpse_cell)
	_check("尸体旁有空地（%s）" % str(stand_cell), stand_cell.x >= 0)
	if corpse_cell.x < 0 or stand_cell.x < 0:
		scene.queue_free()
		_quit()
		return
	var from_cell: Vector2i = scene.grid.get_cell_of(visage.unit_id)
	scene.grid.remove_unit(visage.unit_id)
	scene.grid.place_unit(visage.unit_id, stand_cell)
	if scene.pathfinder != null:
		scene.pathfinder.sync_cells([from_cell, stand_cell])
	scene.session.turn_manager.restore_snapshot({
		"round": scene.session.round_number(),
		"order": [visage.unit_id],
		"pending_wait": false,
		"recent_units": [],
	})
	visage.set_ap(2)
	await _frames(2)

	# ① 点技能 -> 尸体格高亮
	scene.selection.begin_skill_target(visage.unit_id, &"visage_headhunt", 1, 1, true)
	scene._sync_view()
	await _frames(2)
	var highlighted: Array[Vector2i] = scene.board_view.corpse_cells()
	_check("相邻尸体格被绿虚线高亮（%s）" % str(highlighted), highlighted.has(corpse_cell))

	# ② 点击路由：尸体格应当解析成 SKILL_TARGET（没有目标单位，unit_id = -1）
	var pick_result: ClickRouter.Result = ClickRouter.decide(corpse_cell, scene.grid, scene.scenario,
		scene.selection, null, Callable(), scene.session.corpses)
	_check("尸体格解析为 SKILL_TARGET（pick=%d / unit=%d）" % [pick_result.pick, pick_result.unit_id],
		pick_result.pick == ClickRouter.Pick.SKILL_TARGET and pick_result.unit_id == -1)
	# ③ 意图层真的发动枭首（以前因为没有「目标单位」被拒）
	scene.intents.handle_skill_target(corpse_cell, -1)
	await _frames(10)

	_check("点尸体格后尸体被消耗", not scene.session.corpses.has(corpse_cell))
	_check("获得持有头颅（%d 层）" % visage.hediff_stacks("visage_head"),
		visage.hediff_stacks("visage_head") >= 1)

	scene.queue_free()
	await _frames(1)
	_quit()


func _find_visage(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if str(unit.config_id) == "visage" and not unit.is_gone():
			return unit
	return null


func _first_enemy(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			return unit
	return null


func _free_neighbour(scene, cell: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var target: Vector2i = cell + offset
		if scene.grid.is_inside(target) and scene.grid.get_occupant(target) == -1 \
				and not scene.grid.is_prop(target) and scene.grid.is_terrain_walkable(target):
			return target
	return Vector2i(-1, -1)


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
