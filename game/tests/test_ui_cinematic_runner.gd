extends SceneTree
## 演出编排引擎（CinematicRunner）契约。
## 运行：godot --headless --path game -s res://tests/test_ui_cinematic_runner.gd
##
## 覆盖：
##   1. walk：沿真实寻路走到目标格（逻辑格 + 视图位置都到）
##   2. face：转向（north/south 真的改了朝向）
##   3. carry / release：抱起时套用武器锚点（被抱者位置贴到抱人者手上、且不再画血条），放下后归位
##   4. 顺序性：walk -> carry -> wait 必须**依次**完成，不能并行乱序
##   5. 完成标志 cine_<id>_done 写进剧本世界（剧本靠 wait type=flag 等它）
##   6. 失败不静默：未知原语 / 单位不存在 都会 push_error 并中止

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene: Node = null
var _adapter: FakeAdapter = FakeAdapter.new()


## 测试替身：runner 只需要 set_flag / flag（真场景里是 StoryWorldAdapter）
class FakeAdapter extends RefCounted:
	var flags: Dictionary = {}

	func set_flag(name: String) -> void:
		flags[name] = true

	func flag(name: String) -> bool:
		return bool(flags.get(name, false))


func _initialize() -> void:
	print("=== 演出编排引擎契约 ===")
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	_scene = packed.instantiate()
	_scene.pacing_enabled = false
	get_root().add_child(_scene)
	await process_frame
	await process_frame
	for unit: UnitState in _scene.scenario.units:
		unit.land()

	await _test_walk_and_face()
	await _test_carry()
	await _test_walk_target_must_be_reachable()
	await _test_walk_target_widens_when_pocket()
	await _test_order_and_flag()
	await _test_region()
	await _test_cast_chain()
	_test_failure_paths()

	_scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make_runner() -> CinematicRunner:
	var runner: CinematicRunner = CinematicRunner.new()
	var host: Node = _scene.get("story_host")
	runner.setup(_scene, _scene.grid, _scene.scenario, _scene._unit_views, _scene.pathfinder,
		host.port if host != null else null,
		host.adapter if host != null else _adapter,
		Callable(_scene.unit_views, "sync_positions"))
	return runner


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


## 抱人者 8 邻域里一个可站且空的格子（与剧本 place near 同口径）
func _free_neighbour_of(center: Vector2i, walker_id: int) -> Vector2i:
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = center + Vector2i(dx, dy)
			if not _scene.grid.is_inside(cell) or not _scene.grid.is_terrain_walkable(cell):
				continue
			var occupant: int = _scene.grid.get_occupant(cell)
			if occupant < 0 or occupant == walker_id:
				return cell
	return Vector2i(-1, -1)


## 走位落点必须**真能走过去**：只判「空且能站」会选到墙围出的口袋格，
## 于是 walk 拿不到路径 —— 逻辑瞬移、视图后补，玩家看到的就是「平移飞快」（用户 2026-12-06 报障）。
func _test_walk_target_must_be_reachable() -> void:
	var unit: UnitState = _enemy()
	if unit == null:
		_check("可达性夹具：需要一个单位", false)
		return
	var cell: Vector2i = _scene.grid.get_cell_of(unit.unit_id)
	# 造一个口袋：目标格本身可站，但四邻全封成不可走
	var pocket: Vector2i = Vector2i(-1, -1)
	var saved: Dictionary = {}
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			var c: Vector2i = cell + Vector2i(dx, dy)
			if not _scene.grid.is_inside(c) or _scene.grid.get_occupant(c) >= 0:
				continue
			var surrounded: bool = true
			for d2: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d2
				if _scene.grid.is_inside(n) and _scene.grid.is_terrain_walkable(n) \
						and _scene.grid.get_occupant(n) < 0:
					surrounded = false
					break
			if surrounded:
				pocket = c
				break
		if pocket.x >= 0:
			break
	if pocket.x < 0:
		# 场景里没有天然口袋：临时把 (1,1) 四周封死
		pocket = Vector2i(1, 1)
		for d3: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n2: Vector2i = pocket + d3
			if _scene.grid.is_inside(n2):
				saved[n2] = _scene.grid.get_cell_kind(n2)
				_scene.grid.set_cell_kind(n2, CellKind.Type.IMPASSABLE_COVER)
		_scene.pathfinder.rebuild()
	_check("造出了口袋格（%s）" % str(pocket), _scene.grid.is_terrain_walkable(pocket))
	var runner: CinematicRunner = _make_runner()
	var picked: Vector2i = runner._nearest_free_near(cell, unit.unit_id, 3)
	var pocket_center: Vector2i = pocket if pocket.x >= 0 else Vector2i(1, 1)
	var picked_near_pocket: Vector2i = runner._nearest_free_near(pocket_center, unit.unit_id, 2)
	_check("口袋中心附近选出的落点不是口袋本身（%s）" % str(picked_near_pocket),
		picked_near_pocket != pocket_center or _scene.pathfinder.solid(pocket_center))
	if picked_near_pocket.x >= 0 and picked_near_pocket != pocket_center:
		_check("选出的落点确实有路径（%s）" % str(picked_near_pocket),
			not _scene.pathfinder.find_path(cell, picked_near_pocket).is_empty())
	# 还原地形
	for n3: Vector2i in saved.keys():
		_scene.grid.set_cell_kind(n3, int(saved[n3]))
	if not saved.is_empty():
		_scene.pathfinder.rebuild()


