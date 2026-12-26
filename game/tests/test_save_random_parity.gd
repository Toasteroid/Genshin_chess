extends SceneTree
## 存档对拍实验（用户口径 2026-12-06）：妖精村关卡，**随机进度**存档 -> 读档 -> 逐项对拍 ×20 次。
##
## 随机进度：进入关卡后随机做若干件事（扣血 / 花 AP / 走位 / 击杀 / 结束回合 / 推进若干步），
## 随机次数（0..10），每局用固定种子（可复现）。存档后丢掉场景，用**新的 SaveService 实例**
## 从磁盘读回（等价于关掉游戏再打开），再逐项比较「全套关卡状态」。
##
## 例外（用户批准）：对话中途存档允许回退到对话开始。本实验刻意只在不处于对话的稳定状态存档，
## 因此每次都要求**完全一致**；如果某一局正好卡在对话里，会先等它稳定再存（记到日志里）。
##
## 对拍内容：章节 / 大回合 / 当前行动者 / 行动轴 / 等待标记 / 每个单位 to_dict()（HP·AP·WILL·
## 护盾·Hediff·倒地倒计时·监视·CD·装备·被动…）+ 站位 / 尸体数 / 波次（已刷·登记）/ 靶子血量。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const SnapshotClass = preload("res://scripts/core/battle_snapshot.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")

const ITERATIONS: int = 20
const TEST_DIR_BASE: String = "user://saves_random_parity"

var _checks: int = 0
var _failures: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


## 分片（2026-12-27 提速）：run_all_tests 可通过环境变量 GMAT_SHARD=i/n 并行分片本套件，
## 每片只跑 index % n == i 的局；不设变量时与原来完全一致（n=1 全跑）。
func _shard_config() -> Dictionary:
	var raw: String = OS.get_environment("GMAT_SHARD")
	if raw.is_empty():
		return {"index": 0, "count": 1}
	var parts: PackedStringArray = raw.split("/")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return {"index": 0, "count": 1}
	var count: int = maxi(1, int(parts[1]))
	return {"index": clampi(int(parts[0]), 0, count - 1), "count": count}


func _run() -> void:
	var shard: Dictionary = _shard_config()
	var shard_index: int = int(shard["index"])
	var shard_count: int = int(shard["count"])
	print("=== 存档对拍 ×%d（妖精村 随机进度；分片 %d/%d） ===" % [ITERATIONS, shard_index + 1, shard_count])
	var dir: String = "%s_%d" % [TEST_DIR_BASE, OS.get_process_id()]
	var passes: int = 0
	var rounds: int = 0
	var report: Array[String] = []
	for index: int in ITERATIONS:
		if index % shard_count != shard_index:
			continue
		rounds += 1
		_rng.seed = 20261206 + index
		var diffs: Array[String] = await _one_round(index, dir)
		if diffs.is_empty():
			passes += 1
		else:
			report.append("第 %d 局：%s" % [index + 1, "; ".join(diffs)])
	_check("分片 %d/%d：%d 局全部逐项一致（%d/%d）" % [shard_index + 1, shard_count, rounds, passes, rounds], passes == rounds)
	if not report.is_empty():
		print("---- 不一致明细 ----")
		for line: String in report:
			print("  " + line)
	_cleanup_dir(dir)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 跑一局：随机推进 -> 存档 -> 重开读档 -> 对拍。返回差异列表（空 = 完全一致）。
