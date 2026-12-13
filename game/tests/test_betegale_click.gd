extends SceneTree
## 第二关（贝特佳勒湖）**实机像素点击验收**：完整玩一遍。
##   ① 章节①②③：点台词推进到「按下 F」目标出现；
##   ② 章节④：真实点击走到巡逻线列军旁 + 真实按键 F + 点台词；
##   ③ 章节⑤：抱起（点技能 → 点幸存者）→ 走进撤离区 → 计数 +1；
##   ④ 幸存者陆续倒下 → 全部解决 → 结算页（成绩 / 评价）；
##   ⑤ 点「继续」→ 章节⑥⑦⑧⑨ 点完到 level_clear。
## 全部走 FullFlowClickDriver 的真实点击/按键（不直接调 intents），
## 断言看玩家能感知的东西：HUD 文案、任务栏、结算页、撤离计数、章节。

const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BattleScenePack = preload("res://scenes/battle/battle.tscn")

var _checks: int = 0
var _failures: int = 0
var _battle: Node = null
var _driver = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第二关实机点击验收：贝特佳勒湖 ===")
	_battle = BattleScenePack.instantiate()
	_battle.level_id = "betegale_lake_01"
	# 表现时长不影响逻辑与输入链（AGENTS §9.5）；点击路径完全一样
	_battle.pacing_enabled = false
	_battle.enemy_aim_seconds = 0.0
	_battle.auto_advance = false
	# 结算页的「重玩/继续」在测试里不真的换场景
	_battle.result_navigation_enabled = false
	# 通关后 level_clear 会回选关；测试拦住它，只断言"请求去哪"
	_battle.level_exit_enabled = false
	root.add_child(_battle)
	await _frames(10)

	_check("战斗会话建起来了（%s）" % str(_battle.session != null), _battle.session != null)
	if _battle.session == null:
		_quit()
		return

	_driver = Driver.new()
	root.add_child(_driver)
	_driver.setup(_battle, {"actor_id": 1})
	_driver.running = true
	await _frames(2)

	var al = _battle.scenario.unit_by_id(1)
	_check("阿廖莎在场上（%s）" % str(al != null), al != null)
	if al == null:
		_quit()
		return
	_check("本关只有「抱起」一个技能（%d）" % _battle.scenario.character_skills_of(1).size(),
		_battle.scenario.character_skills_of(1).size() == 1)

	# 行动轴只该有阿廖莎一个人：幸存者（倒地）与巡逻兵都列进 script.idle_units，
	# 否则 80 个倒地单位会在左侧行动轴各占一个空格子（真机截图 2026-12-13 用户报障）。
	var axis: Array[int] = _battle.session.turn_manager.action_axis()
	_check("行动轴只有阿廖莎（axis=%s）" % str(axis), axis.size() == 1 and axis[0] == 1)
	# 左上角人物头像：关卡条目必须写存在的大头照（Alyosha-strike），否则是空框
	_check("当前单位的大头照存在（%s）" % _battle.scenario.avatar_of(1),
		_battle.scenario.avatar_of(1) == "Alyosha-strike"
			and FileAccess.file_exists("res://assets/ui/avatar/avatar_pic/Alyosha-strike.png"))

	await _phase_story_open()
	# 第④章：愚人众士兵旁要有**红色格子标记**（地图.md 口径），点 F 之后收掉
	# 红格标在「阿廖莎身边那名士兵」四周 4 格上（用户 2026-12-13 口径）
	var escort: UnitState = _nearest_soldier_to_alyosha()
	var escort_cell: Vector2i = _battle.grid.get_cell_of(escort.unit_id) if escort != null else Vector2i(-1, -1)
	var marked: Array[Vector2i] = _battle.exit_region_cells()
	var expected_mark: Array[Vector2i] = [
		escort_cell + Vector2i(1, 0), escort_cell + Vector2i(-1, 0),
		escort_cell + Vector2i(0, 1), escort_cell + Vector2i(0, -1),
	]
	var all_marked: bool = escort != null and marked.size() == 4
	for cell: Vector2i in expected_mark:
		if not marked.has(cell):
			all_marked = false
	_check("第④章红格标在他四周 4 格（%s / 士兵 %s）" % [str(marked), str(escort_cell)], all_marked)
	_check("阿廖莎就在士兵旁边（不走远路）",
		escort != null and _chebyshev(_battle.grid.get_cell_of(1), escort_cell) <= 4)
	await _phase_interact()
	await _battle_started()
	await _phase_rescue()
	await _phase_settle()
	await _phase_epilogue()
	_quit()


