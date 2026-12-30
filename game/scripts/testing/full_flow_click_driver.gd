class_name FullFlowClickDriver
extends CanvasLayer
## 可复用的真实 UI 点击驱动（只用于测试/演示，不进入生产入口）。
## - 真实运行游戏，不使用 headless；
## - 通过真实 InputEventMouseButton / InputEventKey 驱动 UI；
## - 每一步在屏幕上显示：动作、状态、失败原因、Reject 日志。
## - 流程用 JSON 描述（地图/单位通过 id/格坐标绑定），不写死某张地图的战斗规则。

signal finished(ok: bool)

const CoordP3 = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const LAYER: int = 200

var battle: Node = null
## 威胁图缓存（按大回合）：与敌方 AI 用同一份算法，避免「玩家侧 AI 没吃危险图」
var _danger: AiDangerMap = null
var _danger_round: int = -1
## 路线距离场缓存（按大回合）：和敌人 AI 用同一套口径
var _field: AiPathField = null
var _field_round: int = -1
var flow: Dictionary = {}
var steps: Array = []
var index: int = 0
var running: bool = false
var failed: bool = false

var _panel: PanelContainer = null
var _title: Label = null
var _status: Label = null
var _log_view: RichTextLabel = null
var _logs: Array[String] = []
var _last_step: String = ""


func setup(p_battle: Node, p_flow: Dictionary) -> void:
	battle = p_battle
	flow = p_flow
	steps = (p_flow.get("steps", []) as Array).duplicate(true)
	_build_overlay()


func start() -> void:
	if running:
		return
	running = true
	index = 0
	_run.call_deferred()


func _run() -> void:
	_log("START flow=%s" % str(flow.get("id", "unnamed")))
	while running and index < steps.size():
		var step: Dictionary = steps[index]
		_set_status("步骤 %d/%d：%s" % [index + 1, steps.size(), _describe(step)], false)
		await _frames(2)
		var ok: bool = await _execute(step)
		if not ok:
			_fail("步骤 %d 失败：%s" % [index + 1, _describe(step)])
			return
		index += 1
	if running:
		_set_status("完成：已到达流程终点", false)
		_log("PASS flow=%s steps=%d" % [str(flow.get("id", "")), steps.size()])
		running = false
		finished.emit(true)


func _execute(step: Dictionary) -> bool:
	match str(step.get("action", "")):
		"wait":
			await _seconds(float(step.get("seconds", 0.5)))
			return true
		"wait_for":
			return await _wait_condition(step)
		"wait_objective":
			return await _wait_condition({"condition": "objective_contains",
				"contains": step.get("contains", ""), "timeout": step.get("timeout", 20.0),
				"advance_dialogue": true})
		"advance_dialogue":
			return await _advance_dialogue(int(step.get("limit", 80)))
		"click_story":
			await _click_story()
			return true
		"click_cell":
			var cell: Vector2i = _cell(step.get("cell", []))
			if cell == BoardInteraction.OUT_OF_BOUNDS:
				return false
			await _click_world(cell)
			await _frames(2)
			return true
		"move_to":
			return await _move_to(_cell(step.get("cell", [])), float(step.get("timeout", 20.0)))
		"click_actor":
			return await _select_actor(int(step.get("unit", flow.get("actor_id", 1))))
		"click_skill":
			return await _click_skill_step(step)
		"follow_unit":
			return await _follow_unit(step)
		"combat_bot":
			return await _combat_bot(step)
		"story_advance":
			return await _story_advance(step)
		"walk_to":
			return await _walk_to(step)
		"reload_once":
			return await _reload_once(step)
		"click_nearest_target":
			return await _click_nearest_target_step()
		"press_key":
			var key: int = _keycode(str(step.get("key", "F")))
			await _press_key(key)
			return true
		"assert":
			var ok_assert: bool = _check_condition(step)
			if not ok_assert:
				_log("断言失败：%s" % _describe(step))
			return ok_assert
		_:
			_log("未知动作：%s" % str(step.get("action", "")))
			return false


## 可见战斗点击：玩家侧用 v2 战术 AI 决策，再翻译成**真实像素点击**。
## 纪律（AGENTS §11）：每次点击后必须验证「状态真的变了」，否则立刻失败并打印 Reject，
## 绝不允许「点了没反应 → 下一轮再点同一个」这种静默轮转。
func _combat_bot(step: Dictionary) -> bool:
	var target_round: int = int(step.get("rounds", 10))
	var start_round: int = battle.session.round_number()
	var until: int = Time.get_ticks_msec() + int(float(step.get("timeout", 300.0)) * 1000.0)
	# 测试专用减伤（默认关闭）：开启后我方多一层 ARMOR，用于把战斗拉到足够多回合观察 AI。
	var test_armor: float = float(step.get("armor", 0.0))
	var actions: int = 0
	var last_signature: String = ""
	var repeats: int = 0
	while running and Time.get_ticks_msec() < until:
		if battle.session == null:
			_log("combat_bot FAIL 会话不存在")
			return false
		if battle.session.is_over():
			_log("combat_bot DONE over=%s round=%d actions=%d" % [
				battle.session.over_text(), battle.session.round_number(), actions])
			return true
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			continue
		if battle.story_view != null:
			var done: Button = battle.story_view.objective_done_button()
			if done != null and done.visible:
				await _click_control(done)
				await _frames(2)
				continue
		if _combat_bot_until_reached(step):
			_log("combat_bot PASS(until=%s) round=%d actions=%d" % [
				str(step.get("until", "")), battle.session.round_number(), actions])
			return true
		if actions > 0 and battle.session.round_number() >= start_round + target_round:
			_log("combat_bot PASS round=%d start=%d actions=%d" % [
				battle.session.round_number(), start_round, actions])
			return true
		if battle.driver != null and battle.driver.is_running():
			await _frames(2)
			continue
		var actor: UnitState = battle.session.current_unit()
		if actor == null or actor.side != UnitState.Side.PLAYER:
			await _frames(2)
			continue
		# 界面就绪：表现层把上一个行动播完、并重新选中当前单位之后才点。
		# 少了这一步，点击会落在「selection 已被清空」的空窗期 → ClickRouter 判 CLEAR，
		# 表现为「点了没反应」（真机 2026-12-05 实测：开门后那一步移动就是这么丢的）。
		if not await _wait_ready(actor.unit_id):
			_log("combat_bot FAIL 界面未就绪（u%d 未被选中 / 表现层未停稳）" % actor.unit_id)
			_dump_rejects()
			return false
		if test_armor > 0.0 and not actor.attributes.has_modifier("test:armor"):
			actor.attributes.set_modifier("test:armor", {AttributeSet.ARMOR: test_armor}, {}, {})
		actions += 1
		if actions > int(step.get("max_actions", 200)):
			_log("combat_bot FAIL 动作数超过上限 %d" % actions)
			return false
		var decision: AiDecision = _player_decision(actor)
		# 防死循环：同一单位的同一决策连续出现 3 次 = 点击没生效或规划退化
		# 指纹带大回合号：跨回合重复「监视/结束回合」是正常打法，只有**同一回合内**
		# 反复拿到同一个决策才说明点击没生效（防死循环，不误杀）。
		var fingerprint: String = "%d:r%d:%s:%s:%d" % [actor.unit_id,
			battle.session.round_number(), AiDecision.kind_name(decision.kind),
			str(decision.dest_cell), decision.target_unit_id]
		if fingerprint == last_signature:
			repeats += 1
			if repeats >= 3:
				_log("combat_bot FAIL 同一决策重复 %d 次（%s）" % [repeats, decision.label()])
				_dump_rejects()
				return false
		else:
			repeats = 0
			last_signature = fingerprint
		var before: String = _state_signature()
		var performed: bool = false
		var after: String = before
		# 点击重试：接口/动画边界上偶尔会有一次点击被吞（真机实测），
		# 真人也会再点一次。最多 3 次，仍然没变化就判失败并保留现场。
		for attempt: int in 3:
			performed = await _perform(actor, decision)
			if not performed:
				# 世界已经变了（落点被占 / 玩家侧 MoveRange 过期 / 决策是在旧状态上算的）：
				# 像玩家那样重新规划再点一次（vol5 全流程 round 106：决策后 (80,38) 被占 → 点不出来）
				_log("  第 %d 次决策翻译不了（重新规划）：%s" % [attempt + 1, decision.label()])
				decision = _player_decision(actor)
				var gsl: Array = TacticalPosition.gather(actor, _actor_cell(actor.unit_id), battle.pathfinder, battle.grid, int(actor.attributes.get_final(AttributeSet.SPEED)))
				var hd: bool = false
				for gg in gsl:
					if gg.cell == decision.dest_cell:
						hd = true
				_log("    replan: decision=%s reason=%s gather_has_dest=%s slots=%d" % [decision.label(), decision.reason, str(hd), gsl.size()])
				await _frames(2)
				continue
			await _wait_settled()
			after = _state_signature()
			if after != before:
				break
			_log("  第 %d 次点击未生效，重试：%s" % [attempt + 1, decision.label()])
			# 重新规划：旧计划里的落点可能已经不在当前 MoveRange（世界变了）
			decision = _player_decision(actor)
			await _frames(4)
		if not performed:
			_log("combat_bot FAIL 无法把决策翻译成点击：%s" % decision.label())
			_dump_rejects()
			return false
		if after == before and battle.session.is_over():
			# 点击期间战斗被剧情收尾（vol5 决战：回合等待到点 → 剧本 enemies_leave → victory）：
			# 这不是「点了没反应」，循环顶部下一拍会按 DONE 正常收束。
			_log("combat_bot DONE over=%s round=%d actions=%d（点击期间战斗结束：%s）" % [
				battle.session.over_text(), battle.session.round_number(), actions, decision.label()])
			return true
		if after == before and decision.kind != AiDecision.Kind.END_TURN:
			_log("combat_bot FAIL 点击没有产生状态变化：%s（HUD：%s）" % [
				decision.label(), battle.hud_label.text.split("\n")[0] if battle.hud_label != null else "-"])
			_diagnose(decision)
			_dump_rejects()
			return false
		_log("combat_bot u%d %s round=%d" % [
			actor.unit_id, decision.label(), battle.session.round_number()])
	_log("combat_bot TIMEOUT round=%d actions=%d" % [
		battle.session.round_number() if battle.session != null else -1, actions])
	return false