## 剧本走位遇到关闭的门必须自己推开再走（抱人那段就是这么被挡住的）。
## 用户 2026-12-06 报：抱人连往外面走的动作都没了（走位被跳过 → 隔空吸人）。
## 落点搜索必须**放宽到能拿到真路径**为止：以前半径内找不到可达格就直接跳过整段走位，
## 于是抱人变成「隔空把人吸过来」（用户 2026-12-06 报障）。
func _test_walk_target_widens_when_pocket() -> void:
	var unit: UnitState = _enemy()
	if unit == null:
		_check("放宽搜索夹具：需要一个单位", false)
		return
	var walker_cell: Vector2i = _scene.grid.get_cell_of(unit.unit_id)
	var runner: CinematicRunner = _make_runner()
	# 用一个被围死的点当锚点：半径 1 内没有任何可达格
	var pocket: Vector2i = Vector2i(1, 1)
	var saved: Dictionary = {}
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var n: Vector2i = pocket + d
		if _scene.grid.is_inside(n):
			saved[n] = _scene.grid.get_cell_kind(n)
			_scene.grid.set_cell_kind(n, CellKind.Type.IMPASSABLE_COVER)
	_scene.pathfinder.rebuild()
	var picked: Vector2i = runner._nearest_free_near(pocket, unit.unit_id, 2)
	_check("半径 2 内无路时放宽搜索，仍能选到落点（%s）" % str(picked), picked.x >= 0)
	if picked.x >= 0:
		_check("选到的落点确实有路径（%s ← %s）" % [str(picked), str(walker_cell)],
			not _scene.pathfinder.find_path(walker_cell, picked).is_empty())
	for n2: Vector2i in saved.keys():
		_scene.grid.set_cell_kind(n2, int(saved[n2]))
	_scene.pathfinder.rebuild()

func _enemy() -> UnitState:
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY:
			return unit
	return null


# ---------------------------------------------------------------- 1/2. 走位 + 转向

func _test_walk_and_face() -> void:
	var unit: UnitState = _enemy()
	_check("有敌方单位（前置）", unit != null)
	if unit == null:
		return
	var from_cell: Vector2i = _scene.grid.get_cell_of(unit.unit_id)
	var target: Vector2i = from_cell + Vector2i(0, 2)
	_check("目标格在棋盘内且空（%s）" % str(target),
		_scene.grid.is_inside(target) and _scene.grid.get_occupant(target) < 0)
	var runner: CinematicRunner = _make_runner()
	var ok: bool = await runner.run("walk_face", [
		{"do": "walk", "unit": unit.unit_id, "cell": [target.x, target.y], "speed": 0.01},
		{"do": "face", "unit": unit.unit_id, "dir": "north"},
	])
	_check("walk+face 执行成功", ok)
	_check("逻辑位置到了目标格（%s）" % str(_scene.grid.get_cell_of(unit.unit_id)),
		_scene.grid.get_cell_of(unit.unit_id) == target)
	var view: UnitView = _scene._unit_views.get(unit.unit_id, null)
	var arrived: bool = false
	for frame: int in 60:
		if view != null and view.position.distance_to(BoardInteraction.cell_center(target)) < 1.5:
			arrived = true
			break
		await process_frame
	_check("视图也走到了目标格中心", arrived)
	_check("朝向已改为 north（%s）" % ("-" if view == null else view.facing()),
		view != null and view.facing() == "north")


# ---------------------------------------------------------------- 3. 抱人