## ① 章节①②③：一直点台词，直到「按下 F」目标出现
func _phase_story_open() -> void:
	var ok: bool = await _driver._wait_condition({
		"condition": "objective_contains", "contains": "按下 F",
		"advance_dialogue": true, "timeout": 60.0,
	})
	_check("①②③章点完后出现「按下 F」目标（%s）" % _objective(), ok)


## ② 章节④：走到士兵旁 + 按 F + 点台词
func _phase_interact() -> void:
	var soldier: UnitState = _nearest_soldier_to_alyosha()
	_check("场上有巡逻线列军（%s）" % str(soldier != null), soldier != null)
	if soldier == null:
		return
	var stand: Vector2i = _free_next_to(_battle.grid.get_cell_of(soldier.unit_id))
	_check("士兵旁边有空地（%s）" % str(stand), stand.x >= 0)
	if stand.x < 0:
		return
	await _wait_player_turn()
	# 先选中阿廖莎（真实点击他的格子）
	var picked: bool = await _driver._select_actor(1)
	_check("点到了阿廖莎（%s）" % str(picked), picked)
	# SPEED=11 时一次只走得到 22 格（出生点离士兵 42 格）→ 分大回合走过去
	var walked: bool = await _walk_to(stand)
	_check("走到士兵旁（%s）" % str(_battle.grid.get_cell_of(1)), walked)
	await _driver._press_key(KEY_F)
	await _frames(4)
	var advanced: bool = await _driver._advance_dialogue(20)
	_check("F 交互后士兵台词播完（%s）" % str(advanced), advanced)
	var chapter: String = _chapter()
	_check("已经离开第④章（%s）" % chapter, chapter != "betegale_4_soldier")


## ③ 等第⑤章（battle_start）
func _battle_started() -> void:
	var ok: bool = await _driver._wait_condition({
		"condition": "chapter", "chapter": "betegale_5_rescue",
		"advance_dialogue": true, "timeout": 40.0,
	})
	_check("进入第⑤章：营救（%s）" % _chapter(), ok)
	# 红色格子收掉后，撤离区必须在开战时重新点亮（同一块渲染通道，不能一起被清掉）
	_check("开战后撤离区重新点亮（%d 格）" % _battle.exit_region_cells().size(),
		_battle.exit_region_cells().size() == _battle.extraction_cells.size()
			and _battle.extraction_cells.size() == 49)
	await _wait_player_turn()
	_check("营救阶段轮到我方（u%s）" % str(_battle.session.current_unit().unit_id
		if _battle.session.current_unit() != null else "-"), _battle.session.current_unit() != null)


