extends SceneTree
## 贝特佳勒湖的**节奏契约**（用户 2026-12-13 定的口径）：
##   「阿廖莎的移动速度，要刚好在一点也不失误的情况下，走到愚人众士兵前对话，
##     再返回营救 9 个人（一般情况下可以达到救出 6 个人）」。
##
## 这条测试把那个「刚好」变成可复现的算式：
##   ① 速度就是 11（10 只能救 8，12 也一样是 9 但更松）；
##   ② 第④章从出生点走到士兵旁 42 格 = 2 个大回合（这段路也会推进倒计时）；
##   ③ 用**真实寻路**算出 80 名幸存者到撤离区的距离，按「先到期先救」排程，
##      完美操作的救出上限恰好是 9；
##   ④ 战斗开始前巡逻兵**不许动**（否则红格标的那个士兵走开，F 永远等不到人）。

const Pack = preload("res://scenes/battle/battle.tscn")
const LEVEL: String = "res://data/maps/betegale_lake_01.json"
## 第④章按 F 时站的位置：阿廖莎身边那名线列军的相邻格（2026-12-13 起他就在出生点下方 3 格）。
const ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 贝特佳勒湖节奏契约（SPEED / 救出上限 / 巡逻冻结）===")
	_test_speed_and_ceiling()
	await _test_patrol_gate()
	_quit()


func _test_speed_and_ceiling() -> void:
	var level: Dictionary = ConfigLoader.read_json(LEVEL)
	var speed: int = 0
	var spawn: Vector2i = Vector2i(-1, -1)
	for entry: Variant in (level.get("units", []) as Array):
		var unit: Dictionary = entry as Dictionary
		if str(unit.get("config", "")) != "alyosha":
			continue
		var override: Dictionary = unit.get("level1_override", {}) as Dictionary
		speed = int(override.get("SPEED", 0))
		spawn = Vector2i(int(unit["cell"][0]), int(unit["cell"][1]))
	_check("阿廖莎的速度是 8（实际 %d）" % speed, speed == 8)

	var map_data: MapData = MapData.from_json(LEVEL)
	var grid: GridState = MapLoader.load_grid(map_data)
	var pf: BattlePathfinder = BattlePathfinder.new()
	pf.setup(grid)
	# 第④章那名士兵（不巡逻的那个）→ 站到他旁边要走几格
	var escort: Vector2i = Vector2i(-1, -1)
	for entry: Variant in (level.get("units", []) as Array):
		var unit: Dictionary = entry as Dictionary
		if str(unit.get("config", "")) != "fatui_line_infantry":
			continue
		if (unit as Dictionary).has("patrol"):
			continue
		escort = Vector2i(int(unit["cell"][0]), int(unit["cell"][1]))
	var stand: Vector2i = Vector2i(-1, -1)
	var walk: int = 9999
	for adj: Vector2i in ORTHO:
		var candidate: Vector2i = escort + adj
		if pf.is_cell_solid(candidate):
			continue
		var steps: int = pf.steps_between(spawn, candidate)
		if steps >= 0 and steps < walk:
			walk = steps
			stand = candidate
	_check("阿廖莎身边就有士兵（%s），走过去 %d 格" % [str(escort), walk],
		escort.x >= 0 and walk <= 4 and stand.x >= 0)
	set_meta("start_cell", stand)
	print("")
	for candidate: int in [7, 8, 9]:
		var walk_rounds: int = maxi(1, int(ceil(float(walk) / (2.0 * float(candidate)))))
		var ceiling: int = _ceiling(level, pf, stand, candidate, walk_rounds)
		print("  SPEED %d → 路上 %d 回合，完美上限 %d 人" % [candidate, walk_rounds, ceiling])
		if candidate == 8:
			_check("SPEED=8 的完美上限恰好是 9 人", ceiling == 9)
		if candidate == 7:
			_check("SPEED=7 救不满 9（%d 人）—— 所以 8 是刚刚够" % ceiling, ceiling <= 8)
		if candidate == 9:
			_check("SPEED=9 仍然只是 9 人（再快就开始松）" % ceiling, ceiling <= 9)