## 玩家侧决策：直接用 v2 战术 AI（与敌人同一套），不做任何假敌人。
func _player_decision(actor: UnitState) -> AiDecision:
	# 用户 2026-12-31：第 1..5 波改成 region_entered（走进刷怪区才刷）。
	# 场上没有可打敌人、且还有属于本单位的 region_entered 波次没刷时，
	# 像玩家一样朝「最近的触发带」走过去（真实点击 MOVE），否则只会空转结束回合 → stalemate。
	var advance: AiDecision = _region_advance_decision(actor)
	if advance != null:
		return advance
	var targets: Array = []
	var allies: Array = []
	for unit: UnitState in battle.scenario.units:
		if not unit.is_active():
			continue
		if unit.side == actor.side:
			allies.append(unit)
		else:
			targets.append(unit)
	var weights: AiWeights = battle.scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	var kind_of: Callable = Callable(battle.grid, "cell_kind_at")
	var round_number: int = battle.session.round_number()
	if _danger == null or _danger_round != round_number:
		_danger = AiDangerMap.build(actor, targets, battle.grid, kind_of, weights,
			Callable(battle.scenario, "main_weapon_of"), round_number)
		_danger_round = round_number
	var plan: Dictionary = CoordP3.ensure_plan(
		battle.scenario, battle.grid, actor.side, round_number, battle.balance)
	var decision: AiDecision = AiBrain.decide(
		actor, _actor_cell(actor.unit_id), battle.scenario.main_weapon_of(actor.unit_id),
		battle.pathfinder, targets, battle.grid, kind_of,
		battle.balance, weights, allies, battle.scenario.character_skills_of(actor.unit_id),
		plan, _danger, CoordP3.multipliers_of_plan(plan), _path_field(actor, targets, kind_of),
		battle.scenario)
	# 测试驱动补丁：AI 选了「监视」但该单位没有被授予 overwatch 反应（角色 reactions + 武器 reactions 都不含）→
	# 点击后 OverwatchAction 会 rejected:reaction_not_granted（无状态变化 → bot FAIL）。
	# 像玩家一样改为结束回合（vol5 全流程：A5 的 jeremia 拿测试步枪、无 overwatch 授权，round 43 踩到）。
	if decision.kind == AiDecision.Kind.OVERWATCH and not _overwatch_granted(actor):
		return AiDecision.make(AiDecision.Kind.END_TURN, "no_overwatch_reaction")
	return decision


## 该单位现在有没有被授予 overwatch 反应（与 OverwatchAction 同一判据：ReactionRegistry.can_use）。
func _overwatch_granted(actor: UnitState) -> bool:
	if battle == null or battle.scenario == null:
		return false
	var registry: ReactionRegistry = battle.scenario.reaction_registry()
	var weapon: WeaponState = battle.scenario.main_weapon_of(actor.unit_id)
	if registry == null:
		return false
	return registry.can_use(actor, weapon, &"overwatch")


