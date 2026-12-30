class_name BattleCinematicController
extends RefCounted
## 表现层：演出编排（从 BattleScene 拆出的模块 7）。
##
## 管四件事：
##   ① 演出施法 cinematic_cast：**走真实动作链**（ControlAction / SeaSuicideAction），
##      所以控制 Hediff、留尸、飘字、技能特效全部和玩家真放技能一致（AGENTS §12.4 单一战斗真相）；
##   ② 演出序列 _run_cinematic（交给 CinematicRunner，异步不阻塞）与中止 abort；
##   ③ 撤退区域（红色发光框线）+ 边缘指引，以及「有没有人站在这些格子上」的判定；
##   ④ 剧本跳过某波：把该波还活着的敌人撤场并标记清空。
##
## 依赖方向：ui/battle（表现）→ core/systems 公开 API。不改战斗规则。

var running: CinematicRunner = null

var _session: BattleSession = null
var _scenario: BattleScenario = null
var _grid: GridState = null
var _pathfinder: BattlePathfinder = null
var _balance: CombatBalance = null
var _driver: BattleDriver = null
var _hud: BattleHud = null
var _board_view: BattleBoardView = null
var _unit_views_dict: Dictionary = {}
var _unit_views: BattleUnitViews = null
var _story_host: BattleStoryHost = null
## CinematicRunner 需要一个宿主节点（场景自己；不要用 current_scene —— 测试里可能为空）
var _host: Node = null

## 场景侧动作（await 的推进 / 特效 / 解锁后的恢复）
var _play_events: Callable = Callable()
var _play_skill_effect: Callable = Callable()
var _on_abort: Callable = Callable()
var _refresh_turn_order_bar: Callable = Callable()
var _refresh_wave_hud: Callable = Callable()


func bind(session: BattleSession, scenario: BattleScenario, grid: GridState,
		pathfinder: BattlePathfinder, balance: CombatBalance, driver: BattleDriver,
		hud: BattleHud, board_view: BattleBoardView, unit_views: BattleUnitViews,
		unit_views_dict: Dictionary, story_host: BattleStoryHost) -> void:
	_session = session
	_scenario = scenario
	_grid = grid
	_pathfinder = pathfinder
	_balance = balance
	_driver = driver
	_hud = hud
	_board_view = board_view
	_unit_views = unit_views
	_unit_views_dict = unit_views_dict
	_story_host = story_host


func bind_host(host: Node) -> void:
	_host = host


func bind_callbacks(play_events: Callable, play_skill_effect: Callable, on_abort: Callable,
		refresh_turn_order_bar: Callable, refresh_wave_hud: Callable) -> void:
	_play_events = play_events
	_play_skill_effect = play_skill_effect
	_on_abort = on_abort
	_refresh_turn_order_bar = refresh_turn_order_bar
	_refresh_wave_hud = refresh_wave_hud