## ④ 抱起 → 撤离（全部真实点击；一趟大概跨 2 个大回合）
func _phase_rescue() -> void:
	# 这一轮验收测的是交互链路（点得到 / 抱得起 / 走得进撤离区 / 结算页），**不是数值平衡**
	# （平衡由 test_betegale_pace 守）。所以先把倒计时放宽，否则慢速下幸存者会半路死光，
	# 让"点击验收"变成"平衡验收"，一调 SPEED 就红一片。
	for unit: UnitState in _battle.session.units:
		if unit.is_survivor() and not unit.is_gone() and not unit.is_retreating():
			unit.set_survivor_turns_left(24)
	var rescued: int = 0
	for trip: int in 8:
		if rescued >= 3 or _battle.session.is_over():
			break
		await _wait_player_turn()
		if _battle.session.current_unit() == null:
			break
		await _driver._select_actor(1)
		var target: UnitState = _nearest_survivor()
		if target == null:
			break
		var survivor_cell: Vector2i = _battle.grid.get_cell_of(target.unit_id)
		var stand: Vector2i = _free_orth_next_to(survivor_cell)
		if stand.x < 0:
			await _end_turn()
			continue
		var approached: bool = await _walk_to(stand)
		if not approached:
			await _end_turn()
			continue
		var before: int = _battle.session.rescued_count()
		var sk: bool = await _driver._click_skill_button("alyosha_carry")
		_check("第 %d 趟：点得到「抱起」技能（%s）" % [trip + 1, str(sk)], sk)
		await _driver._click_world(survivor_cell)
		await _frames(6)
		var carrying: int = _battle.scenario.unit_by_id(1).carrying_id()
		_check("第 %d 趟：抱起来了（carrying=%d）" % [trip + 1, carrying], carrying == target.unit_id)
		if carrying != target.unit_id:
			await _end_turn()
			continue
		var arrived: bool = await _walk_to_exit()
		_check("第 %d 趟：走进撤离区（%s）" % [trip + 1, str(arrived)], arrived)
		await _frames(6)
		_check("第 %d 趟：撤离计数 %d -> %d" % [trip + 1, before, _battle.session.rescued_count()],
			_battle.session.rescued_count() == before + 1)
		_check("第 %d 趟：怀里清空" % (trip + 1), _battle.scenario.unit_by_id(1).carrying_id() < 0)
		if _battle.session.rescued_count() > before:
			rescued += 1
		await _end_turn()
	var objective: String = _objective()
	_check("任务栏显示已救数量（%s）" % objective.replace("\n", " / "), objective.contains("已救出 "))


## 抱着人走到撤离区：一次移动最多 2×SPEED 格（72），所以要一段一段走（每段真实点击）
## 沿**真实路径**取第 step 格（保证实际步数 ≤ 上限；直线取点会绕过湖岸导致超预算被拒）。
func _step_along_path(from: Vector2i, target: Vector2i, limit: int) -> Vector2i:
	var path: Array[Vector2i] = _battle.pathfinder.find_path(from, target)
	if path.is_empty():
		return from
	var index: int = mini(limit, path.size()) - 1
	if index < 0:
		return from
	return path[index]


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 离阿廖莎最近的那名线列军（第④章要交互、红格标的那个）。
func _nearest_soldier_to_alyosha() -> UnitState:
	var alyosha_cell: Vector2i = _battle.grid.get_cell_of(1)
	var best: UnitState = null
	var best_distance: int = 99999
	for unit: UnitState in _battle.scenario.units:
		if str(unit.config_id) != "fatui_line_infantry" or unit.is_gone():
			continue
		var distance: int = _chebyshev(alyosha_cell, _battle.grid.get_cell_of(unit.unit_id))
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


## 单次移动上限：2×SPEED（冲刺），留 2 格余量避免边界上判「不可执行」。
func _move_limit() -> int:
	var unit: UnitState = _battle.scenario.unit_by_id(1) if _battle.scenario != null else null
	var speed: int = unit.attributes.get_final_int(AttributeSet.SPEED) if unit != null else 6
	return maxi(2, speed * 2 - 2)


## 分大回合一段段走到目标（真实点击；每段 ≤ 单次移动上限）。
## 为什么不能一口气走：SPEED=11 时最多走 22 格，跨 80 格的撤离区必须分段。
func _walk_to(target: Vector2i, max_rounds: int = 12) -> bool:
	for round_index: int in max_rounds:
		if _battle.session.is_over():
			return false
		if _battle.grid.get_cell_of(1) == target:
			return true
		await _driver._select_actor(1)
		# 一个回合 2 AP：最多走两段；走不动（没 AP / 卡住）就结束回合再继续
		var moved: bool = false
		for leg: int in 2:
			var from: Vector2i = _battle.grid.get_cell_of(1)
			if from == target:
				return true
			var step_cell: Vector2i = _step_along_path(from, target, _move_limit())
			if step_cell == from:
				break
			# 先把镜头挪到目标附近：真实点击用的是屏幕坐标，目标在屏幕外就点不到
			# （玩家也是先拖镜头再点——这里只是省掉拖拽本身）
			_battle.camera_controller.focus_on(step_cell)
			await _frames(3)
			var ok: bool = await _driver._move_to(step_cell, 40.0)
			await _frames(4)
			if _battle.grid.get_cell_of(1) != from:
				moved = true
			if _battle.grid.get_cell_of(1) == target:
				return true
			var actor: UnitState = _battle.scenario.unit_by_id(1)
			if not ok or actor == null or actor.get_ap() <= 0:
				break
		if not moved:
			return false
		await _end_turn()
		await _wait_player_turn()
	return _battle.grid.get_cell_of(1) == target