## region_entered 波次的「推进」决策（仅测试驱动用）：朝最近的触发带落点走一步。
## 返回 null = 不接管（有敌人 / 没有相关波次 / 已经在带里 / 走不到更近的格子）。
func _region_advance_decision(actor: UnitState) -> AiDecision:
	if battle == null or battle.wave_director == null or battle.move_range == null or battle.session == null:
		return null
	if battle.grid == null or battle.pathfinder == null:
		return null
	for unit: UnitState in battle.session.units:
		if unit.side != actor.side and unit.is_active():
			return null
	var targets: Array[Vector2i] = []
	for wave: Dictionary in battle.wave_director.waves:
		var wave_id: int = int(wave.get("id", 0))
		if battle.wave_director.spawned.has(wave_id):
			continue
		if str(wave.get("trigger_type", "")) != "region_entered":
			continue
		var trigger: Dictionary = wave.get("trigger", {}) as Dictionary
		var unit_ids: Array = trigger.get("units", []) as Array
		if not unit_ids.is_empty():
			# JSON 里的单元 id 是浮点：必须按 int 比（Array.has(int) 对 [1.0] 返回 false）
			var allowed: bool = false
			for raw_uid: Variant in unit_ids:
				if int(raw_uid) == actor.unit_id:
					allowed = true
					break
			if not allowed:
				continue
		for raw: Variant in trigger.get("cells", []) as Array:
			if raw is Array and (raw as Array).size() == 2:
				targets.append(Vector2i(int((raw as Array)[0]), int((raw as Array)[1])))
	if targets.is_empty():
		return null
	var here: Vector2i = _actor_cell(actor.unit_id)
	if targets.has(here):
		return null
	var nearest_here: int = 1 << 30
	for t: Vector2i in targets:
		nearest_here = mini(nearest_here, maxi(absi(t.x - here.x), absi(t.y - here.y)))
	# 候选落点必须满足 MoveCommit.build 的硬条件（距离 ≤ 2×SPEED + 付得起 AP）——
	# 只用 move_range.is_reachable 不够：MoveRange 的 BFS 步数与 find_path 的真实路径长度
	# 在拐角/门附近可能不一致（2026-12-31 全流程：13 步 → MoveCommit 返回 null → 点击被拒 → 选中被清空）。
	var speed: int = int(actor.attributes.get_final(AttributeSet.SPEED))
	var ap: int = actor.get_ap()
	var max_steps: int = maxi(1, speed) * 2
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_path: Array[Vector2i] = []
	var best_dist: int = 1 << 30
	var best_steps: int = 1 << 30
	for cell: Vector2i in battle.move_range.cells():
		if cell == here:
			continue
		var dist: int = 1 << 30
		for t2: Vector2i in targets:
			dist = mini(dist, maxi(absi(t2.x - cell.x), absi(t2.y - cell.y)))
		if dist > nearest_here:
			continue
		var steps: int = battle.move_range.steps_of(cell)
		if dist > best_dist or (dist == best_dist and steps >= best_steps):
			continue
		var candidate_path: Array[Vector2i] = battle.pathfinder.find_path(here, cell, actor.is_flying(), actor.side)
		if candidate_path.is_empty() or candidate_path.size() > max_steps:
			continue
		var cost: int = ApEconomy.move_cost(candidate_path.size(), speed).ap
		if cost > ap:
			continue
		best_dist = dist
		best_steps = steps
		best_cell = cell
		best_path = candidate_path
	if best_cell.x < 0 or best_path.is_empty():
		return null
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "story:advance_to_region_trigger")
	decision.dest_cell = best_cell
	decision.path = best_path
	decision.score = 1.0
	return decision


## 把决策翻译成真实点击。返回 false = 这个决策点不出来（必须显式失败，不许静默）。
func _perform(actor: UnitState, decision: AiDecision) -> bool:
	match decision.kind:
		AiDecision.Kind.END_TURN:
			await _click_skill_id("end_turn")
			return true
		AiDecision.Kind.OPEN_DOOR:
			var door_slot: Control = _skill_control("door")
			if door_slot == null:
				_log("开门按钮不可见（周边没有门？）：%s" % str(decision.dest_cell))
				return false
			await _click_control(door_slot)
			await _frames(4)
			return true
		AiDecision.Kind.MOVE:
			return await _perform_move(actor, decision)
		AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO:
			return await _perform_attack(actor, decision.target_unit_id)
		AiDecision.Kind.RELOAD:
			return await _click_skill_button("reload")
		AiDecision.Kind.OVERWATCH:
			return await _click_skill_button("overwatch")
		AiDecision.Kind.HEAL:
			return await _perform_heal(actor, decision)
		AiDecision.Kind.SKILL_AIM, AiDecision.Kind.SKILL_DEFENSE:
			return await _click_skill_button(str(decision.skill_id))
		AiDecision.Kind.SKILL_BURN:
			var burn_slot: Control = _skill_control(str(decision.skill_id))
			if burn_slot == null:
				_log("技能按钮不可见：%s" % str(decision.skill_id))
				return false
			await _click_control(burn_slot)
			await _frames(2)
			var dir_cell: Vector2i = _actor_cell(actor.unit_id) + decision.direction
			await _click_world(dir_cell)
			await _frames(6)
			return true
	_log("未接线的 AI 决策：%s" % AiDecision.kind_name(decision.kind))
	return false


## 移动：点击目标必须是 UI 认的合法落点（MoveRange），否则 ClickRouter 会静默 CLEAR。
func _perform_move(actor: UnitState, decision: AiDecision) -> bool:
	if decision.path.is_empty():
		return false
	var origin: Vector2i = _actor_cell(actor.unit_id)
	var dest: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	for index: int in range(decision.path.size() - 1, -1, -1):
		var cell: Vector2i = decision.path[index]
		if cell == origin:
			continue
		if battle.move_range != null and battle.move_range.is_reachable(cell):
			dest = cell
			break
	if dest == BoardInteraction.OUT_OF_BOUNDS:
		# 诊断（第 53 轮全流程卡点）：把 MoveRange 的来源/新鲜度一并打出来 ——
		# origin != actor 当前格 = 范围是别的单位/上一个回合算的（没重算）；mr=null 同理定位。
		var mr: MoveRange = battle.move_range
		_log("移动落点不在 MoveRange 内（AP=%d）：%s | actor u%d@%s | mr=%s origin=%s ap=%s speed=%s | 步数=%d" % [
			actor.get_ap(), str(decision.dest_cell), actor.unit_id, str(_actor_cell(actor.unit_id)),
			"null" if mr == null else "obj", str(mr.origin) if mr != null else "-",
			str(mr.ap) if mr != null else "-", str(mr.speed) if mr != null else "-",
			decision.path.size()])
		var pf: BattlePathfinder = battle.pathfinder
		for raw_cell: Variant in decision.path:
			var c: Vector2i = raw_cell as Vector2i
			_log("   格 %s walk=%s occ=%s door=%s door_open=%s pf.solid=%s pf.terrain=%s pf.occ_solid=%s" % [
				str(c), str(battle.grid.is_terrain_walkable(c)), str(battle.grid.get_occupant(c)),
				str(battle.grid.is_door(c)), str(battle.grid.is_door_open(c)) if battle.grid.is_door(c) else "-",
				str(pf.solid(c)) if pf != null else "-", str(pf.is_terrain_solid(c)) if pf != null else "-",
				str(pf.is_occupant_solid(c)) if pf != null else "-"])
		# 起点周围的 8 邻格也打一遍（对角步要两条正交边都通）
		var ac: Vector2i = _actor_cell(actor.unit_id)
		for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
			var c2: Vector2i = ac + d
			_log("   邻 %s walk=%s occ=%s door=%s pf.solid=%s pf.terrain=%s" % [
				str(c2), str(battle.grid.is_terrain_walkable(c2)), str(battle.grid.get_occupant(c2)),
				str(battle.grid.is_door(c2)), str(pf.solid(c2)) if pf != null else "-",
				str(pf.is_terrain_solid(c2)) if pf != null else "-"])
		var fresh: MoveRange = MoveRange.compute(battle.pathfinder, ac, int(actor.attributes.get_final(AttributeSet.SPEED)), actor.get_ap(), actor.is_flying(), battle.grid, actor.side)
		_log("   诊断: fresh.is_reachable(%s)=%s | flying=%s | mr.origin=%s" % [str(decision.dest_cell), str(fresh.is_reachable(decision.dest_cell)), str(actor.is_flying()), str(mr.origin) if mr != null else "-"])
		var gslots: Array = TacticalPosition.gather(actor, ac, battle.pathfinder, battle.grid, int(actor.attributes.get_final(AttributeSet.SPEED)))
		var has_dest: bool = false
		for gs in gslots:
			if gs.cell == decision.dest_cell:
				has_dest = true
		_log("   诊断2 gather now: has_dest=%s slots=%d actor.cell=%s dest=%s" % [str(has_dest), gslots.size(), str(ac), str(decision.dest_cell)])
		return false
	_log("移动点击 -> %s（规划 %s，%d 步）" % [str(dest), str(decision.dest_cell), decision.path.size()])
	await _click_world(dest)
	await _frames(6)
	return true