func _one_round(index: int, dir: String) -> Array[String]:
	var scene = await _start_battle({})
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)
	await _random_progress(scene, index)
	# 对话中途不存档（用户批准的例外）：等到对话结束/章节稳定
	var settle: int = 0
	while _dialogue_busy(scene) and settle < 240:
		settle += 1
		await process_frame
	var before: Dictionary = _full_state(scene)
	var chapter: String = scene.story_runner.current_chapter() \
		if scene.story_runner != null else ""
	var snapshot: Dictionary = SnapshotClass.capture(
		scene.scenario, scene.grid, scene.wave_director, scene.wave_spawner, chapter, scene.session)
	if (snapshot.get("units", []) as Array).is_empty():
		return ["快照里没有单位（第 %d 局）" % (index + 1)]
	var slot: int = 1 + (index % 10)
	scene.queue_free()
	await _frames(3)
	# 落盘（新服务实例 = 真的关掉游戏）
	var saver = SaveServiceClass.new()
	root.add_child(saver)
	await process_frame
	saver.boot(slot, dir)
	saver.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, [])
	var saved: Dictionary = saver.autosave_battle(snapshot, true)
	if not bool(saved.get("ok", false)):
		saver.queue_free()
		return ["第 %d 局写档失败：%s" % [index + 1, str(saved.get("reason", ""))]]
	var reloaded = SaveServiceClass.new()
	root.add_child(reloaded)
	await process_frame
	reloaded.boot(slot, dir)
	var disk_snapshot: Dictionary = reloaded.pending_battle()
	if disk_snapshot.is_empty():
		saver.queue_free()
		reloaded.queue_free()
		return ["第 %d 局读档为空" % (index + 1)]
	var second = await _start_battle(disk_snapshot)
	await _frames(12)
	var after: Dictionary = _full_state(second)
	var diffs: Array[String] = _diff_state(before, after)
	# 额外：落盘快照与内存快照的段数一致（防止「写的时候丢一段」）
	for key: String in ["chapter", "units", "targets", "waves", "turn"]:
		if not snapshot.has(key) or not disk_snapshot.has(key):
			diffs.append("快照缺段 %s" % key)
	second.queue_free()
	saver.queue_free()
	reloaded.queue_free()
	await _frames(3)
	if diffs.is_empty():
		print("  [%02d] OK  ROUND=%s 单位=%d 尸体=%d 倒地=%d 波次=%s（已存槽 %d）" % [
			index + 1, str(before.get("round", -1)),
			(before.get("units", {}) as Dictionary).size(), int(before.get("corpses", 0)),
			_down_count(before), str(_wave_ids(before)), slot])
	else:
		print("  [%02d] FAIL %s" % [index + 1, "; ".join(diffs)])
	return diffs


## 随机推进：随机次数（0..10）的随机操作，尽量覆盖各种中间态。
func _random_progress(scene, index: int) -> void:
	# 先用**真实推进链**打若干手（玩家结束回合 -> AI 决策/开火/走位 -> 波次触发），
	# 让随机进度落在「真的打起来」的地方，而不是永远停在第一帧。
	for turn: int in _rng.randi_range(0, 3):
		if scene.session == null:
			break
		if scene.session.state() == BattleSession.State.BATTLE_OVER:
			break
		if not scene.driver.is_running():
			await scene._advance_until_player_turn()
		if scene.session.state() == BattleSession.State.BATTLE_OVER:
			break
		scene.session.end_turn()
	await _frames(4)
	var steps: int = _rng.randi_range(0, 12)
	for step: int in steps:
		var action: int = _rng.randi_range(0, 7)
		match action:
			0:
				var target: UnitState = _random_unit(scene)
				if target != null:
					target.apply_direct_hp_loss(_rng.randi_range(1, 4))
			1:
				var spender: UnitState = _random_unit(scene)
				if spender != null:
					spender.set_ap(maxi(0, spender.get_ap() - _rng.randi_range(1, 2)))
			2:
				_move_random_unit(scene)
			3:
				var victim: UnitState = _random_enemy(scene)
				if victim != null and _alive_enemies(scene) >= 2:
					victim.force_death()
			4:
				if scene.session.current_unit() != null:
					scene.session.end_turn()
			5:
				pass
			6:
				# 倒地：把某个我方打到 0 血，覆盖「倒地倒计时」这条状态
				var downed: UnitState = _random_player(scene)
				if downed != null and not downed.is_downed():
					downed.apply_direct_hp_loss(downed.get_hp() + 8)
			7:
				# 更深一层：清空当前波（留尸）并让刷怪器推进，覆盖「第二波在场」
				if _alive_enemies(scene) <= 2:
					for unit: UnitState in scene.scenario.units:
						if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
							unit.force_death()
					if scene.wave_spawner != null:
						scene.wave_spawner.tick(_rng.randi_range(1, 3))
		for advance: int in _rng.randi_range(0, 5):
			scene.session.advance()
		await _frames(2)
	# 收尾推进：让 AI 真的动起来（不然 20 局都停在开局第一帧）
	for tail: int in _rng.randi_range(1, 8):
		scene.session.advance()
	await _frames(6)


