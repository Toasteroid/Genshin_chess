extends SceneTree
## 战斗中跳过一波 —— 用户 2026-12-05 报障的精确场景。
##
## 之前的跳过测试都是「开打前就跳」，漏掉了真正的玩法路径：
##   进入第一波 -> 打掉几个 -> 敌人已经行动/移动过 -> 这时按 SKIP。
## 在这个状态下跳过第一波，必须满足：
##   ① 第二波正常刷新（同一个战斗流程）；
##   ② 第一波**残兵**全部撤场：行动轴、行动轴面板、场上都不许再出现；
##   ③ 跳过第二波到达第三波后，心控特效 + 命令自杀 + 尸体都要出现。
##
## 运行：godot --headless --path game -s res://tests/test_story_skip_midcombat.gd

const LEVEL: String = "fairy_village_01"
const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 战斗中跳过一波（用户报障场景）===")
	_run.call_deferred()


func _run() -> void:
	await _scenario(false)
	await _scenario(true)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _scenario(pacing_on: bool) -> void:
	print("--- %s ---" % ("pacing 开（动画/await 全开）" if pacing_on else "pacing 关（快速）"))
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = pacing_on
	scene.enemy_aim_seconds = 0.25 if pacing_on else 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	for i: int in 2:
		scene.story_runner.skip_chapter()
		await _frames(3)
	# 到教学三后直接跳到第一波（开打）
	while scene.story_runner.current_chapter() != "wave_1" and _checks < 40:
		scene.story_runner.skip_chapter()
		await _frames(3)
	_check("进入第一波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_1")
	var wave1: Array = scene.wave_spawner.unit_ids_of(1)
	_check("第一波已刷出（%d 人：%s）" % [wave1.size(), str(wave1)], wave1.size() >= 6)

	# ---- 真正的「战斗中」状态 ----
	# 打掉两个、让一个敌人走两步（AI 移动就是改格子 + pathfinder 同步）
	var killed: int = 0
	for raw: Variant in wave1:
		var unit: UnitState = scene.scenario.unit_by_id(int(raw))
		if unit == null or unit.is_dead():
			continue
		if killed < 2:
			unit.apply_direct_hp_loss(unit.get_hp() + 999)
			killed += 1
	_check("战斗中打掉 2 个（实际 %d）" % killed, killed == 2)
	var moved_ok: bool = false
	for raw: Variant in wave1:
		var uid: int = int(raw)
		var unit: UnitState = scene.scenario.unit_by_id(uid)
		if unit == null or unit.is_dead():
			continue
		var from_cell: Vector2i = scene.grid.get_cell_of(uid)
		var to_cell: Vector2i = _free_neighbour(scene, from_cell)
		if to_cell.x >= 0 and scene.grid.place_unit(uid, to_cell):
			scene.pathfinder.sync_cells([from_cell, to_cell])
			moved_ok = true
			break
	_check("战斗中还有一个敌人移动过（模拟 AI 走位）", moved_ok)
	scene.session.sync_deaths()
	await _frames(4)
	_check("此刻场上是「残兵」状态（活 %d）" % _alive_of_wave(scene, wave1),
		_alive_of_wave(scene, wave1) >= 1)

	# ---- 现在按 SKIP（战斗中跳第一波）----
	scene.story_runner.skip_chapter()
	await _frames(6)

	_check("跳到第二波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_2")
	_check("第二波正常刷新（spawned=%s）" % str(scene.wave_director.spawned),
		scene.wave_director.spawned.has(2) and scene.wave_spawner.unit_ids_of(2).size() > 0)
	var leaked_axis: Array = []
	var leaked_panel: Array = []
	var bar_ids: Array = []
	for raw_entry: Variant in scene.hud.turn_order_bar.entries():
		bar_ids.append(int((raw_entry as Dictionary).get("unit_id", -1)))
	var axis: Array = scene.session.turn_manager.action_axis()
	for raw: Variant in wave1:
		var uid: int = int(raw)
		if axis.has(uid):
			leaked_axis.append(uid)
		if bar_ids.has(uid):
			leaked_panel.append(uid)
	_check("第一波残兵不在行动轴里（漏出 %s）" % str(leaked_axis), leaked_axis.is_empty())
	_check("第一波残兵不在行动轴面板里（漏出 %s）" % str(leaked_panel), leaked_panel.is_empty())
	_check("第一波残兵不在场上（活 %d）" % _alive_of_wave(scene, wave1),
		_alive_of_wave(scene, wave1) == 0)
	# 死掉的单位保留在 session.units 里是正常的（尸体/胜利判定要用）；这里只要求
	# 「还活着的残兵」已经彻底离开战斗。
	var in_session: int = 0
	for raw: Variant in wave1:
		var w1_unit: UnitState = scene.scenario.unit_by_id(int(raw))
		if w1_unit != null and (w1_unit.is_dead() or w1_unit.is_gone()):
			continue
		for unit: UnitState in scene.session.units:
			if unit.unit_id == int(raw):
				in_session += 1
	_check("第一波活着的残兵不在 session.units 里（%d）" % in_session, in_session == 0)

	# ---- 关键：跨一个大回合 ----
	# 行动轴每个大回合都会从「单位表」重建。跳过的第一波如果有谁还留在单位表里，
	# 下一回合就会**全部复活到轴上**（用户截图里那 12 个头像就是这么来的）。
	scene.session.turn_manager.begin_round()
	await _frames(3)
	var axis2: Array = scene.session.turn_manager.action_axis()
	var bar2: Array = []
	for raw_entry: Variant in scene.hud.turn_order_bar.entries():
		bar2.append(int((raw_entry as Dictionary).get("unit_id", -1)))
	var revived: Array = []
	for raw: Variant in wave1:
		if axis2.has(int(raw)) or bar2.has(int(raw)):
			revived.append(int(raw))
	_check("跨回合后第一波残兵没有复活到行动轴（复活 %s / 轴 %s）" % [str(revived), str(axis2)],
		revived.is_empty())

	# ---- 再跳一次：第二波 -> 第三波，验演出 ----
	scene.story_runner.skip_chapter()
	await _frames(6)
	_check("跳到第三波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_3")
	var corpses_before: int = scene.session.corpses.count()
	await _play_until_flag(scene, "cine_w3_vodya_done", 4000)
	_check("第三波演出跑完（carry=%s run=%s vodya=%s）" % [
		str(scene.story_host.adapter.flag("cine_w3_carry_done")),
		str(scene.story_host.adapter.flag("cine_w3_run_done")),
		str(scene.story_host.adapter.flag("cine_w3_vodya_done"))],
		scene.story_host.adapter.flag("cine_w3_vodya_done"))
	_check("心控+自杀后留下尸体（%d -> %d）" % [corpses_before, scene.session.corpses.count()],
		scene.session.corpses.count() - corpses_before >= 3)
	var charm_cells: int = 0
	var caster_cell: String = str(scene.grid.get_cell_of(2))
	for raw_line: Variant in scene.presentation_log:
		var entry: String = str(raw_line)
		if entry.begins_with("skill_fx:vodyanitsa_charm@"):
			if entry.get_slice("@", 1) != caster_cell:
				charm_cells += 1
	_check("心控特效打在目标身上（%d 处）" % charm_cells, charm_cells >= 3)

	scene.queue_free()
	await _frames(1)


func _play_until_flag(scene, flag: String, max_frames: int) -> void:
	var guard: int = 0
	while guard < max_frames and not scene.story_host.adapter.flag(flag):
		guard += 1
		if scene.story_view.is_busy():
			scene.story_view.advance()
		await _frames(1)


func _alive_of_wave(scene, ids: Array) -> int:
	var n: int = 0
	for raw: Variant in ids:
		var unit: UnitState = scene.scenario.unit_by_id(int(raw))
		if unit != null and not unit.is_dead() and not unit.is_gone():
			n += 1
	return n


func _free_neighbour(scene, cell: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = cell + d
		if not scene.grid.is_inside(c):
			continue
		if scene.grid.is_terrain_walkable(c) and scene.grid.get_occupant(c) < 0:
			return c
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