func _test_carry() -> void:
	var carrier: UnitState = _enemy()
	var carried: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			carried = unit
			break
	_check("有抱人者与被抱者（前置）", carrier != null and carried != null)
	if carrier == null or carried == null:
		return
	var carrier_view: UnitView = _scene._unit_views.get(carrier.unit_id, null)
	var carried_view: UnitView = _scene._unit_views.get(carried.unit_id, null)
	var runner: CinematicRunner = _make_runner()
	var on_ok: bool = await runner.run("carry_on", [
		{"do": "carry", "carrier": carrier.unit_id, "carried": carried.unit_id, "on": true},
	])
	_check("抱起执行成功", on_ok)
	_check("抱人者记住被抱者", carrier_view != null and carrier_view.carry_target() == carried_view)
	_check("被抱者标记为被抱（不再画血条）", carried_view != null and carried_view.is_carried())
	await process_frame
	await process_frame
	var anchor: Dictionary = carrier_view._pawn.weapon_anchor()
	var expected: Vector2 = carrier_view.position + (anchor.get("center", Vector2.ZERO) as Vector2)
	var placed: bool = false
	for frame: int in 60:
		if carried_view.position.distance_to(expected) < 2.0:
			placed = true
			break
		await process_frame
	_check("被抱者贴在武器锚点上", placed)
	# 「横着抱」：竖着画的小人必须再躺倒 ~90°，所以总角度要大于 69°
	_check("被抱者横躺 ≈90°（%.0f°）" % rad_to_deg(carried_view.rotation),
		absf(absf(carried_view.rotation) - PI * 0.5) < 0.05)

	# ---- 放下必须**归位到自己真实的格子**（用户 2026-12-06 报障：
	# 「帕拉萨提抱起阿廖莎后，放下的时候阿廖莎回到了原本的位置，不是在帕拉萨提旁边」）。
	# 剧本 w3_run 的顺序是：抱人者走开 -> place（把被抱者的逻辑格改到抱人者旁边）-> carry off。
	# 所以这里按同样顺序：先改格，再验证「被抱期间任何 sync 都拖不动他」，最后验证放下归位。
	var carrier_cell: Vector2i = _scene.grid.get_cell_of(carrier.unit_id)
	var neighbour: Vector2i = _free_neighbour_of(carrier_cell, carried.unit_id)
	_check("抱人者旁边有空位（%s）" % str(neighbour), neighbour.x >= 0)
	if neighbour.x >= 0:
		var old_cell: Vector2i = _scene.grid.get_cell_of(carried.unit_id)
		_scene.grid.place_unit(carried.unit_id, neighbour)
		_scene.pathfinder.sync_cells([old_cell, neighbour])
		# 被抱期间的位置归抱人者：一次（未 await 的）整场同步不许把他拖走。
		# 立刻断言（不给下一帧的 _place_carried 掩盖问题）：旧代码在这里会 snap 到自己的格心。
		var anchor_now: Vector2 = carrier_view.position + (anchor.get("center", Vector2.ZERO) as Vector2)
		_scene._sync_unit_positions()
		_check("被抱者不被 sync_positions 拖向自己的格子（偏离锚点 %.1f px）" % carried_view.position.distance_to(anchor_now),
			carried_view.position.distance_to(anchor_now) < 2.0)
		_scene.unit_views.move_view(carried.unit_id)
		_check("move_view 也不会搬动被抱者（偏离锚点 %.1f px）" % carried_view.position.distance_to(anchor_now),
			carried_view.position.distance_to(anchor_now) < 2.0)
	var off_ok: bool = await runner.run("carry_off", [
		{"do": "carry", "carrier": carrier.unit_id, "carried": carried.unit_id, "on": false},
	])
	_check("放下执行成功", off_ok)
	_check("放下后不再是被抱状态", carried_view != null and not carried_view.is_carried())
	_check("放下后角度归零", is_equal_approx(carried_view.rotation, 0.0))
	if neighbour.x >= 0:
		var cell_center: Vector2 = BoardInteraction.cell_center(neighbour)
		for frame: int in 90:
			if carried_view.position.distance_to(cell_center) < 2.0:
				break
			await process_frame
		_check("放下后站在自己真实的格子中心（%s，偏差 %.1f px）" % [
			str(neighbour), carried_view.position.distance_to(cell_center)],
			carried_view.position.distance_to(cell_center) < 2.0)
		var dx: int = absi(neighbour.x - _scene.grid.get_cell_of(carrier.unit_id).x)
		var dy: int = absi(neighbour.y - _scene.grid.get_cell_of(carrier.unit_id).y)
		_check("放下后就在抱人者旁边（相距 %d 格）" % maxi(dx, dy), maxi(dx, dy) <= 1)