## 开火 = 真实交互的**两步**：先点敌人锁定目标（出预判），再点同一格确认开火。
## 关键：确认之后要**等结算**（准星/开火线/推进动画都在提交前播），
## 提交前那次预览动画就要 ~0.5s；只等 8 帧会把「已经开火」误判成「没生效」。
func _perform_attack(actor: UnitState, target_id: int) -> bool:
	var target_cell: Vector2i = _actor_cell(target_id)
	if target_cell == BoardInteraction.OUT_OF_BOUNDS:
		return false
	if battle.selection.selected_unit_id != actor.unit_id:
		await _click_world(_actor_cell(actor.unit_id))
		await _frames(2)
	var before: String = _combat_signature(actor.unit_id, target_id)
	var pick0: ClickRouter.Result = ClickRouter.decide(target_cell, battle.grid, battle.scenario,
		battle.selection, battle.move_range, Callable(battle.intents, "_interactable_at"))
	_log("  开火：target=u%d@%s pick=%s mode=%d sel=%d sig=%s" % [target_id, str(target_cell),
		ClickRouter.pick_name(pick0.pick), int(battle.selection.mode),
		battle.selection.selected_unit_id, before])
	# ① 点敌人：第一次锁定目标（出命中预判），之后每次点都是确认开火
	await _click_world(target_cell)
	await _frames(4)
	for attempt: int in 3:
		if _combat_signature(actor.unit_id, target_id) != before:
			return true
		if battle.selection.mode == SelectionState.Mode.ATTACK_TARGET \
				and battle.selection.target_unit_id == target_id:
			await _click_world(target_cell)     # 确认开火
		if await _wait_combat_change(actor.unit_id, before, target_id, 240):
			return true
		_log("  开火第 %d 次未结算（mode=%d target=%d sig=%s）" % [attempt + 1,
			int(battle.selection.mode), battle.selection.target_unit_id,
			_combat_signature(actor.unit_id, target_id)])
	return _combat_signature(actor.unit_id, target_id) != before


## 等一次交火真正结算（最多 max_frames 帧，同时把表现层推进等完）。
func _wait_combat_change(actor_id: int, before: String, target_id: int, max_frames: int) -> bool:
	for index: int in max_frames:
		if _combat_signature(actor_id, target_id) != before:
			return true
		await _frames(1)
	return _combat_signature(actor_id, target_id) != before


## 一次交火的即时指纹：目标 HP/存活 + **指定攻击者**的 AP/弹药 + 大回合号。
## 必须按 actor_id 取攻击者：开火会让回合推进到下一个单位，
## 用 session.current_unit() 取值会在换人后读到别人的 AP，导致 before==after 的假失败。
func _combat_signature(actor_id: int, target_id: int) -> String:
	var target: UnitState = battle.scenario.unit_by_id(target_id)
	var actor: UnitState = battle.scenario.unit_by_id(actor_id)
	var parts: PackedStringArray = []
	if target != null:
		parts.append("hp%d" % target.get_hp())
		parts.append("act%d" % (1 if target.is_active() else 0))
	if actor != null:
		parts.append("ap%d" % actor.get_ap())
		var weapon: WeaponState = battle.scenario.main_weapon_of(actor_id)
		if weapon != null:
			parts.append("ammo%d" % weapon.available_shots())
	parts.append("r%d" % battle.session.round_number())
	return "/".join(parts)

func _perform_heal(actor: UnitState, decision: AiDecision) -> bool:
	var slot_id: String = str(decision.skill_id)
	if slot_id.is_empty():
		var heal: Dictionary = AiSkillPicker.heal_skill_of(actor)
		slot_id = str(heal.get("id", ""))
	if slot_id.is_empty():
		_log("找不到治疗技能槽")
		return false
	if not await _click_skill_button(slot_id):
		return false
	var target_cell: Vector2i = _actor_cell(decision.target_unit_id)
	if target_cell != BoardInteraction.OUT_OF_BOUNDS:
		await _click_world(target_cell)
		await _frames(6)
	return true


## 点最近的靶子并验证「真的开火了」：靶子数必须减少（或 armed 被消费）。
## 没打出去就重试（真机 2026-12-05：点靶子那一下被吞 -> 整段超时）。
func _click_nearest_target_step() -> bool:
	for attempt: int in 3:
		var target_cell: Vector2i = _nearest_target()
		if target_cell == BoardInteraction.OUT_OF_BOUNDS:
			# 靶子已经全部打掉：这一步的目标已达成，不是失败（但必须留痕，不许静默）
			_log("click_nearest_target：场上已无靶子（剩 %d），视为已达成" % banner_targets_left())
			return true
		var before: int = battle.scenario.targets.remaining()
		_log("点击靶子 %s（剩 %d，第一次 = 锁定）" % [str(target_cell), before])
		await _click_world(target_cell)
		# 两段式：第一次只锁定，再点同一个靶子才开火（用户 2026-12-06 口径）
		await _frames(4)
		await _click_world(target_cell)
		for frame: int in 40:
			await _frames(1)
			if battle.scenario.targets.remaining() < before:
				_log("靶子点击后 armed=%s targets=%d（已开火）" % [
					str(battle.intents.target_intents.armed_slot),
					battle.scenario.targets.remaining()])
				return true
		_log("点靶子没开火（第 %d 次）：armed=%s targets=%d" % [
			attempt + 1, str(battle.intents.target_intents.armed_slot),
			battle.scenario.targets.remaining()])
		await _wait_settled()
	return false


## 点技能按钮并验证结果：开火类必须真的进入瞄准（armed_slot == slot）。
## 没进入就重试，必要时先重新选中单位 —— 这就是 2026-12-05 那次偶发失败的闭环修复。
func _click_skill_step(step: Dictionary) -> bool:
	var id_text: String = str(step.get("id", ""))
	var expected_arm: String = ""
	if id_text == "main_weapon_fire":
		expected_arm = "main"
	elif id_text == "sub_weapon_fire":
		expected_arm = "secondary"
	for attempt: int in 3:
		var slot: Control = _skill_slot(id_text)
		if slot == null or not slot.visible:
			_log("找不到可见技能按钮：%s" % id_text)
			return false
		_log("点击技能 %s @ %s" % [id_text, str(slot.get_global_rect())])
		await _click_control(slot)
		if expected_arm.is_empty():
			await _frames(2)
			return true
		var armed: bool = false
		for frame: int in 24:
			await _frames(1)
			if battle.intents.target_intents.armed_slot == expected_arm:
				armed = true
				break
		if armed:
			return true
		_log("开火槽未进入瞄准（第 %d 次）：armed=%s" % [
			attempt + 1, str(battle.intents.target_intents.armed_slot)])
		# 常见原因：单位没被选中（点完单位没生效）-> 重新选中再来一次
		var actor_id: int = int(flow.get("actor_id", 1))
		var current: UnitState = battle.session.current_unit()
		if current != null:
			actor_id = current.unit_id
		await _select_actor(actor_id)
	return false