func _walk_to_exit() -> bool:
	# 只要人站进撤离格，撤离就发生了（判定在 core/extraction_zone.gd）
	if ExtractionZone.contains(_battle.extraction_cells, _battle.grid.get_cell_of(1)):
		return true
	var target: Vector2i = _battle.extraction_cells[_battle.extraction_cells.size() / 2]
	var reached: bool = await _walk_to(target, 12)
	if reached:
		return true
	return ExtractionZone.contains(_battle.extraction_cells, _battle.grid.get_cell_of(1))


## 朝目标走一大段：直线上最远的可站格（不超过 max_step 格）
func _intermediate_cell(from: Vector2i, to: Vector2i, max_step: int) -> Vector2i:
	var delta: Vector2i = to - from
	for step: int in range(max_step, 0, -1):
		var cell: Vector2i = from + Vector2i(clampi(delta.x, -step, step), clampi(delta.y, -step, step))
		if cell == from:
			continue
		if _standable(cell):
			return cell
	return from


func _standable(cell: Vector2i) -> bool:
	return _battle.grid.is_inside(cell) and _battle.grid.get_occupant(cell) == -1 \
		and _battle.grid.is_terrain_walkable(cell) and not _battle.grid.is_door(cell)


## 幸存者**正交**相邻的空格（抱起只认正上/下/左/右）
func _free_orth_next_to(center: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cell: Vector2i = center + offset
		if _standable(cell):
			return cell
	return Vector2i(-1, -1)


## ⑤ 幸存者陆续倒下 → 全部解决 → 结算页
func _phase_settle() -> void:
	# 剩下的幸存者：把倒计时压到 1（同一条计时机制，只是把「还要等几回合」缩短，
	# 否则要空推 8~16 个回合 —— 那不是点击验收要测的东西）
	var others: int = 0
	for unit: UnitState in _battle.session.units:
		if unit.is_survivor() and not unit.is_gone() and not unit.is_retreating():
			unit.set_survivor_turns_left(1)
			others += 1
	# SPEED=11 之后走一趟要花好几个大回合，跑到这里时「还在倒计时」的人可能已经是 0 ——
	# 所以断言的是**账目自洽**：已救出的 + 还没解决的 ≤ 80，且已救 ≥ 3。
	var rescued_now: int = SurvivorTimer.rescued(_battle.session.units)
	_check("幸存者账目自洽（已救 %d + 未解决 %d ≤ 80）" % [rescued_now, others],
		rescued_now >= 3 and rescued_now + others <= 80)
	# 推两个大回合（点结束回合按钮，不直接调意图）
	for i: int in 2:
		await _wait_player_turn()
		await _end_turn()
	await _frames(10)
	_check("幸存者全部解决（remaining=%d）" % SurvivorTimer.remaining(_battle.session.units),
		SurvivorTimer.remaining(_battle.session.units) == 0)
	# 结束标签统一成 victory / defeat（HUD、存档、横幅共用一套）；营救是否达标看档位
	_check("战斗已结束（over=%s）" % _battle.session.over_text(),
		_battle.session.is_over() and _battle.session.over_text() == "victory")
	_check("结算页弹出来了", _battle.result_layer != null and _battle.result_layer.shown)
	if _battle.result_layer == null:
		return
	var texts: Dictionary = _battle.result_layer.texts()
	_check("结算页写了成绩（%s）" % str(texts["score"]), str(texts["score"]).contains("救出 3"))
	_check("结算页写了评价（%s）" % str(texts["tier"]), str(texts["tier"]).contains("通关"))
	_check("通关档给了「继续」", bool(texts["continue_visible"]))
	# 点「继续」（真实点击结算页按钮）
	await _driver._click_control(_battle.result_layer.continue_button)
	await _frames(8)
	_check("「继续」把剧本推进了（chapter=%s）" % _chapter(), _chapter() != "betegale_5_rescue")


## ⑥ 章节⑥⑦⑧⑨：点完到 level_clear
func _phase_epilogue() -> void:
	var ok: bool = false
	for i: int in 8:
		await _driver._advance_dialogue(200)
		if _battle.story_runner != null and _battle.story_runner.finished_once:
			ok = true
			break
		await _frames(4)
	_check("战后 4 章点到结局（finished=%s）" % str(ok), ok)
	_check("第⑨章已经播完（chapter=%s）" % _chapter(), _chapter() != "betegale_6_carry_dead")
	# 用户报障 2026-12-13：显示「——完——」后无法结算退出。
	# 现在 level_clear 必须记战役进度 + 请求回选关（真正的切场景被 level_exit_enabled 拦住）。
	_check("通关写进了战役进度（%s）" % str(_battle.level_cleared_recorded),
		_battle.level_cleared_recorded)
	_check("通关后请求回选关（%s）" % _battle.last_level_exit,
		_battle.last_level_exit == "res://scenes/ui/level_select.tscn")
	# 用户报障「回去不显示已通关」的根因：写盘的那一份和选关读的那一份不是同一个对象。
	# 现在必须写进 /root/Save 持有的 progress —— 这才是选关页读的。
	var save_service: Node = root.get_node_or_null("Save")
	var live_progress = save_service.progress if save_service != null else null
	_check("选关读的那份进度里已经记着通关（%s）" % str(live_progress != null),
		live_progress != null and live_progress.is_cleared("betegale_lake_01"))


# ---------------------------------------------------------------- 工具

func _wait_player_turn() -> void:
	# 生产里 auto_advance=true 会自己推进；测试关掉它以保证确定性，
	# 所以这里显式走同一个入口（不绕过回合流程）。
	await _battle._advance_until_player_turn()
	for i: int in 40:
		var current: UnitState = _battle.session.current_unit()
		if current != null and current.side == UnitState.Side.PLAYER and not _battle.session.is_over():
			await _frames(2)
			return
		if _battle.session.is_over():
			return
		await _frames(2)
	await _frames(2)


## 点「结束回合」按钮（真实点击），然后把回合推进到下一个我方
func _end_turn() -> void:
	if _battle.session.is_over():
		return
	await _driver._click_skill_button("end_turn")
	await _frames(6)
	for i: int in 60:
		var current: UnitState = _battle.session.current_unit()
		if _battle.session.is_over():
			return
		if current != null and current.side == UnitState.Side.PLAYER:
			await _frames(2)
			return
		await _frames(2)


func _chapter() -> String:
	if _battle.story_runner == null:
		return ""
	return str(_battle.story_runner.current_chapter())


func _objective() -> String:
	if _battle.story_view == null:
		return ""
	return str(_battle.story_view.objective_text())


func _first_by_config(config_id: String) -> UnitState:
	for unit: UnitState in _battle.scenario.units:
		if str(unit.config_id) == config_id and not unit.is_gone():
			return unit
	return null


## 离阿廖莎最近的、还活着的幸存者（走过去再抱）
func _nearest_survivor() -> UnitState:
	var carrier_cell: Vector2i = _battle.grid.get_cell_of(1)
	var best: UnitState = null
	var best_distance: int = 9999
	for unit: UnitState in _battle.scenario.units:
		if not unit.is_survivor() or unit.is_gone() or unit.is_retreating() or unit.is_carried():
			continue
		var cell: Vector2i = _battle.grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var distance: int = maxi(absi(cell.x - carrier_cell.x), absi(cell.y - carrier_cell.y))
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


func _free_next_to(center: Vector2i) -> Vector2i:
	for radius: int in range(1, 3):
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var cell: Vector2i = center + offset * radius
			if _battle.grid.is_inside(cell) and _battle.grid.get_occupant(cell) == -1 \
					and _battle.grid.is_terrain_walkable(cell) and not _battle.grid.is_door(cell):
				return cell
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


func _quit() -> void:
	if _driver != null:
		_driver.queue_free()
	if _battle != null:
		_battle.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
