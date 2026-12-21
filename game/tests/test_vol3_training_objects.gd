extends SceneTree
## 用户口径（2026-12-20）：四个民兵特训按章只生成自己的靶子/假人、只允许操作被特训者；
## 特训结束/跳过后剩余与已击毁的靶子/假人全部回收（含尸体、视图、棋盘占用）。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const SlamStrikeActionClass = preload("res://scripts/core/slam_strike_action.gd")
const TARGET_PROP_AIM: Vector2i = Vector2i(27, 78)
const TARGET_PROP_ANISYA: Vector2i = Vector2i(29, 74)
var _checks: int = 0
var _failures: int = 0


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


func _skip_to(battle: Node, chapter_id: String) -> bool:
	var guard: int = 0
	while battle.story_runner.current_chapter() != chapter_id and guard < 10:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(6)
	return battle.story_runner.current_chapter() == chapter_id


func _wait_turn(battle: Node, unit_id: int) -> bool:
	for attempt: int in 4:
		if battle.input_unit_id == unit_id:
			return true
		if battle.driver != null and not battle.driver.is_running():
			await battle._advance_until_player_turn()
		await _frames(4)
		if battle.input_unit_id == unit_id:
			return true
	return battle.input_unit_id == unit_id


func _prop_visible(battle: Node, cell: Vector2i) -> bool:
	var list: Array = battle.map_view._prop_sprites.get(cell, []) if battle.map_view != null else []
	if list.is_empty():
		return false
	var any_visible: bool = false
	for node: Variant in list:
		var item: CanvasItem = node as CanvasItem
		if item != null and is_instance_valid(item) and item.visible:
			any_visible = true
	return any_visible


func _active_grid_ids(battle: Node, min_id: int, max_id: int) -> Array[int]:
	var out: Array[int] = []
	for uid: int in range(min_id, max_id + 1):
		if battle.scenario.grid.has_unit(uid):
			out.append(uid)
	return out