## 演出施法：不消耗玩家回合、不经过玩家输入，但走真实动作链（见文件头）。
func cast(unit_id: int, skill_id: StringName, target_ids: Array,
		effect_on: String = "caster") -> bool:
	if _scenario == null or _session == null:
		return false
	var actor: UnitState = _scenario.unit_by_id(unit_id)
	if actor == null or not actor.is_active():
		push_error("演出施法：单位不存在或已离场 u%d" % unit_id)
		return false
	var skill: CharacterSkill = null
	for raw: Variant in _scenario.character_skills_of(unit_id):
		var candidate: CharacterSkill = raw as CharacterSkill
		if candidate != null and candidate.id == skill_id:
			skill = candidate
			break
	if skill == null:
		push_error("演出施法：技能不存在 %s（u%d）" % [str(skill_id), unit_id])
		Reject.warn("演出", "技能不存在：%s" % str(skill_id), "")
		return false
	var targets: Array = []
	for raw_id: Variant in target_ids:
		var target: UnitState = _scenario.unit_by_id(int(raw_id))
		if target != null and not target.is_gone():
			targets.append(target)
	var action: BattleAction = null
	match str(skill.effect):
		"control":
			if targets.is_empty():
				push_error("演出施法：control 技能没有目标 %s" % str(skill_id))
				return false
			# Hediff 与概率/时长全部来自技能 JSON（唯一数据面，与 battle_skill_caster 同源）
			action = ControlAction.new(actor, targets, _balance, _session.rng,
				_skill_hediff(skill, "servant_hediff"), _skill_hediff(skill, "crown_hediff"),
				_session.event_sink(), null, skill.raw, _session.units)
		"sea_suicide":
			var suicide: SeaSuicideAction = SeaSuicideAction.new(
				actor, &"vodyanitsa_charm", "control_crown", _session.event_sink())
			suicide.units = _session.units
			action = suicide
		_:
			push_error("演出施法：暂不支持 effect=%s" % str(skill.effect))
			return false
	if action == null:
		return false
	# 导演口径：演出里的施法不受行动点限制（她本来就不在回合序里）。
	# 缺 AP 就补到够用 —— 不补的话 ControlAction 会以 no_ap 被拒，演出直接断。
	if actor.get_ap() <= 0:
		actor.set_ap(2)
	print("[演出施法] %s u%d targets=%s（效果 %s）" % [
		str(skill_id), unit_id, str(target_ids), str(skill.effect)])
	var is_control: bool = str(skill.effect) == "control"
	var attempts: int = 0
	while true:
		attempts += 1
		# effect_on：caster（默认，特效在施法者身上）/ targets（打在被施法者身上）/ both。
		# 心控这类「效果发生在目标身上」的技能必须让玩家在目标那里看见，否则镜头里什么都没有。
		if effect_on != "targets" and _play_skill_effect.is_valid():
			_play_skill_effect.call(str(skill_id), _grid.get_cell_of(unit_id), Vector2i.ZERO)
		if effect_on == "targets" or effect_on == "both":
			for raw: Variant in targets:
				var fx_unit: UnitState = raw as UnitState
				if fx_unit != null and fx_unit.is_active() and _play_skill_effect.is_valid():
					_play_skill_effect.call(str(skill_id), _grid.get_cell_of(fx_unit.unit_id),
						Vector2i.ZERO)
		# 正常路径：入队，由 driver 统一推进（和 AI/玩家同一条真相链）。
		# 有些时刻会话没有「正在行动的单位」（演出期间回合可能刚好断在这），
		# 这时直接执行同一个动作对象 —— 仍然是同一个 Action 实现，不另开战斗逻辑。
		if not _session.submit(action):
			push_warning("演出施法：%s 无法入队（没有活动回合），改为直接执行" % str(skill_id))
			action.step()
			_session.sync_deaths()
			if _play_events.is_valid():
				await _play_events.call()
			for frame: int in 2:
				await frame_wait()
		else:
			# 唯一合法的推进入口是 driver（A-43）：kick_and_wait 会把这手动作真正结算完
			if _driver != null:
				await _driver.kick_and_wait()
			# 死亡 -> 尸体 的同步在 advance() 的**下一轮**才发生；演出这里没有下一轮，
			# 不显式同步的话「与海为敌」自杀了却看不到尸体（真机 2026-12-05 实测）。
			_session.sync_deaths()
			for frame: int in 4:
				await frame_wait()
		print("[演出施法] %s 结算：rejected=%s" % [str(skill_id),
			action.rejected_reason if action.rejected_reason != "" else "ok"])
		if not action.rejected_reason.is_empty():
			push_error("演出施法：%s 被拒（%s）" % [str(skill_id), action.rejected_reason])
			Reject.warn("演出", "施法被拒：%s" % action.rejected_reason, str(skill_id))
			return false
		# 控制类技能按命中率结算（115% - WILL）。演出要「三名纵火者都被控制」的画面，
		# 所以没控住的就再唱一次（最多 3 次），否则后面的自杀会少死几个、画面崩掉。
		if not is_control:
			return true
		var uncontrolled: int = 0
		for raw: Variant in targets:
			var unit: UnitState = raw as UnitState
			if unit != null and unit.is_active() and not unit.is_controlled():
				uncontrolled += 1
		if uncontrolled == 0:
			return true
		if attempts >= 3:
			push_error("演出施法：%s 重试 %d 次仍有 %d 个目标未被控制" % [str(skill_id), attempts, uncontrolled])
			return false
		actor.set_ap(2)
		var retry_targets: Array = []
		for raw: Variant in targets:
			var unit2: UnitState = raw as UnitState
			if unit2 != null and unit2.is_active() and not unit2.is_controlled():
				retry_targets.append(unit2)
		if retry_targets.is_empty():
			return true
		action = ControlAction.new(actor, retry_targets, _balance, _session.rng,
			_skill_hediff(skill, "servant_hediff"), _skill_hediff(skill, "crown_hediff"),
			_session.event_sink(), null, skill.raw, _session.units)
	return true


