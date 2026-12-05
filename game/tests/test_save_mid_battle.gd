extends SceneTree
## 打着一半的仗：存档 -> 重新开局 -> 逐项对拍（这就是玩家点「继续战斗」走的同一条链）。
##
## 对拍内容：章节 / 回合数 / 每个单位的 HP·AP·倒地·阵亡·站位 / 波次进度 / 尸体数。
## 两条路径都测：
##   ① 内存快照经 BattleRequest 回到新场景；
##   ② 快照写进存档文件，新 SaveService 读回后再回到新场景（真正落盘的那条）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const SnapshotClass = preload("res://scripts/core/battle_snapshot.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")

var _checks: int = 0
var _failures: int = 0
var _test_dir: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_dir = "user://saves_midbattle_%d" % OS.get_process_id()
	print("=== 打一半存档 / 读档对拍 ===")

	# ---------- ① 打到一半 ----------
	var first = await _start_battle({})
	await _frames(6)
	for i: int in 3:
		first.story_runner.skip_chapter()
		await _frames(2)
	first._story_battle_start()
	await _frames(8)
	_check("进入第一波（%s）" % first.story_runner.current_chapter(),
		first.story_runner.current_chapter() == "wave_1")

	# 制造「打了一半」的痕迹：扣血、花 AP、走位、打死一个敌人
	var hero: UnitState = _first_player(first)
	hero.apply_direct_hp_loss(2)
	hero.set_ap(maxi(0, hero.get_ap() - 1))
	var hero_cell: Vector2i = first.grid.get_cell_of(hero.unit_id)
	var free_cell: Vector2i = _free_neighbour(first, hero_cell)
	if free_cell.x >= 0:
		first.grid.place_unit(hero.unit_id, free_cell)
		if first.pathfinder != null:
			first.pathfinder.sync_cells([hero_cell, free_cell])
	var victim: UnitState = _first_enemy(first)
	victim.force_death()
	await _frames(4)
	# 继续把这一局往前推：连结束若干个出手（含跨大回合），让存档不是「开局第一帧」
	for step: int in 10:
		first.session.end_turn()
		for push: int in 8:
			first.session.advance()
		await _frames(2)
	var round_at_save: int = first.session.round_number()
	_check("存档时已经打了不止一回合（ROUND %d）" % round_at_save, round_at_save >= 2)
	var before: Dictionary = _state_of(first)
	_check("快照前：有人掉血 / 有人在动（%s）" % str(before.get("hero", [])), not before.is_empty())
	_check("快照前：一具尸体（%d）" % int(before.get("corpses", 0)), int(before.get("corpses", 0)) >= 1)

	# ---------- ② 存档（内存 + 落盘） ----------
	var snapshot: Dictionary = SnapshotClass.capture(
		first.scenario, first.grid, first.wave_director, first.wave_spawner, "wave_1", first.session)
	_check("快照非空（单位 %d 个）" % (snapshot.get("units", []) as Array).size(),
		(snapshot.get("units", []) as Array).size() >= 3)
	first.queue_free()
	await _frames(3)

	var saver = SaveServiceClass.new()
	root.add_child(saver)
	await process_frame
	saver.boot(1, _test_dir)
	var party: Array[Dictionary] = []
	saver.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, party)
	saver.autosave_battle(snapshot)
	_check("存档里有可继续的战斗", saver.has_battle())

	# 模拟「关掉游戏再打开」：新的服务实例读同一个槽位
	var reloaded = SaveServiceClass.new()
	root.add_child(reloaded)
	await process_frame
	reloaded.boot(1, _test_dir)
	_check("重开后仍在战斗中（%s）" % str(reloaded.pending_battle().get("chapter", "")),
		reloaded.has_battle() and str(reloaded.pending_battle().get("chapter", "")) == "wave_1")
	var disk_snapshot: Dictionary = reloaded.pending_battle()
	_check("落盘快照与内存快照一致（%d 个单位）" % (disk_snapshot.get("units", []) as Array).size(),
		(disk_snapshot.get("units", []) as Array).size() == (snapshot.get("units", []) as Array).size())

	# ---------- ③ 读档，逐项对拍 ----------
	var second = await _start_battle(disk_snapshot)
	await _frames(10)
	var after: Dictionary = _state_of(second)
	_check("章节一致（%s vs %s）" % [str(after.get("chapter", "")), str(before.get("chapter", ""))],
		str(after.get("chapter", "")) == str(before.get("chapter", "")))
	_check("回合数一致（%s vs %s）" % [str(after.get("round", "")), str(before.get("round", ""))],
		int(after.get("round", -1)) == int(before.get("round", -2)))
	var diff: Array = _unit_diff(before.get("units", {}) as Dictionary, after.get("units", {}) as Dictionary)
	_check("单位状态逐项一致（HP/AP/倒地/阵亡/站位）差异：%s" % str(diff), diff.is_empty())
	_check("当前行动者一致（u%s vs u%s）" % [str(after.get("current_actor", "")), str(before.get("current_actor", ""))],
		int(after.get("current_actor", -1)) == int(before.get("current_actor", -2)))
	_check("波次进度一致（spawned %s vs %s）" % [
		str(after.get("waves", [])), str(before.get("waves", []))],
		str(after.get("waves", [])) == str(before.get("waves", [])))
	_check("尸体数一致（%d vs %d）" % [int(after.get("corpses", -1)), int(before.get("corpses", -2))],
		int(after.get("corpses", -1)) == int(before.get("corpses", -2)))
	second.queue_free()
	await _frames(2)

	# ---------- ④ 再测一局更深的：清掉第一波、刷出第二波，存档再读档 ----------
	var third = await _start_battle({})
	await _frames(6)
	for i2: int in 3:
		third.story_runner.skip_chapter()
		await _frames(2)
	third._story_battle_start()
	await _frames(8)
	# 杀光当前波 -> tick 刷下一波
	for unit: UnitState in third.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			unit.force_death()
	third.wave_spawner.tick(3)
	await _frames(10)
	var deeper_before: Dictionary = _state_of(third)
	var deeper_waves: Array = deeper_before.get("waves", []) as Array
	_check("第二局：已经刷出第二波（spawned %s）" % str(deeper_waves), deeper_waves.size() >= 2)
	var deeper_snapshot: Dictionary = SnapshotClass.capture(
		third.scenario, third.grid, third.wave_director, third.wave_spawner,
		str(deeper_before.get("chapter", "")), third.session)
	third.queue_free()
	await _frames(3)
	var deeper_saved: Dictionary = saver.autosave_battle(deeper_snapshot, true)
	_check("第二局：落盘成功（%s）" % str(deeper_saved.get("reason", "")), bool(deeper_saved.get("ok", false)))
	var deeper_reloaded = SaveServiceClass.new()
	root.add_child(deeper_reloaded)
	await process_frame
	deeper_reloaded.boot(1, _test_dir)
	var deeper_scene = await _start_battle(deeper_reloaded.pending_battle())
	await _frames(12)
	var deeper_after: Dictionary = _state_of(deeper_scene)
	_check("第二局：章节一致（%s vs %s）" % [str(deeper_after.get("chapter", "")), str(deeper_before.get("chapter", ""))],
		str(deeper_after.get("chapter", "")) == str(deeper_before.get("chapter", "")))
	var deeper_diff: Array = _unit_diff(deeper_before.get("units", {}) as Dictionary,
		deeper_after.get("units", {}) as Dictionary)
	_check("第二局：单位状态逐项一致，差异：%s" % str(deeper_diff), deeper_diff.is_empty())
	_check("第二局：尸体数一致（%d vs %d）" % [int(deeper_after.get("corpses", -1)), int(deeper_before.get("corpses", -2))],
		int(deeper_after.get("corpses", -1)) == int(deeper_before.get("corpses", -2)))
	_check("第二局：波次进度一致（%s vs %s）" % [str(deeper_after.get("waves", [])), str(deeper_before.get("waves", []))],
		str(deeper_after.get("waves", [])) == str(deeper_before.get("waves", [])))
	deeper_scene.queue_free()
	deeper_reloaded.queue_free()
	await _frames(2)

	# 清测试档（连目录一起收掉，别在玩家 user:// 里留垃圾）
	DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/slot_1.json" % _test_dir))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_test_dir))
	saver.queue_free()
	reloaded.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _start_battle(snapshot: Dictionary):
	BattleRequestClass.set_pending("fairy_village_01",
		"res://data/maps/fairy_village_01.json", [], snapshot)
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	root.add_child(scene)
	return scene


