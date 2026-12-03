extends SceneTree
## 主/副武器目标选择：绿色射程虚线 + 悬停敌人绿色命中率。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 射程虚线 / 悬停命中率 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(4)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _frames(6)
	var actor: UnitState = scene.session.current_unit()
	var guard: int = 0
	while actor != null and actor.side != UnitState.Side.PLAYER and guard < 6:
		scene.intents.request_end_turn()
		await _frames(4)
		actor = scene.session.current_unit()
		guard += 1
	var enemy: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER and unit.get_hp() > 0:
			enemy = unit
			break
	_check("找到玩家与敌人", actor != null and enemy != null)
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	scene.intents.on_click(actor_cell)
	await _frames(2)
	scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(3)
	_check("目标选择显示绿色射程虚线", scene.board_view.has_weapon_range())
	var solid_in_range: int = 0
	for cell: Vector2i in scene.board_view.weapon_range_cells():
		if not scene.grid.is_terrain_walkable(cell):
			solid_in_range += 1
	_check("绿色射程不包含墙/不可通行格（%d）" % solid_in_range, solid_in_range == 0)
	scene.intents._update_hover_hit_chance(scene.grid.get_cell_of(enemy.unit_id))
	_check("悬停敌人显示绿色命中率（%s）" % scene.board_view.hit_chance_text(),
		scene.board_view.hit_chance_text().ends_with("%"))
	scene.intents.request_end_turn()
	await _frames(3)
	_check("取消目标选择后射程线收起", not scene.board_view.has_weapon_range())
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