## 技能 JSON 里点名的 Hediff（缺省 / 找不到返回 null，不静默猜）。
func _skill_hediff(skill: CharacterSkill, key: String) -> HediffDefinition:
	var hediff_id: String = str(skill.raw.get(key, ""))
	if hediff_id.is_empty():
		return null
	return _scenario.hediff_lookup.call(hediff_id) as HediffDefinition


## 一帧（可 await 的等待，避免模块直接抓 SceneTree）
func frame_wait() -> void:
	await Engine.get_main_loop().process_frame


## 演出：显示/收起撤退区域（红色发光框线），并在屏幕边缘给绿色三角指引。
func show_exit_region(cells: Array[Vector2i], on: bool = true) -> void:
	if _board_view == null:
		return
	if on:
		_board_view.set_exit_region(cells)
		if _story_host != null and _story_host.port != null and not cells.is_empty():
			_story_host.port.show_beacon(region_center(cells), true)
	else:
		_board_view.clear_exit_region()
		if _story_host != null and _story_host.port != null:
			_story_host.port.show_beacon(Vector2i(-1, -1), false)


func exit_region_cells() -> Array[Vector2i]:
	return _board_view.exit_region_cells() if _board_view != null else ([] as Array[Vector2i])


func region_center(cells: Array[Vector2i]) -> Vector2i:
	var total: Vector2i = Vector2i.ZERO
	for cell: Vector2i in cells:
		total += cell
	return Vector2i(total.x / cells.size(), total.y / cells.size())


## 演出：给定单位里，有没有人站在给定格子上（"走进框线之后"的判定）。
func any_unit_on_cells(unit_ids: Array, cells: Array) -> bool:
	if _scenario == null or _grid == null:
		return false
	var wanted: Dictionary = {}
	for raw: Variant in unit_ids:
		wanted[int(raw)] = true
	# 空列表 = "任意我方单位"（剧本不该硬编码动态分配的 unit_id）
	if wanted.is_empty():
		for unit: UnitState in _scenario.units:
			if unit.side == UnitState.Side.PLAYER and unit.is_active():
				wanted[unit.unit_id] = true
	var region: Dictionary = {}
	for raw: Variant in cells:
		if raw is Array and (raw as Array).size() == 2:
			region[Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))] = true
	for unit_id: Variant in wanted.keys():
		if region.has(_grid.get_cell_of(int(unit_id))):
			return true
	return false


## 剧本跳过某波：把该波还活着的敌人撤场（不留尸、不计击杀），再标记为已清空。
## 这样后续波（trigger=wave_cleared）仍会正常刷新 —— 跳过战斗章节不再是死结。
func force_wave_clear(wave_id: int, wave_spawner: WaveSpawner) -> void:
	if wave_spawner == null or _story_host == null or _story_host.port == null:
		push_error("BattleScene: 跳过波次缺少 wave_spawner / story_port（wave=%d）" % wave_id)
		return
	print("[跳过波次] wave=%d 撤场 id=%s" % [wave_id, str(wave_spawner.unit_ids_of(wave_id))])
	for raw: Variant in wave_spawner.unit_ids_of(wave_id):
		var unit: UnitState = _scenario.unit_by_id(int(raw)) if _scenario != null else null
		if unit == null or unit.is_dead() or unit.is_gone():
			continue
		_story_host.port.remove_unit(int(raw))
	wave_spawner.mark_cleared(wave_id)
	if _refresh_turn_order_bar.is_valid():
		_refresh_turn_order_bar.call()
	if _refresh_wave_hud.is_valid():
		_refresh_wave_hud.call()


## 演出编排：把剧本给的「原语序列」交给 CinematicRunner 顺序执行（异步，不阻塞主线程）。
## 完成标志 cine_<id>_done 由引擎自己写；剧本用 wait type=flag 等它。
func run(sequence_id: String, steps: Array) -> void:
	if _story_host == null or _story_host.port == null:
		push_error("BattleCinematicController: 没有剧本端口，无法执行演出 %s" % sequence_id)
		return
	var runner: CinematicRunner = CinematicRunner.new()
	runner.setup(_host, _grid, _scenario, _unit_views_dict,
		_pathfinder, _story_host.port, _story_host.adapter,
		Callable(_unit_views, "sync_positions"))
	running = runner
	await runner.run(sequence_id, steps)
	if running == runner:
		running = null


## 章节被跳过/重试：取消演出、解锁输入、收起撤退区域。
## 不做这三件事的话，玩家会卡在「演出中不能操作」——比演出没播完严重得多。
func abort() -> void:
	if running != null:
		running.cancel()
		running = null
	if _on_abort.is_valid():
		_on_abort.call()