func _run() -> void:
	print("=== vol3 训练物件按章生成/回收 + 操作白名单 ===")
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	_check("开场（演习前）：没有任何训练物件（靶 %d / 单位 %d / 目标贴图都隐藏）" % [
		battle.scenario.targets.remaining(), battle.scenario.units.size()],
		battle.scenario.targets.remaining() == 0 and battle.scenario.units.size() == 5
		and not _prop_visible(battle, TARGET_PROP_AIM) and not _prop_visible(battle, TARGET_PROP_ANISYA))
	if not await _skip_to(battle, "vol3_2_anisya"):
		_check("能跳到安妮西娅训练章", false)
		battle.queue_free()
		return
	# ---- 安妮西娅：10 靶 / 无假人 / 只显示自己的靶子 / 白名单 [3] ----
	_check("安妮西娅章：仅她自己的 10 个靶子、无假人（靶 %d / 训练单位 %s）" % [
		battle.scenario.targets.remaining(), str(_active_grid_ids(battle, 101, 114))],
		battle.scenario.targets.remaining() == 10 and _active_grid_ids(battle, 101, 114).is_empty())
	_check("安妮西娅章：贴图只显示她的靶子（T1 可见 / 阿廖莎靶隐藏）",
		_prop_visible(battle, TARGET_PROP_ANISYA) and not _prop_visible(battle, TARGET_PROP_AIM))
	var adj_cells: Array[Vector2i] = []
	for raw_adj: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var c_adj: Vector2i = battle.scenario.grid.get_cell_of(3) + raw_adj
		if battle.scenario.targets.has(c_adj):
			adj_cells.append(c_adj)
	_check("安妮西娅自身相邻格有 2 个靶子（平A 1 + 翔坠 1；实际 %s）" % str(adj_cells),
		adj_cells == [Vector2i(29, 74), Vector2i(30, 73)])
	var slam_landing: Array[Vector2i] = SlamStrikeActionClass.landing_cells(
		battle.scenario.grid.get_cell_of(3), 2.65, battle.scenario.grid, battle.scenario.targets)
	var can_hit_t2: bool = false
	for lc: Vector2i in slam_landing:
		if maxi(absi(lc.x - 30), absi(lc.y - 73)) <= 1:
			can_hit_t2 = true
	_check("训练关翔坠落点：半径内存在与 T2(30,73) 相邻的空格（%d 个候选 / 可命中 T2=%s）" % [slam_landing.size(), str(can_hit_t2)],
		can_hit_t2 and not slam_landing.has(Vector2i(30, 73)))
	_check("安妮西娅章：操作白名单 = [3]（%s）" % str(battle.session.controlled_units),
		battle.session.controlled_units == [3] and battle.session.is_player_controlled(3)
		and not battle.session.is_player_controlled(1) and not battle.session.is_player_controlled(2))
	_check("安妮西娅章：当前等输入的是安妮西娅（u%d）" % battle.input_unit_id, await _wait_turn(battle, 3))
	# 破坏 1 个靶子后跳章：剩余/已毁的靶子都应被回收
	battle.scenario.targets.damage(TARGET_PROP_ANISYA, 1)
	_check("安妮西娅章：T1 被击毁（剩 %d）" % battle.scenario.targets.remaining(),
		battle.scenario.targets.remaining() == 9)
	if not await _skip_to(battle, "vol3_3_alyosha"):
		_check("能跳到阿廖莎训练章", false)
		battle.queue_free()
		return
	# ---- 阿廖莎：1 靶 + 4 假人（101..104）；安妮西娅靶子已回收 ----
	_check("阿廖莎章：只生成自己的 1 靶 + 4 假人（靶 %d / 训练单位 %s）" % [
		battle.scenario.targets.remaining(), str(_active_grid_ids(battle, 101, 114))],
		battle.scenario.targets.remaining() == 1 and battle.scenario.targets.has(TARGET_PROP_AIM)
		and _active_grid_ids(battle, 101, 114) == [101, 102, 103, 104])
	_check("阿廖莎章：贴图切换为阿廖莎靶可见、安妮西娅靶已收起",
		_prop_visible(battle, TARGET_PROP_AIM) and not _prop_visible(battle, TARGET_PROP_ANISYA))
	_check("阿廖莎章：操作白名单 = [2]（%s）" % str(battle.session.controlled_units),
		battle.session.controlled_units == [2])
	_check("阿廖莎章：当前等输入的是阿廖莎（u%d）" % battle.input_unit_id, await _wait_turn(battle, 2))
	# 击毁 1 个靶子 + 打倒 1 个假人 → 章末/跳章后连尸体、视图一起回收
	battle.scenario.targets.damage(TARGET_PROP_AIM, 1)
	var d101: UnitState = battle.scenario.unit_by_id(101)
	_check("阿廖莎章：假人 u101 存在（HP%d）" % (d101.get_hp() if d101 != null else -1), d101 != null)
	if d101 != null:
		d101.apply_damage(1.0)
		battle.session.sync_deaths()
	_check("阿廖莎章：u101 已死且留下尸体（尸体数 %d）" % battle.session.corpses.count(),
		d101 != null and d101.is_dead() and battle.session.corpses.count() == 1)
	# ---- 马克西姆：只生成自己 1 个假人 114；阿廖莎的靶子/假人（含尸体）已回收 ----
	if not await _skip_to(battle, "vol3_4_maxim"):
		_check("能跳到马克西姆训练章", false)
		battle.queue_free()
		return
	_check("马克西姆章：只生成自己的 u114（靶 %d / 训练单位 %s）" % [
		battle.scenario.targets.remaining(), str(_active_grid_ids(battle, 101, 114))],
		battle.scenario.targets.remaining() == 0 and _active_grid_ids(battle, 101, 114) == [114])
	_check("阿廖莎章回收：u101..104 不在会话/棋盘/视图，尸体清空（尸体 %d / 会话含训练单位 %s）" % [
		battle.session.corpses.count(), str(battle.session.units.filter(func(u: UnitState) -> bool: return u.unit_id >= 101 and u.unit_id <= 104).size())],
		battle.session.corpses.count() == 0
		and battle.session.units.filter(func(u: UnitState) -> bool: return u.unit_id >= 101 and u.unit_id <= 104).size() == 0
		and not battle._unit_views.has(101) and not battle._unit_views.has(102)
		and not battle._unit_views.has(103) and not battle._unit_views.has(104))
	_check("阿廖莎章回收：靶子贴图全部收起（阿廖莎靶已不可见）", not _prop_visible(battle, TARGET_PROP_AIM))
	_check("马克西姆章：操作白名单 = [1]（%s）" % str(battle.session.controlled_units),
		battle.session.controlled_units == [1])
	_check("马克西姆章：当前等输入的是马克西姆（u%d）" % battle.input_unit_id, await _wait_turn(battle, 1))
	# ---- 帕拉萨提：9 个假人（105..113），无靶子；马克西姆假人已回收 ----
	if not await _skip_to(battle, "vol3_5_prasatige"):
		_check("能跳到帕拉萨提训练章", false)
		battle.queue_free()
		return
	_check("帕拉萨提章：只生成自己的 9 个假人、无靶（靶 %d / 训练单位 %s）" % [
		battle.scenario.targets.remaining(), str(_active_grid_ids(battle, 101, 114))],
		battle.scenario.targets.remaining() == 0
		and _active_grid_ids(battle, 101, 114) == [105, 106, 107, 108, 109, 110, 111, 112, 113])
	_check("马克西姆章回收：u114 不在会话/棋盘/视图", not battle.session.units.any(func(u: UnitState) -> bool: return u.unit_id == 114)
		and not battle.scenario.grid.has_unit(114) and not battle._unit_views.has(114))
	_check("帕拉萨提章：操作白名单 = [4]（%s）" % str(battle.session.controlled_units),
		battle.session.controlled_units == [4])
	_check("帕拉萨提章：当前等输入的是帕拉萨提（u%d）" % battle.input_unit_id, await _wait_turn(battle, 4))
	# ---- 开战前：全部训练物件回收，操作权还给 5 人 ----
	if not await _skip_to(battle, "vol3_6_prebattle"):
		_check("能跳到开战前章", false)
		battle.queue_free()
		return
	_check("开战前：训练靶子/假人全部回收（靶 %d / 训练单位 %s）" % [
		battle.scenario.targets.remaining(), str(_active_grid_ids(battle, 101, 114))],
		battle.scenario.targets.remaining() == 0 and _active_grid_ids(battle, 101, 114).is_empty()
		and battle.session.units.size() == 5 and battle.session.corpses.count() == 0)
	# 开战前对话结束时 / 跳过开战前章会补跑 control_units=[1..5] 再 battle_start
	battle.story_runner.skip_chapter()
	await _frames(10)
	_check("开战前跳过 → 战斗章：操作白名单 = 全员 5 人（%s，chapter=%s）" % [str(battle.session.controlled_units), battle.story_runner.current_chapter()],
		battle.story_runner.current_chapter() == "vol3_7_battle" and battle.session.controlled_units == [1, 2, 3, 4, 5]
		and battle.session.is_player_controlled(1) and battle.session.is_player_controlled(2)
		and battle.session.is_player_controlled(3) and battle.session.is_player_controlled(4) and battle.session.is_player_controlled(5))
	battle.queue_free()
	await _frames(2)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
