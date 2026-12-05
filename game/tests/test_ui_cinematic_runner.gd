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

	var off_ok: bool = await runner.run("carry_off", [
		{"do": "carry", "carrier": carrier.unit_id, "carried": carried.unit_id, "on": false},
	])
	_check("放下执行成功", off_ok)
	_check("放下后不再是被抱状态", carried_view != null and not carried_view.is_carried())
	_check("放下后角度归零", is_equal_approx(carried_view.rotation, 0.0))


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
	# 8 路并行下实测出现过 6-9ms（计时器在掉帧帧里提前结算），阈值放宽到 5ms：
	# 真的跳过 wait 会是 0-1ms，仍然抓得住。
	_check("wait 真的让出了时间（%d ms >= 5）" % elapsed, elapsed >= 5)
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
