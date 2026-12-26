extends SceneTree
## 第 22 批实拍：BOSS 顶栏血条（固定屏幕上方）+ 带盾单位头顶血条（真实场景探针）。
## 走真实 BattleScene（battle_anisya_slam_ui.tscn）注入探测单位：真实 UnitView / HpBarView / BattleHUD / BossHealthBars。
## 用法：godot --path game --resolution 1920x1080 -s res://tools/showcase/boss_bar_shot.gd -- --out=<abs.png>

const UnitStateClass = preload("res://scripts/core/unit_state.gd")

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _make_unit(id: int, rank: String, hp: int, max_hp: int, shield: float, cap: float, display_name: String) -> UnitState:
	var unit: UnitState = UnitStateClass.new()
	unit.setup(id, UnitStateClass.Side.ENEMY, {
		"id": "probe_%d" % id,
		"name": display_name,
		"rank": rank,
		"level1": {"HP": max_hp, "SPEED": 4},
		"level2": {"ARMOR": 0, "DEF": 0},
	})
	if hp < max_hp:
		unit.apply_direct_hp_loss(max_hp - hp)
	if shield > 0.0:
		unit.add_shield_skill_cap(cap)
		unit.set_shield(shield)
	return unit

func _spawn_near(scene, unit: UnitState, origin_cell: Vector2i) -> UnitView:
	var placed: Vector2i = Vector2i(-1, -1)
	for radius: int in range(1, 5):
		for dx: int in range(-radius, radius + 1):
			for dy: int in range(-radius, radius + 1):
				if placed.x >= 0:
					continue
				var cell: Vector2i = origin_cell + Vector2i(dx, dy)
				if not scene.grid.is_inside(cell):
					continue
				if not scene.grid.is_terrain_walkable(cell) or scene.grid.is_door(cell):
					continue
				if scene.grid.get_occupant(cell) != -1:
					continue
				if scene.grid.place_unit(unit.unit_id, cell):
					placed = cell
	if placed.x < 0:
		print("NO_CELL")
		return null
	scene.scenario.units.append(unit)
	scene.unit_views.spawn_unit(unit)
	print("SPAWN ", unit.unit_id, " at ", placed)
	return scene.unit_views.view_of(unit.unit_id)

func _run() -> void:
	var out_path: String = "D:/Genshin_chess/doc/boss_bar_shot.png"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
	var scene = load("res://scenes/tests/battle_anisya_slam_ui.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	root.add_child(scene)
	await _frames(5)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	var origin: Vector2i = Vector2i(20, 20)
	for raw: Variant in scene.scenario.units:
		var u: UnitState = raw as UnitState
		if u != null and u.side == UnitStateClass.Side.PLAYER and not u.is_dead():
			origin = scene.grid.get_cell_of(u.unit_id)
			break
	var shielded: UnitState = _make_unit(911, "Normal", 9, 9, 3.0, 3.0, "护盾测试兵")
	var shield_view: UnitView = _spawn_near(scene, shielded, origin)
	var boss: UnitState = _make_unit(912, "BOSS", 30, 30, 8.0, 8.0, "霜冠首领")
	var boss_view: UnitView = _spawn_near(scene, boss, origin + Vector2i(2, 0))
	await _frames(4)
	if scene.hud.boss_bars != null:
		scene.hud.boss_bars.refresh()
	await _frames(6)
	print("PROBE shield_view=", shield_view != null, " shield_text=", shield_view.hp_text() if shield_view != null else "-",
		" boss_bars=", scene.hud.boss_bars.boss_unit_ids() if scene.hud.boss_bars != null else [])
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SHOT ", out_path, " size=", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