## 选中某个单位，并**验证真的选中了**（真机 2026-12-05 偶发：点完单位没选中，
## 接着点开火按钮就被拒「先点选阿廖莎」-> armed 为空 -> 后面整段超时）。
## 每次重试都记日志；连续失败要能看出当时的屏幕状态（选中/当前单位/AP）。
func _select_actor(actor_id: int) -> bool:
	for attempt: int in 3:
		var actor_cell: Vector2i = _actor_cell(actor_id)
		if actor_cell == BoardInteraction.OUT_OF_BOUNDS:
			_log("选中 u%d 失败：找不到它的格子" % actor_id)
			return false
		await _click_world(actor_cell)
		for frame: int in 20:
			await _frames(1)
			if battle.selection.selected_unit_id == actor_id:
				return true
		_log("选中 u%d 第 %d 次没生效（selected=%d current=%s）" % [
			actor_id, attempt + 1, battle.selection.selected_unit_id,
			str(battle.session.current_unit().unit_id if battle.session.current_unit() != null else -1)])
		await _wait_settled()
	return false


## 点技能按钮。角色技能在左下角面板里，**默认是收起的（"技能 ▶"）**：
## 先像玩家那样点一下展开按钮，再点技能图标。真机第一版漏了这一步 →
## alyosha_aim 点不到，战斗 bot 直接失败（2026-12-05 实测）。
func _click_skill_button(id_text: String) -> bool:
	var in_panel: bool = battle.hud != null and battle.hud.character_skill_panel != null \
		and battle.hud.character_skill_panel.button_of(StringName(id_text)) != null
	if in_panel and battle.hud.character_skill_host != null \
			and not battle.hud.character_skill_host.visible:
		var toggle: Control = battle.hud.character_skill_toggle
		if toggle == null:
			_log("角色技能面板没有展开按钮")
			return false
		await _click_control(toggle)
		await _frames(3)
		if not battle.hud.character_skill_host.visible:
			_log("点展开按钮后角色技能面板仍然不可见")
			return false
	var control: Control = _skill_control(id_text)
	if control == null:
		_log("技能按钮不存在或不可见：%s" % id_text)
		return false
	if control is SkillSlot and not (control as SkillSlot).is_available():
		_log("技能槽不可点（不可用）：%s" % id_text)
		return false
	await _click_control(control)
	await _frames(4)
	return true


## 状态指纹：轮次 / 每个单位的 AP·HP·位置·Hediff 层数·监视·弹药 / 已开门数。
## 点击前后必须不同 —— **必须覆盖 Hediff**：0 AP 的自我增益（精确瞄准）不改 AP/HP/位置，
## 漏了 Hediff 会把「技能放成功了」误判成「点击没生效」（真机第一版就是这么假红的）。
func _state_signature() -> String:
	if battle.session == null:
		return "no-session"
	var parts: PackedStringArray = ["r%d" % battle.session.round_number()]
	for unit: UnitState in battle.scenario.units:
		var ammo: int = -1
		var weapon: WeaponState = battle.scenario.main_weapon_of(unit.unit_id)
		if weapon != null:
			ammo = weapon.available_shots()
		parts.append("%d/%d/%d/%d/%s/ow%d/ammo%d" % [unit.unit_id, unit.get_ap(), unit.get_hp(),
			unit.hediff_count(), str(_actor_cell(unit.unit_id)),
			1 if unit.is_on_overwatch() else 0, ammo])
	parts.append("doors=%d" % _open_door_count())
	return "|".join(parts)


func _open_door_count() -> int:
	var count: int = 0
	if battle.grid == null:
		return 0
	for cell: Vector2i in battle.grid.door_cells():
		if battle.grid.is_door_open(cell):
			count += 1
	return count


## 等到「可以接受玩家点击」：表现层停稳 + 当前单位已被选中（selection.mode == UNIT）。
func _wait_ready(actor_id: int, timeout_ms: int = 4000) -> bool:
	var until: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < until:
		if battle.driver != null and battle.driver.is_running():
			await _frames(2)
			continue
		if battle.input_unit_id == actor_id \
				and battle.selection.selected_unit_id == actor_id \
				and battle.selection.mode == SelectionState.Mode.UNIT:
			return true
		await _frames(2)
	return false


## 等世界稳定下来：表现层不在推进，且状态指纹连续若干帧不变。
## 只盯 driver.is_running() 不够：推进里有 await 间隙，那里 is_running 可能是 false，
## 于是「还没走完」就被当成「走完了」，重试时拿旧 move_range 点一个已经不合法的新落点。
func _wait_settled() -> void:
	var last: String = ""
	var stable: int = 0
	for index: int in 400:
		if battle.driver != null and battle.driver.is_running():
			stable = 0
			last = _state_signature()
			await _frames(2)
			continue
		var now: String = _state_signature()
		if now == last:
			stable += 1
			if stable >= 8:
				return
		else:
			stable = 0
			last = now
		await _frames(1)

## 点击失败时的现场取证（要能一眼看出是「路由判 CLEAR」还是「格子不可达」）。
func _diagnose(decision: AiDecision) -> void:
	var cell: Vector2i = decision.dest_cell
	if decision.kind == AiDecision.Kind.ATTACK or decision.kind == AiDecision.Kind.COMBO:
		cell = _actor_cell(decision.target_unit_id)
	_log("  现场：sel_mode=%d sel_unit=%d input_unit=%d cur=%d AP=%d u%d@%s" % [
		int(battle.selection.mode), battle.selection.selected_unit_id, battle.input_unit_id,
		battle.session.current_unit().unit_id if battle.session.current_unit() != null else -1,
		battle.session.current_unit().get_ap() if battle.session.current_unit() != null else -1,
		flow.get("actor_id", 1), str(_actor_cell(int(flow.get("actor_id", 1))))])
	_log("  现场：格 %s move_range=%s 可达=%s 占格=%d 是门=%s" % [str(cell),
		"null" if battle.move_range == null else str(battle.move_range.count()),
		str(battle.move_range != null and battle.move_range.is_reachable(cell)),
		battle.grid.get_occupant(cell), str(battle.grid.is_door(cell))])
	var viewport: Viewport = battle.get_viewport()
	var vp_pos: Vector2 = viewport.get_canvas_transform() * BoardInteraction.cell_center(cell)
	_log("  现场：投影=%s 屏内=%s" % [str(vp_pos), str(viewport.get_visible_rect().has_point(vp_pos))])
	var result: ClickRouter.Result = ClickRouter.decide(cell, battle.grid, battle.scenario,
		battle.selection, battle.move_range, Callable(battle.intents, "_interactable_at"))
	_log("  现场：ClickRouter=%s unit=%d interact=%s" % [
		ClickRouter.pick_name(result.pick), result.unit_id, result.interactable])

func _dump_rejects() -> void:
	for rejection: String in Reject.recent().slice(maxi(0, Reject.recent().size() - 6)):
		_log("REJECT " + rejection)


## 这一波是否已清空（WaveDirector.cleared 里出现该波号）。
func _wave_cleared(wave_id: int) -> bool:
	if battle.wave_director == null:
		return false
	for value: Variant in battle.wave_director.cleared:
		if int(value) == wave_id:
			return true
	return false


## combat_bot 的结束条件（不填 = 只看回合数/超时）。
func _combat_bot_until_reached(step: Dictionary) -> bool:
	var until: String = str(step.get("until", ""))
	if until.is_empty():
		return false
	match until:
		"chapter":
			return _chapter() == str(step.get("chapter", ""))
		"wave_cleared":
			return _wave_cleared(int(step.get("wave", 1)))
		"session_over":
			return battle.session != null and battle.session.is_over()
		_:
			return false


