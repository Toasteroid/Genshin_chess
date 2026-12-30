extends SceneTree
## 用户 2026-12-31 bug 1 守卫（真实 BattleScene + 真实点击 + 悔棋按钮 + 真实刷怪区）：
## 踏入刷怪区（触发当前波刷出）→ 悔棋退回 → 再次踏入刷怪区，同一波必须**再次刷出来**。
## 旧代码根因：BattleTransaction.restore 只从 scenario.units 数组删掉回滚掉的新单位，
## scenario._by_id / 武器表 / TurnManager / session.units 仍留着它们的 id →
## 再次进入时 WaveSpawner 自动 id（max+1）撞上陈旧记录 → spawn_unit 报「unit_id 重复」→ 波次永远刷不出来。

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
	for _i: int in n:
		await process_frame


func _band_set(cells: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw: Variant in cells:
		if raw is Array and (raw as Array).size() == 2:
			out[Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))] = true
	return out


func _run() -> void:
	print("=== 悔棋后再次踏入刷怪区必须重新刷怪（bug 1）===")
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
	_check("进入 A2 战斗（chapter=%s / input=%d）" % [_battle.story_runner.current_chapter(), _battle.input_unit_id],
		_battle.input_unit_id >= 0 and _battle.story_runner.current_chapter() == "vol5_2_a2")
	if _battle.input_unit_id < 0:
		_finish()
		return
	var grid: GridState = _battle.grid
	var wave_director: WaveDirector = _battle.wave_director
	var wave_spawner: WaveSpawner = _battle.wave_spawner
	var scenario: BattleScenario = _battle.scenario
	var session: BattleSession = _battle.session
	var band1: Dictionary = {}
	for raw_wave: Variant in wave_director.waves:
		var wave: Dictionary = raw_wave as Dictionary
		if int(wave.get("id", 0)) == 1:
			band1 = _band_set((wave.get("trigger", {}) as Dictionary).get("cells", []) as Array)
	var actor: UnitState = session.current_unit()
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var mr: MoveRange = _battle.move_range
	# 选一格「1 AP 可达（走完还剩 AP → 可以悔棋）且在刷怪区带 1 内」的落点
	var dest: Vector2i = Vector2i(-1, -1)
	if mr != null:
		for raw_cell: Vector2i in mr.cells_of_tier(MoveRange.Tier.ONE_AP):
			if band1.has(raw_cell):
				dest = raw_cell
				break
	_check("找到 1 格：在刷怪区 1 带内、1AP 可达（%s，从 %s 出发；SPEED=%d）" % [
		str(dest), str(from_cell), actor.attributes.get_final_int(AttributeSet.SPEED)], dest.x >= 0)
	if dest.x < 0:
		_finish()
		return
	_check("踏入前：第 1 波未刷（spawned=%s）" % str(wave_director.spawned), wave_director.spawned.is_empty())
	# ① 真实像素点击 → 走进刷怪区 → 第 1 波刷出
	await _driver._click_world(dest)
	await _frames(30)
	var actor_after: UnitState = session.current_unit()
	_check("① 真实点击走进刷怪区：单位到达 %s（%s）" % [str(dest), str(grid.get_cell_of(actor.unit_id))],
		grid.get_cell_of(actor.unit_id) == dest)
	_check("① 踏入刷怪区 → 第 1 波刷出（spawned=%s / 单位数=%d / 错误=%s）" % [
		str(wave_director.spawned), wave_spawner.unit_ids_of(1).size(), str(wave_spawner.errors)],
		wave_director.spawned == [1] and wave_spawner.unit_ids_of(1).size() == 4 and wave_spawner.errors.is_empty())
	var first_ids: Array = wave_spawner.unit_ids_of(1).duplicate()
	_check("① 第 1 波 4 名敌人真实进入棋盘/单位表/视图（%s）" % str(first_ids),
		first_ids.size() == 4 and not first_ids.has(actor.unit_id)
		and grid.has_unit(int(first_ids[0])) and scenario.unit_by_id(int(first_ids[0])) != null
		and _battle.unit_views.view_of(int(first_ids[0])) != null)
	_check("① 此时可悔棋（can_undo=%s / 按钮可用=%s）" % [str(_battle.can_undo()), str(_battle.undo_button.is_available())],
		_battle.can_undo() and _battle.undo_button.is_available())
	# ② 点真实悔棋按钮 → 退回原格 + 第 1 波整体回滚（含 id 记录/武器/会话单位表/行动轴/视图）
	_battle.undo_button.pressed.emit()
	await _frames(40)
	_check("② 悔棋后单位退回原格（%s）" % str(grid.get_cell_of(actor.unit_id)),
		grid.get_cell_of(actor.unit_id) == from_cell)
	var leftovers: Array[String] = []
	for uid: int in first_ids:
		if scenario.unit_by_id(uid) != null:
			leftovers.append("by_id:%d" % uid)
		if scenario.main_weapon_of(uid) != null:
			leftovers.append("weapon:%d" % uid)
		if grid.has_unit(uid):
			leftovers.append("grid:%d" % uid)
		if session.turn_manager.get_unit(uid) != null:
			leftovers.append("turn:%d" % uid)
		if _battle.unit_views.view_of(uid) != null:
			leftovers.append("view:%d" % uid)
		for su: UnitState in session.units:
			if su.unit_id == uid:
				leftovers.append("session:%d" % uid)
				break
	_check("② 悔棋回滚后第 1 波没有残留（spawned=%s / 残留=%s）" % [str(wave_director.spawned), str(leftovers)],
		wave_director.spawned.is_empty() and wave_spawner.unit_ids_of(1).is_empty() and leftovers.is_empty())
	# ③ 再次踏入刷怪区 → 第 1 波必须重新刷出来（旧代码：unit_id 重复 → 失败，spawned 永远空）
	_check("③ 悔棋后单位仍可再次走进刷怪区（AP=%d / can_undo=%s）" % [actor.get_ap(), str(_battle.can_undo())],
		actor.get_ap() >= 1 and not _battle.can_undo())
	await _driver._click_world(dest)
	await _frames(30)
	var re_ids: Array = wave_spawner.unit_ids_of(1).duplicate()
	_check("③ 再次踏入刷怪区 → 第 1 波重新刷出（spawned=%s / ids=%s / errors=%s）" % [
		str(wave_director.spawned), str(re_ids), str(wave_spawner.errors)],
		wave_director.spawned == [1] and re_ids.size() == 4 and wave_spawner.errors.is_empty())
	_check("③ 重刷的 4 名敌人都在棋盘/单位表/视图里（%s）" % str(re_ids),
		re_ids.size() == 4 and grid.has_unit(int(re_ids[0])) and scenario.unit_by_id(int(re_ids[0])) != null
		and _battle.unit_views.view_of(int(re_ids[0])) != null
		and session.turn_manager.get_unit(int(re_ids[0])) != null)
	_check("③ 重刷后场景装配/波次错误为空（scenario.errors=%s）" % str(scenario.errors),
		scenario.errors.is_empty() and wave_spawner.errors.is_empty())
	_driver.running = false
	_driver.queue_free()
	_battle.queue_free()
	await _frames(2)
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