## 把「这一局打到哪了」压成一个可比较的字典
func _state_of(scene) -> Dictionary:
	var units: Dictionary = {}
	if scene.scenario != null and scene.grid != null:
		for unit: UnitState in scene.scenario.units:
			units[unit.unit_id] = {
				"hp": unit.get_hp(),
				"ap": unit.get_ap(),
				"downed": unit.is_downed(),
				"dead": unit.is_dead(),
				"cell": scene.grid.get_cell_of(unit.unit_id),
			}
	var waves: Array = []
	if scene.wave_director != null:
		for wave_id: Variant in scene.wave_director.spawned:
			waves.append(int(wave_id))
		waves.sort()
	return {
		"chapter": scene.story_runner.current_chapter() if scene.story_runner != null else "",
		"current_actor": scene.session.turn_manager.current_id() if scene.session != null else -1,
		"round": scene.session.round_number() if scene.session != null else -1,
		"units": units,
		"waves": waves,
		"corpses": scene.session.corpses.count() if scene.session != null else -1,
	}


## 只列出不一致的字段，失败信息才看得懂
func _unit_diff(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = before.keys()
	ids.sort()
	for unit_id: Variant in ids:
		var b: Dictionary = before[unit_id]
		var a: Dictionary = after.get(unit_id, {})
		for field: String in b.keys():
			if str(a.get(field, "<缺失>")) != str(b[field]):
				out.append("u%d.%s %s -> %s" % [int(unit_id), field, str(b[field]), str(a.get(field, "<缺失>"))])
	return out


func _first_player(scene) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and not unit.is_dead() and not unit.is_gone():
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