## 完成「换弹教学」：**只让指定单位换弹**（默认 u1 阿廖莎）。
##
## 踩过的坑（真机 2026-12-05）：脚本里 u1 是狙击手（有弹夹），但场上还有近战友军
## （维萨戈，无限弹药）。对近战按 R 只会得到 no_reload_needed —— 不花 AP、不结束回合，
## 当前单位永远是它，行动轴推不到 u1，换弹教学永远等不到。
## 正确做法：不是目标单位就结束他的回合，把行动轴推到目标单位再换弹。
func _reload_once(step: Dictionary) -> bool:
	var required: int = int(step.get("unit", 1))
	var from_chapter: String = str(step.get("from_chapter", _chapter()))
	var timeout: float = float(step.get("timeout", 150.0))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	var attempts: int = 0
	while running and Time.get_ticks_msec() < until and attempts < 80:
		if _chapter() != from_chapter:
			_log("reload_once 完成：章节 %s -> %s" % [from_chapter, _chapter()])
			return true
		if _story_reloaded(required):
			_log("reload_once 完成：u%d 已换过弹（章节仍是 %s，后续步骤会点对白）" % [required, _chapter()])
			return true
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			continue
		var done: Button = battle.story_view.objective_done_button() if battle.story_view != null else null
		if done != null and done.visible:
			await _click_control(done)
			continue
		if battle.driver != null and battle.driver.is_running():
			await _frames(2)
			continue
		var actor: UnitState = battle.session.current_unit()
		if actor != null and actor.side == UnitState.Side.PLAYER:
			attempts += 1
			if actor.unit_id == required:
				_log("reload_once：u%d 的回合，尝试换弹" % required)
				if not await _click_skill_button("reload"):
					await _press_key(KEY_R)
				await _wait_settled()
			else:
				# 不是要换弹的那位：结束他的回合，让行动轴走到目标单位
				_log("reload_once：u%d 不是目标单位（需要 u%d），结束他的回合" % [actor.unit_id, required])
				await _click_skill_button("end_turn")
				await _wait_settled()
			await _frames(4)
			continue
		await _frames(4)
	_log("reload_once 超时：章节仍是 %s（%d 次尝试，目标 u%d）" % [_chapter(), attempts, required])
	return false


## 剧本世界是否已经记录了「该单位换过弹」。
func _story_reloaded(unit_id: int) -> bool:
	if battle.story_host == null or battle.story_host.adapter == null:
		return false
	return bool(battle.story_host.adapter.reloaded(unit_id))

## 只点对话/目标完成按钮，不做别的。用于「把当前这一屏对白点完」。
func _story_advance(step: Dictionary) -> bool:
	var seconds: float = float(step.get("seconds", 20.0))
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	var clicks: int = 0
	var idle: int = 0
	while running and Time.get_ticks_msec() < until:
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			clicks += 1
			idle = 0
			await _frames(2)
			continue
		var done: Button = battle.story_view.objective_done_button() if battle.story_view != null else null
		if done != null and done.visible:
			await _click_control(done)
			clicks += 1
			idle = 0
			await _frames(2)
			continue
		idle += 1
		if idle > 60:
			break
		await _frames(2)
	_log("story_advance 完成：%d 次点击" % clicks)
	return true


## 走到目标格（门可穿越最短路 + 逐格真实点击）。用于剧本的 cell_reached。
func _walk_to(step: Dictionary) -> bool:
	var target: Vector2i = _cell(step.get("cell", []))
	var radius: int = int(step.get("radius", 1))
	var timeout: float = float(step.get("timeout", 180.0))
	var unit_id: int = int(step.get("unit", flow.get("actor_id", 1)))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while running and Time.get_ticks_msec() < until:
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			continue
		var cell: Vector2i = _actor_cell(unit_id)
		if cell == BoardInteraction.OUT_OF_BOUNDS:
			await _frames(2)
			continue
		if BoardMetrics.chebyshev(cell, target) <= radius:
			_log("walk_to 到达：u%d @%s（目标 %s r=%d）" % [unit_id, str(cell), str(target), radius])
			return true
		# 门前先开（0 AP），否则会被关着的门挡死
		var door: Vector2i = DoorAction.adjacent_door(battle.grid, unit_id)
		if door.x >= 0 and not battle.grid.is_door_open(door):
			if await _click_skill_button("door"):
				continue
		var actor: UnitState = _actor(unit_id)
		if actor != null and actor.get_ap() <= 0:
			await _click_skill_button("end_turn")
			await _wait_settled()
			continue
		var walker: UnitState = _actor(unit_id)
		var path: Array[Vector2i] = battle.pathfinder.find_path_through_doors(cell, target, walker.side if walker != null else -1)
		if path.is_empty():
			_log("walk_to FAIL 无路：%s -> %s" % [str(cell), str(target)])
			return false
		var clipped: Array[Vector2i] = TacticalPosition.clip_before_closed_door(path, battle.grid)
		if clipped.is_empty():
			_log("walk_to FAIL 门就在脚下但没开：%s" % str(path[0]))
			return false
		var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED) if actor != null else 1
		var dest: Vector2i = clipped[mini(clipped.size(), maxi(1, speed)) - 1]
		if battle.move_range == null or not battle.move_range.is_reachable(dest):
			await _frames(2)
			continue
		await _click_world(dest)
		await _wait_settled()
		await _frames(2)
	_log("walk_to TIMEOUT：u%d @%s 目标 %s" % [unit_id, str(_actor_cell(unit_id)), str(target)])
	return false

func _advance_dialogue(limit: int) -> bool:
	# 开火/移动后的下一句可能晚一两帧才出现；先等一拍再判断 busy。
	await _frames(4)
	var guard: int = 0
	var idle: int = 0
	while running and guard < limit:
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			guard += 1
			idle = 0
		else:
			idle += 1
			if idle > 40:
				break
		await _frames(2)
	if guard >= limit:
		_log("对话推进超过 %d 次，疑似卡住" % limit)
		return false
	_log("对话推进完成（%d 次点击）" % guard)
	return true


## 跟着带路 NPC 走：玩家不瞬移；只把“下一步落点”转换成真实棋盘点击。
## 直到 leader 到达目标格并稳定一段时间，且玩家仍在 max_gap 内。
func _follow_unit(step: Dictionary) -> bool:
	var leader_id: int = int(step.get("leader", 2))
	var follower_id: int = int(step.get("follower", flow.get("actor_id", 1)))
	var target_cell: Vector2i = _cell(step.get("target", [31, 78]))
	var max_gap: int = int(step.get("max_gap", 4))
	var timeout: float = float(step.get("timeout", 45.0))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	var stable: int = 0
	while running and Time.get_ticks_msec() < until:
		var leader_cell: Vector2i = _actor_cell(leader_id)
		var follower_cell: Vector2i = _actor_cell(follower_id)
		if leader_cell == target_cell:
			stable += 1
			if stable >= 30 and BoardMetrics.chebyshev(leader_cell, follower_cell) <= max_gap:
				_log("跟随完成：leader=%s follower=%s" % [str(leader_cell), str(follower_cell)])
				return true
		else:
			stable = 0
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			await _frames(2)
			continue
		if BoardMetrics.chebyshev(leader_cell, follower_cell) > max_gap:
			_log("follow gap=%d leader=%s actor=%s" % [
				BoardMetrics.chebyshev(leader_cell, follower_cell), str(leader_cell), str(follower_cell)])
			var follower: UnitState = _actor(follower_id)
			if follower != null and follower.get_ap() <= 0:
				await _click_skill_id("end_turn")
				await _frames(8)
				continue
			var dest: Vector2i = _follow_step_toward(leader_cell, follower_cell)
			_log("follow step -> %s" % str(dest))
			if dest != BoardInteraction.OUT_OF_BOUNDS:
				await _click_world(dest)
				await _frames(8)
				continue
		await _frames(2)
	_log("跟随超时：leader=%s follower=%s target=%s" % [
		str(_actor_cell(leader_id)), str(_actor_cell(follower_id)), str(target_cell)])
	return false


