extends SceneTree
## 守卫（用户 2026-12-30，bug 6）：第五章刷怪区口径：
##   · 按波数在各自战区内等宽切竖带（A2 x6..27 / x28..48；A5 x121..143 / x98..120 / x75..97）
##   · 走入刷怪区 → 立刻在该带内空格刷出这一波；该带提示消失
##   · 这一波清光后，若已有人提前踩在下一带里 → 立刻连刷下一波（不用重新踏入）
##   · 棋盘上对「待刷且当前可控」的带画淡色边框提示（board_view.spawn_region_count）
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const LEVEL_ID: String = "winter_palace_01"

var _checks: int = 0
var _failures: int = 0
var _battle: Node = null
var _driver = null


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _band_set(cells: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw: Variant in cells:
		if raw is Array and (raw as Array).size() == 2:
			out[Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))] = true
	return out


func _first_free_in_band(grid: GridState, cells: Array) -> Vector2i:
	for raw: Variant in cells:
		if not (raw is Array) or (raw as Array).size() != 2:
			continue
		var c: Vector2i = Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
		if not grid.is_inside(c) or not grid.is_terrain_walkable(c):
			continue
		if grid.get_occupant(c) >= 0 or grid.is_prop(c):
			continue
		return c
	return Vector2i(-1, -1)


func _wave_cells_in_band(grid: GridState, wave_spawner: WaveSpawner, wave_id: int, band: Dictionary) -> Array[String]:
	var outside: Array[String] = []
	for raw_id: Variant in wave_spawner.unit_ids_of(wave_id):
		var cell: Vector2i = grid.get_cell_of(int(raw_id))
		if not band.has(cell):
			outside.append("u%d@%s" % [int(raw_id), str(cell)])
	return outside


func _run() -> void:
	print("=== vol5 刷怪区：等宽竖带 / 带内刷怪 / 清光后连刷 / 区域边框提示 ===")
	_battle = BattleScenePack.instantiate()
	_battle.level_id = LEVEL_ID
	_battle.pacing_enabled = false
	_battle.result_navigation_enabled = false
	_battle.level_exit_enabled = false
	_battle.enemy_aim_seconds = 0.0
	root.add_child(_battle)
	await _frames(2)
	_battle.auto_advance = false
	await _frames(10)
	_driver = Driver.new()
	root.add_child(_driver)
	_driver.setup(_battle, {"actor_id": 1})
	_driver.running = true
	await _frames(2)
	for _i: int in 20:
		await _driver._advance_dialogue(200)
		await _frames(8)
		if _battle.input_unit_id >= 0:
			break
	_check("进入 A2 战斗（chapter=%s input=%d）" % [_battle.story_runner.current_chapter(), _battle.input_unit_id],
		_battle.input_unit_id >= 0 and _battle.story_runner.current_chapter() == "vol5_2_a2")
	var grid: GridState = _battle.grid
	var wave_director: WaveDirector = _battle.wave_director
	var wave_spawner: WaveSpawner = _battle.wave_spawner
	var bands: Dictionary = {}
	for raw_wave: Variant in wave_director.waves:
		var wave: Dictionary = raw_wave as Dictionary
		if str(wave.get("trigger_type", "")) == "region_entered":
			bands[int(wave.get("id", 0))] = (wave.get("trigger", {}) as Dictionary).get("cells", []) as Array
	var band1: Dictionary = _band_set(bands[1] as Array)
	var band2: Dictionary = _band_set(bands[2] as Array)
	await _frames(4)
	_check("① 提示：开局待刷 A2 两带 → 棋盘显示 2 个刷怪区（board_view=%d / pending=%d）" % [
		_battle.board_view.spawn_region_count(), _battle._pending_spawn_regions().size()],
		_battle.board_view.spawn_region_count() == 2 and _battle._pending_spawn_regions().size() == 2)

	# ② 走入第 1 带 → 立刻在该带内刷出第 1 波
	var c1: Vector2i = _first_free_in_band(grid, bands[1] as Array)
	grid.remove_unit(1)
	grid.place_unit(1, c1)
	await _frames(8)
	_check("② u1 走进第 1 带 %s → 立刻刷出第 1 波（spawned=%s）" % [str(c1), str(wave_director.spawned)],
		c1.x >= 0 and wave_director.spawned == [1])
	var outside1: Array[String] = _wave_cells_in_band(grid, wave_spawner, 1, band1)
	_check("② 第 1 波全部刷在触发带内（带外 %s，共 %d 名）" % [str(outside1), wave_spawner.unit_ids_of(1).size()],
		outside1.is_empty() and wave_spawner.unit_ids_of(1).size() == 4)
	_check("② 提示：第 1 带消失、只剩第 2 带（board_view=%d）" % _battle.board_view.spawn_region_count(),
		_battle.board_view.spawn_region_count() == 1
		and _battle.board_view.spawn_region_cells(0) == (bands[2] as Array).map(func(p: Variant) -> Vector2i: return Vector2i(int((p as Array)[0]), int((p as Array)[1]))))

	# ③ 第 1 波未清时提前踩进第 2 带 → 第 2 波不刷（等第 1 波清完）
	var c2: Vector2i = _first_free_in_band(grid, bands[2] as Array)
	grid.remove_unit(2)
	grid.place_unit(2, c2)
	await _frames(8)
	_check("③ 第 1 波还在时提前站进第 2 带 %s → 第 2 波不刷（spawned=%s）" % [str(c2), str(wave_director.spawned)],
		c2.x >= 0 and wave_director.spawned == [1])

	# ④ 清光第 1 波 → 已经踩在第 2 带的人立刻触发第 2 波（不要求重新踏入）
	for raw_id: Variant in wave_spawner.unit_ids_of(1):
		var unit: UnitState = _battle.scenario.unit_by_id(int(raw_id))
		if unit != null:
			unit.force_death()
	await _frames(10)
	_check("④ 清光第 1 波 → 立刻连刷第 2 波（spawned=%s）" % str(wave_director.spawned), wave_director.spawned == [1, 2])
	var band2_outside: Array[String] = _wave_cells_in_band(grid, wave_spawner, 2, band2)
	_check("④ 第 2 波全部刷在触发带内（带外 %s）" % str(band2_outside),
		band2_outside.is_empty() and wave_spawner.unit_ids_of(2).size() == 4)
	await _frames(4)
	_check("④ 提示：A2 两带都刷完 → 不再显示刷怪区（board_view=%d）" % _battle.board_view.spawn_region_count(),
		_battle.board_view.spawn_region_count() == 0)

	# ⑤ 分章白名单切换：可控名单换成 A5 [5..8] → 提示改成 A5 的三带（x 121..143 / 98..120 / 75..97）
	_battle.session.set_controlled_units([5, 6, 7, 8])
	var pending_a5: Array = _battle._pending_spawn_regions()
	var spans: Array[String] = []
	for raw_cells2: Variant in pending_a5:
		var xs: Array[int] = []
		for raw_c2: Variant in (raw_cells2 as Array):
			xs.append((raw_c2 as Vector2i).x)
		xs.sort()
		spans.append("%d..%d" % [xs[0], xs[xs.size() - 1]])
	_check("⑤ 可控名单切到 A5 [5..8] → 提示显示 A5 的三带：%s" % str(spans),
		pending_a5.size() == 3 and spans == ["121..143", "98..120", "75..97"])

	_battle.queue_free()
	await _frames(2)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