func _start_battle(snapshot: Dictionary):
	BattleRequestClass.set_pending("fairy_village_01",
		"res://data/maps/fairy_village_01.json", [], snapshot)
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	root.add_child(scene)
	return scene


## 「全套关卡状态」：读档后要求逐字一致的全部字段。
func _full_state(scene) -> Dictionary:
	var units: Dictionary = {}
	if scene.scenario != null and scene.grid != null:
		for unit: UnitState in scene.scenario.units:
			var cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
			if cell.x < 0 or cell.y < 0:
				continue
			units[unit.unit_id] = {
				"state": unit.to_dict(),
				"cell": [cell.x, cell.y],
			}
	var axis: Array = []
	var pending_wait: bool = false
	var current: int = -1
	var round_number: int = -1
	if scene.session != null and scene.session.turn_manager != null:
		axis = scene.session.turn_manager.action_axis()
		pending_wait = scene.session.turn_manager.is_pending_wait()
		current = scene.session.turn_manager.current_id()
		round_number = scene.session.round_number()
	return {
		"chapter": scene.story_runner.current_chapter() if scene.story_runner != null else "",
		"round": round_number,
		"current": current,
		"axis": axis,
		"pending_wait": pending_wait,
		"units": units,
		"corpses": scene.session.corpses.count() if scene.session != null else -1,
		"waves": {
			"director": scene.wave_director.to_snapshot() if scene.wave_director != null else {},
			"spawner": scene.wave_spawner.to_snapshot() if scene.wave_spawner != null else {},
		},
		"targets": scene.scenario.targets.to_snapshot() if scene.scenario != null \
			and scene.scenario.targets != null else {},
	}