## 只走「离 leader 更近的相邻一格」。一格一步，避免把整条远路径塞给一次点击。
func _follow_step_toward(leader_cell: Vector2i, follower_cell: Vector2i) -> Vector2i:
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var follower_unit: UnitState = _actor(1)
	if battle.pathfinder != null and follower_unit != null:
		var path: Array[Vector2i] = battle.pathfinder.find_path(
			follower_cell, leader_cell, follower_unit.is_flying(), follower_unit.side)
		if not path.is_empty() and path[0] != follower_cell:
			return path[0]
	# 允许“距离不增加”的横向/纵向格：leader 在对角时，单轴一步的切比雪夫距离不变。
	var best_d: int = BoardMetrics.chebyshev(follower_cell, leader_cell) + 1
	for dir: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
		var cell: Vector2i = follower_cell + dir
		if not battle.grid.is_inside(cell) or not battle.grid.is_terrain_walkable(cell):
			continue
		if battle.grid.get_occupant(cell) >= 0:
			continue
		var d: int = BoardMetrics.chebyshev(cell, leader_cell)
		if d < best_d:
			best_d = d
			best = cell
	return best


func _click_skill_id(id_text: String) -> void:
	var slot: Control = _skill_slot(id_text)
	if slot != null and slot.visible:
		await _click_control(slot)
		await _frames(3)


func _follow_destination(leader_cell: Vector2i, follower_cell: Vector2i) -> Vector2i:
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var best_d: int = 1 << 30
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = leader_cell + Vector2i(dx, dy)
				if not battle.grid.is_inside(cell):
					continue
				if not battle.grid.is_terrain_walkable(cell) or battle.grid.get_occupant(cell) >= 0:
					continue
				var d: int = BoardMetrics.chebyshev(cell, follower_cell)
				if d < best_d:
					best_d = d
					best = cell
		if best != BoardInteraction.OUT_OF_BOUNDS:
			return best
	return best


func _move_to(cell: Vector2i, timeout: float) -> bool:
	if cell == BoardInteraction.OUT_OF_BOUNDS:
		return false
	var actor_id: int = int(flow.get("actor_id", 1))
	_log("移动 u%d -> %s" % [actor_id, str(cell)])
	await _click_world(cell)
	_log("移动点击已发送")
	await _frames(3)
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < until:
		if _actor_cell(actor_id) == cell:
			_log("已到达 %s" % str(cell))
			return true
		await _frames(2)
	_log("移动超时：u%d 仍在 %s，目标 %s" % [actor_id,
		str(_actor_cell(actor_id)), str(cell)])
	return false


func _wait_condition(step: Dictionary) -> bool:
	var timeout: float = float(step.get("timeout", 20.0))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while running and Time.get_ticks_msec() < until:
		if _check_condition(step):
			return true
		var auto_advance: bool = bool(step.get("advance_dialogue", false)) 			or str(step.get("condition", "")) == "chapter"
		if auto_advance and battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			await _frames(2)
			continue
		await _frames(2)
	_log("等待超时：%s；当前=chapter %s / objective %s" % [
		_describe(step), _chapter(), _objective()])
	return false


## 驱动脚本：保持解析缓存干净。
func _check_condition(step: Dictionary) -> bool:
	match str(step.get("condition", "")):
		"objective_contains":
			return _objective().contains(str(step.get("contains", "")))
		"chapter":
			return _chapter() == str(step.get("chapter", ""))
		"story_busy":
			return battle.story_view != null and battle.story_view.is_busy()
		"unit_at":
			return _actor_cell(int(step.get("unit", 1))) == _cell(step.get("cell", []))
		"ap":
			var u: UnitState = _actor(int(step.get("unit", 1)))
			return u != null and u.get_ap() == int(step.get("value", 1))
		"targets_remaining":
			return battle.scenario.targets != null \
				and battle.scenario.targets.remaining() == int(step.get("value", 0))
		"scene_change":
			return not str(battle.last_story_scene_change).is_empty()
		"wave_cleared":
			return _wave_cleared(int(step.get("wave", 1)))
		"not_tutorial":
			return _chapter() not in ["tutorial_1", "tutorial_2", "tutorial_3", ""]
		"on_overwatch":
			var ow_unit: UnitState = _actor(int(step.get("unit", 1)))
			return ow_unit != null and ow_unit.is_on_overwatch()
		_:
			return false


## 路线距离场（按大回合缓存）。走位打分用它把「离敌人多远」换成沿真实路线的距离。
func _path_field(actor: UnitState, targets: Array, kind_of: Callable) -> AiPathField:
	var round_number: int = battle.session.round_number()
	if _field != null and _field_round == round_number:
		return _field
	_field = AiPathField.build(battle.grid, battle.pathfinder, targets, 0, actor.is_flying())
	_field_round = round_number
	return _field


## 点棋盘格。
## 先像玩家那样把镜头移到目标格，**并等镜头收敛**：
## Camera2D 开了位置平滑，focus_on 之后前几帧的 canvas transform 还在动；
## 用没收敛的投影去点，会落到 HUD 上（真机实测：点到 TopBar 上，点了没反应）。
func _click_world(cell: Vector2i) -> void:
	var viewport: Viewport = battle.get_viewport()
	var viewport_pos: Vector2 = await _focus_and_project(cell)
	var blocker: String = await _hover_control_at(viewport_pos)
	if not blocker.is_empty():
		# 常见元凶：左下角角色技能面板展开后盖住棋盘 —— 收起来再算一次
		if await _close_character_panel():
			viewport_pos = viewport.get_canvas_transform() * BoardInteraction.cell_center(cell)
			blocker = await _hover_control_at(viewport_pos)
		if not blocker.is_empty() and battle.camera_controller != null:
			# HUD 挡住了：缩一档再试（拉远会让格子更靠屏幕中间，离开顶栏覆盖区）
			for attempt: int in 2:
				battle.camera_controller.zoom_by(0.8)
				if battle.camera != null and battle.camera.has_method("force_update_scroll"):
					battle.camera.force_update_scroll()
				viewport_pos = await _settled_project(cell)
				blocker = await _hover_control_at(viewport_pos)
				if blocker.is_empty():
					break
		if not blocker.is_empty():
			_log("警告：格 %s 的点击位置被控件挡住：%s @ %s" % [str(cell), blocker, str(viewport_pos)])
	await _click_at(viewport_pos)


## 把镜头对准某格并等 canvas transform 收敛，返回该格的视口坐标。
func _focus_and_project(cell: Vector2i) -> Vector2:
	if battle.camera_controller != null:
		battle.camera_controller.focus_on(cell)
		if battle.camera != null and battle.camera.has_method("force_update_scroll"):
			battle.camera.force_update_scroll()
	return await _settled_project(cell)


## 等投影稳定（连续两帧变化 < 0.5px）后返回；最多 40 帧，超时就返回最后一次。
func _settled_project(cell: Vector2i) -> Vector2:
	var viewport: Viewport = battle.get_viewport()
	var last: Vector2 = viewport.get_canvas_transform() * BoardInteraction.cell_center(cell)
	for index: int in 40:
		await _frames(1)
		var now: Vector2 = viewport.get_canvas_transform() * BoardInteraction.cell_center(cell)
		if now.distance_to(last) < 0.5:
			return now
		last = now
	return last