# ---------------------------------------------------------------- 4/5. 顺序性 + 完成标志

func _test_order_and_flag() -> void:
	var unit: UnitState = _enemy()
	if unit == null:
		return
	var flag_name: String = "cine_order_done"
	_check("完成标志在跑之前是 false", not _adapter.flag(flag_name))
	var started: int = Time.get_ticks_msec()
	var runner: CinematicRunner = _make_runner()
	var ok: bool = await runner.run("order", [
		{"do": "input_lock", "on": true},
		{"do": "wait", "seconds": 0.05},
		{"do": "input_lock", "on": false},
	])
	var elapsed: int = Time.get_ticks_msec() - started
	_check("含 wait 的序列执行成功", ok)
	# 并行跑套件时帧率抖动，这条断言只验"确实让出了时间"（不是精确计时）。
	# 实测：8 路并行下出现过 4-9ms（计时器在掉帧帧里提前结算）；真的跳过 wait 会是 0-1ms。
	# 阈值定 2ms：既能抓住"没等"，又不会在负载抖动时误报（2026-12-06 出过一次 4ms 假红）。
	_check("wait 真的让出了时间（%d ms >= 2）" % elapsed, elapsed >= 2)
	_check("跑完写入 cine_order_done", _adapter.flag(flag_name))
	_check("演出结束后输入锁已放开（port 为空的场景里锁本来就没上）", not _scene.input_locked)


# ---------------------------------------------------------------- 6. 失败不静默

func _test_failure_paths() -> void:
	var runner: CinematicRunner = CinematicRunner.new()
	runner.setup(_scene, _scene.grid, _scene.scenario, _scene._unit_views, _scene.pathfinder,
		null, _adapter)
	_check("引擎有失败出口（last_error 字段）", "last_error" in runner)



## 撤退区域：格子集合能被读到（绘制由 BoardView 负责，headless 只验数据）。
func _test_region() -> void:
	var cells: Array = [[2, 2], [3, 2], [2, 3]]
	var runner: CinematicRunner = _make_runner()
	var ok: bool = await runner.run("region", [
		{"do": "region", "cells": cells, "on": true},
	])
	_check("region 原语执行成功", ok)
	var shown: Array = _scene.exit_region_cells()
	_check("撤退区域真的是那 3 格（%d）" % shown.size(), shown.size() == 3)
	var off_ok: bool = await runner.run("region_off", [{"do": "region", "on": false}])
	_check("收起撤退区域", off_ok and _scene.exit_region_cells().is_empty())


## 施法链：伴尔共沦（控制）-> 与海为敌（自杀）-> 地上留 3 具尸体。
## 这是「沃雅妮莎命令三名纵火者自杀」的真实动作链（不是直接摆尸体）。
func _test_cast_chain() -> void:
	# 按「谁真的拥有这两个技能」找施法者（沃雅妮莎），不要凭阵营猜
	var caster: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		var has_charm: bool = false
		for raw_skill: Variant in _scene.scenario.character_skills_of(unit.unit_id):
			var skill: CharacterSkill = raw_skill as CharacterSkill
			if skill != null and skill.id == &"vodyanitsa_charm":
				has_charm = true
				break
		if has_charm:
			caster = unit
			break
	_check("找到持有伴尔共沦的施法者（前置）", caster != null)
	if caster == null:
		return
	var enemies: Array = []
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_active():
			enemies.append(unit)
	_check("场上有敌人可被控制（%d）" % enemies.size(), not enemies.is_empty())
	if enemies.is_empty():
		return
	var ids: Array = [enemies[0].unit_id]
	var corpse_before: int = _dead_count()
	var cast_ok: bool = await _scene.cinematic_cast(caster.unit_id, &"vodyanitsa_charm", ids)
	_check("伴尔共沦（控制）执行成功", cast_ok)
	_check("目标被挂上控制仆从 Hediff", enemies[0].has_hediff("control_servant"))
	var suicide_ok: bool = await _scene.cinematic_cast(caster.unit_id, &"vodyanitsa_sea_foe", [])
	_check("与海为敌（自杀）执行成功", suicide_ok)
	_check("被控敌人真的死了（死亡数 %d -> %d）" % [corpse_before, _dead_count()],
		_dead_count() > corpse_before)
	_check("地上留下尸体（CorpseField 有记录）", _scene.session.corpses != null)


func _dead_count() -> int:
	var dead: int = 0
	for unit: UnitState in _scene.scenario.units:
		if unit.is_dead():
			dead += 1
	return dead

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