## 用真实寻路 + Moore-Hodgson（"最多几件按时完成"的经典最优解）算出完美上限。
## 第一趟从士兵旁出发（不是从撤离区），所以对每个候选「第一趟」都试一次，取最好。
func _ceiling(level: Dictionary, pf: BattlePathfinder, start_cell: Vector2i,
		speed: int, walk_rounds: int) -> int:
	var exits: Array[Vector2i] = []
	for raw: Variant in (level.get("extraction", []) as Array):
		exits.append(Vector2i(int((raw as Array)[0]), int((raw as Array)[1])))
	var jobs: Array[Dictionary] = []
	for entry: Variant in (level.get("units", []) as Array):
		var unit: Dictionary = entry as Dictionary
		if str(unit.get("config", "")) != "fae_survivor":
			continue
		var cell: Vector2i = Vector2i(int(unit["cell"][0]), int(unit["cell"][1]))
		var best_stand: int = 9999
		var best_from_start: int = 9999
		for adj: Vector2i in ORTHO:
			var stand: Vector2i = cell + adj
			if pf.is_cell_solid(stand):
				continue
			var to_exit: int = _nearest_steps(pf, exits, stand)
			if to_exit < best_stand:
				best_stand = to_exit
				best_from_start = pf.steps_between(start_cell, stand)
		if best_stand >= 9999:
			continue
		jobs.append({
			"deadline": int(unit.get("dying_in", 0)),
			# 之后的每一趟都是「撤离区 → 他身边 → 撤离区」= 2×距离
			"p": maxi(1, int(ceil(2.0 * float(best_stand) / (2.0 * float(speed))))),
			# 第一趟从士兵旁出发
			"p_first": maxi(1, int(ceil(float(best_from_start + best_stand) / (2.0 * float(speed))))),
		})
	var best: int = 0
	for first_index: int in jobs.size():
		var head: Dictionary = jobs[first_index]
		var rounds: int = walk_rounds + int(head["p_first"])
		if rounds > int(head["deadline"]):
			continue
		var rest: Array[Dictionary] = []
		for index: int in jobs.size():
			if index == first_index:
				continue
			rest.append(jobs[index])
		rest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["deadline"]) < int(b["deadline"]))
		# Moore-Hodgson：按时限排序依次收下，超了就踢掉「最费时」的那一个
		var chosen: Array[Dictionary] = []
		var total: int = rounds
		for job: Dictionary in rest:
			chosen.append(job)
			total += int(job["p"])
			if total <= int(job["deadline"]):
				continue
			var worst: int = 0
			for index: int in chosen.size():
				if int(chosen[index]["p"]) > int(chosen[worst]["p"]):
					worst = index
			total -= int(chosen[worst]["p"])
			chosen.remove_at(worst)
		best = maxi(best, chosen.size() + 1)
	return best


func _nearest_steps(pf: BattlePathfinder, cells: Array[Vector2i], from_cell: Vector2i) -> int:
	var best: int = 9999
	for cell: Vector2i in cells:
		var steps: int = pf.steps_between(cell, from_cell)
		if steps >= 0 and steps < best:
			best = steps
	return best


## 战斗真正开始前，装饰性巡逻必须停在原地。
func _test_patrol_gate() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	root.add_child(battle)
	await _frames(12)
	var soldier: UnitState = null
	for unit: UnitState in battle.scenario.units:
		if str(unit.config_id) == "fatui_line_infantry":
			soldier = unit
			break
	_check("场上有巡逻线列军", soldier != null)
	if soldier == null or battle.session == null:
		battle.queue_free()
		return
	var before: Vector2i = battle.grid.get_cell_of(soldier.unit_id)
	_check("剧本关一开始就冻结了巡逻（patrol_enabled=%s）" % str(battle.session.patrol_enabled),
		not battle.session.patrol_enabled)
	# 剧情期间推 3 个大回合：巡逻兵不能动（红格标的就是他此时的位置）
	for i: int in 3:
		battle.session._start_new_round()
		await _frames(2)
	var during: Vector2i = battle.grid.get_cell_of(soldier.unit_id)
	_check("剧情期间巡逻兵原地不动（%s → %s）" % [str(before), str(during)], during == before)
	# 开战
	if battle.has_method("_story_battle_start"):
		battle._story_battle_start()
	await _frames(4)
	_check("开战放行巡逻（patrol_enabled=%s）" % str(battle.session.patrol_enabled),
		battle.session.patrol_enabled)
	for i: int in 2:
		battle.session._start_new_round()
		await _frames(2)
	_check("开战后巡逻兵开始走（%s → %s）" % [str(during),
		str(battle.grid.get_cell_of(soldier.unit_id))],
		battle.grid.get_cell_of(soldier.unit_id) != during)
	battle.queue_free()
	await _frames(1)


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


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)