## 收起左下角角色技能面板（没开就返回 false）。它会盖住棋盘，留着点不到格子。
func _close_character_panel() -> bool:
	if battle.hud == null or battle.hud.character_skill_host == null:
		return false
	if not battle.hud.character_skill_host.visible:
		return false
	var toggle: Control = battle.hud.character_skill_toggle
	if toggle == null:
		return false
	await _click_control(toggle)
	await _frames(3)
	return not battle.hud.character_skill_host.visible

## 把鼠标移到某点并返回该点下的 Control（没有返回空串）。只做诊断，不点击。
func _hover_control_at(viewport_pos: Vector2) -> String:
	var viewport: Viewport = battle.get_viewport()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = viewport_pos
	motion.global_position = viewport_pos
	viewport.push_input(motion, true)
	await _frames(1)
	var hovered: Control = viewport.gui_get_hovered_control()
	if hovered == null:
		return ""
	return "%s(%s)" % [str(hovered.get_path()), hovered.get_class()]


func _click_control(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())


func _click_story() -> void:
	await _click_at(battle.get_viewport().get_visible_rect().size * 0.5)


## 投递一次真实左键点击（按下 + 抬起）。
##
## 为什么用 Viewport.push_input(ev, true) 而不是 Input.parse_input_event：
##   Input.parse_input_event 的坐标**不经过窗口->视口的拉伸换算**。窗口 1920x1080 时两者等价，
##   但本机窗口是 3475x1955（DPI 1.81）：实测 GUI 按钮点得到、棋盘点击却落到别的格
##   （_unhandled_input 拿到的是未换算的窗口坐标）。push_input(true) 让事件按**视口坐标**
##   进入同一条输入链（GUI 命中测试 + _unhandled_input），与真实鼠标换算之后的效果一致。
## 仍然不读 get_global_mouse_position()，仍然走真实 InputEventMouseButton。
func _click_at(viewport_pos: Vector2) -> void:
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = viewport_pos
	down.global_position = viewport_pos
	battle.get_viewport().push_input(down, true)
	await _frames(1)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = viewport_pos
	up.global_position = viewport_pos
	battle.get_viewport().push_input(up, true)
	await _frames(1)


## 按键。**键事件走 Input.parse_input_event**（实测它能到 _unhandled_input；
## 而 push_input 对键盘事件的语义不同，R 会没反应 —— 换弹教学就是被这个卡住的）。
func _press_key(keycode: int) -> void:
	var down: InputEventKey = InputEventKey.new()
	down.keycode = keycode as Key
	down.pressed = true
	Input.parse_input_event(down)
	await _frames(1)
	var up: InputEventKey = InputEventKey.new()
	up.keycode = keycode as Key
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(2)


func _skill_slot(id_text: String) -> Control:
	if battle.skill_bar == null:
		return null
	return battle.skill_bar.slot_of(StringName(id_text))


## 技能按钮可能在**两处**：通用技能栏（SkillSlot）或左下角角色技能面板（Button）。
## 真机第一版就是漏了后者：alyosha_aim 点不到 → 整个战斗 bot 直接失败。
func _skill_control(id_text: String) -> Control:
	var slot: Control = _skill_slot(id_text)
	if slot != null and slot.visible:
		return slot
	if battle.hud != null and battle.hud.character_skill_panel != null:
		var button: Button = battle.hud.character_skill_panel.button_of(StringName(id_text))
		if button != null and button.visible:
			return button
	return null


func banner_targets_left() -> int:
	if battle.scenario == null or battle.scenario.targets == null:
		return 0
	return battle.scenario.targets.remaining()


func _nearest_target() -> Vector2i:
	if battle.scenario == null or battle.scenario.targets == null:
		return BoardInteraction.OUT_OF_BOUNDS
	var actor_cell: Vector2i = _actor_cell(int(flow.get("actor_id", 1)))
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var best_d: int = 1 << 30
	for c: Vector2i in battle.scenario.targets.cells():
		# 目标不能被底部 HUD/技能栏盖住；否则像素点击会打到技能按钮（会误切武器）。
		var viewport_pos: Vector2 = battle.get_viewport().get_canvas_transform() * BoardInteraction.cell_center(c)
		if viewport_pos.y > 940.0:
			continue
		if battle.hud != null and battle.hud.skill_bar != null 				and battle.hud.skill_bar.get_global_rect().has_point(viewport_pos):
			continue
		var d: int = absi(c.x - actor_cell.x) + absi(c.y - actor_cell.y)
		if d < best_d:
			best_d = d
			best = c
	return best


func _actor_cell(unit_id: int) -> Vector2i:
	if battle.grid == null:
		return BoardInteraction.OUT_OF_BOUNDS
	return battle.grid.get_cell_of(unit_id)


func _actor(unit_id: int) -> UnitState:
	return battle.scenario.unit_by_id(unit_id) if battle.scenario != null else null


func _chapter() -> String:
	return battle.story_runner.current_chapter() if battle.story_runner != null else ""


func _objective() -> String:
	return battle.story_view.objective_text() if battle.story_view != null else ""


func _cell(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return BoardInteraction.OUT_OF_BOUNDS


func _keycode(text: String) -> int:
	match text.to_upper():
		"F": return KEY_F
		"R": return KEY_R
		"SPACE": return KEY_SPACE
		"ESC": return KEY_ESCAPE
		_: return KEY_NONE


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _seconds(duration: float) -> void:
	await get_tree().create_timer(maxf(duration, 0.01)).timeout


func _describe(step: Dictionary) -> String:
	var text: String = str(step.get("action", ""))
	for key: String in ["id", "contains", "chapter", "cell", "unit", "condition", "value"]:
		if step.has(key):
			text += " %s=%s" % [key, str(step[key])]
	return text


func _set_status(text: String, is_error: bool) -> void:
	_last_step = text
	if _status != null:
		_status.text = text
		_status.modulate = Color(1, 0.42, 0.36) if is_error else Color(0.78, 0.92, 1.0)


func _log(line: String) -> void:
	var stamped: String = "[%s] %s" % [Time.get_time_string_from_system(), line]
	_logs.append(stamped)
	if _logs.size() > 12:
		_logs.pop_front()
	print("[FullFlow] " + line)
	if _log_view != null:
		_log_view.text = "\n".join(_logs)


func _fail(reason: String) -> void:
	failed = true
	running = false
	_log("FAIL " + reason)
	for rejection: String in Reject.recent().slice(maxi(0, Reject.recent().size() - 5)):
		_log("REJECT " + rejection)
	_set_status("失败：" + reason + "\n当前章节：" + _chapter() + " / 目标：" + _objective(), true)
	finished.emit(false)


func _build_overlay() -> void:
	layer = LAYER
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = PanelContainer.new()
	_panel.position = Vector2(18, 18)
	_panel.size = Vector2(620, 190)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.035, 0.055, 0.88)
	style.border_color = Color(0.35, 0.7, 1.0, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_title = Label.new()
	_title.text = "FULL-FLOW CLICK DRIVER"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_title)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 14)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_status)
	_log_view = RichTextLabel.new()
	_log_view.custom_minimum_size = Vector2(596, 120)
	_log_view.fit_content = false
	_log_view.scroll_active = false
	_log_view.add_theme_font_size_override("normal_font_size", 12)
	_log_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_log_view)
	_set_status("等待启动", false)