## 逐字段比较，只报差异（失败信息才看得懂）。
func _diff_state(before: Dictionary, after: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: String in ["chapter", "round", "current", "axis", "pending_wait", "corpses", "waves", "targets"]:
		if _norm(before.get(key)) != _norm(after.get(key)):
			out.append("%s %s -> %s" % [key, _norm(before.get(key)).left(160), _norm(after.get(key)).left(160)])
	var before_units: Dictionary = before.get("units", {}) as Dictionary
	var after_units: Dictionary = after.get("units", {}) as Dictionary
	if str(_sorted_keys(before_units)) != str(_sorted_keys(after_units)):
		out.append("单位集合不一致 %s -> %s" % [str(_sorted_keys(before_units)), str(_sorted_keys(after_units))])
	for unit_id: Variant in _sorted_keys(before_units):
		var b: Dictionary = before_units[unit_id] as Dictionary
		var a: Dictionary = after_units.get(unit_id, {}) as Dictionary
		if a.is_empty():
			out.append("u%d 读档后不存在" % int(unit_id))
			continue
		if _norm(b.get("cell")) != _norm(a.get("cell")):
			out.append("u%d.cell %s -> %s" % [int(unit_id), _norm(b.get("cell")), _norm(a.get("cell"))])
		var b_state: Dictionary = b.get("state", {}) as Dictionary
		var a_state: Dictionary = a.get("state", {}) as Dictionary
		for field: String in b_state.keys():
			if _norm(b_state[field]) != _norm(a_state.get(field, "<缺失>")):
				out.append("u%d.%s BEFORE=%s AFTER=%s" % [int(unit_id), field,
					_norm(b_state[field]), _norm(a_state.get(field, "<缺失>"))])
	return out


## 规范化的比较串：字典按键名排序、StringName 归一成 String、Vector 归一成数组。
## 为什么要它：存档要过一遍 JSON，JSON 对象**不保留键序**，StringName 键会变 String 键。
## 直接 str(dict) 比会把「只是键序不同」误报成状态不一致。
## 日志用：这一局存了多少个倒地单位 / 已刷出哪几波
func _down_count(state: Dictionary) -> int:
	var count: int = 0
	for unit_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var entry: Dictionary = (state.get("units", {}) as Dictionary)[unit_id] as Dictionary
		var unit_state: Dictionary = entry.get("state", {}) as Dictionary
		if bool(unit_state.get("is_downed", false)):
			count += 1
	return count


func _wave_ids(state: Dictionary) -> Array:
	var waves: Dictionary = state.get("waves", {}) as Dictionary
	var director: Dictionary = waves.get("director", {}) as Dictionary
	var spawned: Variant = director.get("spawned", [])
	return spawned if spawned is Array else []


func _norm(value: Variant) -> String:
	return JSON.stringify(_canon(value))


func _canon(value: Variant) -> Variant:
	if value is Dictionary:
		var table: Dictionary = value as Dictionary
		var named: Dictionary = {}
		for raw_key: Variant in table.keys():
			named[str(raw_key)] = table[raw_key]
		var keys: Array = named.keys()
		keys.sort()
		var out: Dictionary = {}
		for key: String in keys:
			out[key] = _canon(named[key])
		return out
	if value is Array:
		var arr: Array = []
		for entry: Variant in (value as Array):
			arr.append(_canon(entry))
		return arr
	if value is Vector2i:
		return [value.x, value.y]
	if value is Vector2:
		return [value.x, value.y]
	if value is StringName:
		return String(value)
	if value is int or value is float or value is bool or value == null:
		return value
	return str(value)


func _sorted_keys(table: Dictionary) -> Array:
	var keys: Array = table.keys()
	keys.sort()
	return keys


func _dialogue_busy(scene) -> bool:
	if scene.story_view != null and scene.story_view.is_busy():
		return true
	if scene.story_runner != null and scene.story_runner.has_method("is_busy"):
		return bool(scene.story_runner.is_busy())
	return false


func _random_unit(scene) -> UnitState:
	var alive: Array = []
	for unit: UnitState in scene.scenario.units:
		if unit.is_active():
			alive.append(unit)
	if alive.is_empty():
		return null
	return alive[_rng.randi_range(0, alive.size() - 1)] as UnitState


func _random_player(scene) -> UnitState:
	var alive: Array = []
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			alive.append(unit)
	if alive.is_empty():
		return null
	return alive[_rng.randi_range(0, alive.size() - 1)] as UnitState


func _random_enemy(scene) -> UnitState:
	var alive: Array = []
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			alive.append(unit)
	if alive.is_empty():
		return null
	return alive[_rng.randi_range(0, alive.size() - 1)] as UnitState


func _alive_enemies(scene) -> int:
	var count: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			count += 1
	return count


func _move_random_unit(scene) -> void:
	var unit: UnitState = _random_unit(scene)
	if unit == null:
		return
	var cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
	var offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	offsets.shuffle()
	for offset: Vector2i in offsets:
		var target: Vector2i = cell + offset
		if not scene.grid.is_inside(target) or scene.grid.is_prop(target):
			continue
		if scene.grid.get_occupant(target) != -1 or not scene.grid.is_terrain_walkable(target):
			continue
		scene.grid.place_unit(unit.unit_id, target)
		if scene.pathfinder != null:
			scene.pathfinder.sync_cells([cell, target])
		if scene.unit_views != null:
			var view: UnitView = scene.unit_views.views.get(unit.unit_id, null)
			if view != null:
				view.snap_to(BoardInteraction.cell_center(target))
		return


func _cleanup_dir(dir: String) -> void:
	var absolute: String = ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for file_name: String in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute + "/" + file_name)
	DirAccess.remove_absolute(absolute)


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
