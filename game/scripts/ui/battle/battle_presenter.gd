class_name BattlePresenter
extends RefCounted
## 表现层：推进循环 + 事件播放 + 「准星→瞄准线→飘字」的时间轴。
##
## 这是**全项目唯一集中出现 await 的地方**（A-05）：逻辑层同步推进，节奏全在这里。
##
## 为什么单独一个模块（TECH-01）：地图与关卡无关，任何战斗场景都要「跑一步、播一批事件、
## 等动画播完再跑下一步」；它也是唯一需要关心「先准星还是先结算」的地方。
##
## 约定：所有**可调节奏**（pacing_enabled / *_seconds / presentation_log / advance_busy /
## _pending_enemy_* ）都住在宿主节点上，本模块每次现读现写 —— 测试在运行中途改它们立刻生效。
##
## 不做什么：不决策（决策在 AiDriver/玩家输入）、不改逻辑状态（只调 session.advance/submit）。

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var balance: CombatBalance = null
var selection: SelectionState = null
var player_source: PlayerActionSource = null
var ai_source: AiActionSource = null
var board: BattleBoardPresenter = null
var hud: BattleHud = null
var views: BattleUnitViews = null


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_balance: CombatBalance, p_selection: SelectionState,
		p_player_source: PlayerActionSource, p_ai_source: AiActionSource,
		p_board: BattleBoardPresenter, p_hud: BattleHud, p_views: BattleUnitViews) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	balance = p_balance
	selection = p_selection
	player_source = p_player_source
	ai_source = p_ai_source
	board = p_board
	hud = p_hud
	views = p_views


# ---------------------------------------------------------------- 推进

## 一直推进到「轮到某个我方单位且等输入」为止；期间 AI 单位自己行动。
## 外层包一层 advance_busy，让测试能可靠地「等推进结束」。
## 同一时刻**只允许一个推进循环**（单飞）。
## 第二个进来的（例如表现为「玩家在动画期间又点了一次结束回合」）只登记「事后多跑一轮」，
## 绝不并行两个循环 —— 并行会让两个循环互相抢 `session.advance()`，
## 表现为「点了没反应、再点一次才动」，更糟的是**双击会连下一个队友的回合一起吃掉**
## （用户 2026-11-24 报「结束回合有时不结算、卡住、要右键一次」；`test_end_turn_flow` 钉住）。
func advance_until_player_turn() -> void:
	# 已有推进在跑：**等它跑完**，绝不并行第二个循环（并行会互相抢 session.advance，
	# 表现为「点了没反应、再点一次才好」，双击还会吃掉下一个队友的回合）。
	# 等完后再自己跑一轮：如果在等输入状态，这一轮会立即返回，因此本函数是幂等的。
	while host.advance_busy:
		await host.get_tree().process_frame
	host.advance_busy = true
	await _advance_impl()
	host.advance_busy = false


func _advance_impl() -> void:
	for _i: int in 800:
		var state: int = session.advance()
		await play_events()
		# 关键：逻辑每前进一步，都先让视图把走位动画播完再继续
		# （玩家走位没有 MOVED 事件，只能靠这一步补齐）
		host._sync_gone_units()
		await host._sync_unit_positions()
		# 敌方那一枪刚结算完：没打中就补 MISS（顺序上在准星/虚线之后）
		if host._pending_enemy_target >= 0:
			finish_enemy_shot(host._pending_enemy_hit)
			host._log_step("enemy_shot_resolved")
		if state == BattleSession.State.BATTLE_OVER:
			await host._sync_unit_positions()
			host._refresh_top_bar(session.current_unit())
			# 胜负必须**看得见**：横幅常驻 + HUD 文字兜底（用户 2026-11-22 报「全倒地后界面没有结果」）
			hud.show_result(session.over_text())
			host._set_hud("战斗结束：%s" % session.over_text())
			return
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			session.end_turn()
			continue
		if actor.side == UnitState.Side.PLAYER:
			# 过期请求（点的时候是上一个单位）先丢掉：它只能结束那个单位，不能结束别人。
			if player_source.is_end_requested() and not player_source.end_requested_for(actor.unit_id):
				player_source.clear_end_request()
			# 玩家有排队的意图（待提交行动 / 请求结束回合）→ **必须在这里交给 session**，
			# 否则意图只会躺在 PlayerActionSource 里，单位永远不动（UI-04b 的 bug 就出在这）。
			if player_source.has_pending_action() or player_source.end_requested_for(actor.unit_id):
				var submitted: bool = player_source.submit_next(session, scenario, host.pathfinder)
				host._clear_selection()
				if not submitted:
					session.end_turn()
				continue
			# 没有意图 → 停下来等点击
			await host._sync_unit_positions()
			# 这一小段等待（走位动画）里玩家可能刚点了「结束回合 / 走一格」：那就别停在这里。
			# 少了这次复查，结束请求会躺在标志位上没人消费 —— 就是「点了没结算」。
			if player_source.is_end_requested() and not player_source.end_requested_for(actor.unit_id):
				player_source.clear_end_request()   # 过期请求：只能结束点它的那个单位
			if player_source.has_pending_action() or player_source.end_requested_for(actor.unit_id):
				continue
			begin_player_turn(actor)
			return
		# 敌方：AI 行动，没提交就结束回合
		if not ai_source.submit_next(session, scenario, host.pathfinder):
			session.end_turn()
			continue
		# UI-12-B 第 4 条：**先出准星、等 1 秒、再结算**。
		# 注意：行动此刻已 submit 但**尚未 advance**，所以这 1 秒是真正的「开火前」。
		await present_enemy_shot()
		continue
	host._set_hud("推进步数超限（疑似死循环）")


## 我方回合开始：自动选中当前单位并算出行棋范围（F6 打开就能看到范围）。
func begin_player_turn(actor: UnitState) -> void:
	if actor == null:
		return
	selection.pick_unit(actor)
	host._recompute_move_range(actor)
	host._refresh_skill_bar(actor)
	host._refresh_top_bar(actor)
	host._refresh_info_panel()
	host._refresh_undo_button()
	var combo_hint: String = ""
	if actor.has_combo_shot():
		combo_hint = "｜可连击：点敌人再打一发（0 AP，不结束回合）"
	host._set_hud("我方 u%d 的回合（AP %d，速度 %d）｜左键走/点敌人开火，右键或 Esc 结束回合%s" % [
		actor.unit_id, actor.get_ap(),
		actor.attributes.get_final_int(AttributeSet.SPEED), combo_hint])
	host._sync_view()
	# headless 冒烟验证用：能打印出这行就说明「推进到玩家回合」这条链是通的
	print("[Innertest] 轮到我方 u%d（AP %d，可达格 %d）" % [
		actor.unit_id, actor.get_ap(), 0 if host.move_range == null else host.move_range.count()])


# ---------------------------------------------------------------- 事件播放

func play_events() -> void:
	for event: BattleEvent in session.drain_events():
		match event.kind:
			BattleEvent.Kind.ROUND_START:
				host._refresh_turn_order_bar()
				if hud.turn_banner != null:
					hud.turn_banner.show_round(int(round(event.amount)))
			BattleEvent.Kind.TURN_START:
				host._refresh_turn_order_bar()
				var started: UnitState = scenario.unit_by_id(event.unit_id)
				if hud.turn_banner != null and started != null:
					hud.turn_banner.show_turn(scenario.name_of(event.unit_id), started.side)
			BattleEvent.Kind.ROUND_END, BattleEvent.Kind.TURN_END:
				host._refresh_turn_order_bar()
			BattleEvent.Kind.MOVED:
				# 关键：等走位动画播完，再处理同一批里的后续事件
				await host._move_view(event.unit_id)
			BattleEvent.Kind.UNIT_EVACUATED, BattleEvent.Kind.UNIT_RETREATED, \
			BattleEvent.Kind.FORCED_RETREAT:
				# 用户 2026-11-21：已撤退/被撤走的小人要从棋盘上**直接消失**
				host._remove_gone_unit(event.unit_id)
				host._refresh_view(event.unit_id)
			BattleEvent.Kind.OVERWATCH_TRIGGERED:
				await _present_overwatch_shot(event)
			BattleEvent.Kind.SHOT_RESOLVED:
				# T-106：一发一条飘字，**依次**跳（三连发 -> -4 / MISS / -6），不是合计一个数
				host._refresh_view(event.unit_id)
				if event.other_id >= 0:
					host._refresh_view(event.other_id)
				var shot_target: int = event.other_id if event.other_id >= 0 else event.unit_id
				if hud.fx != null:
					hud.fx.handle_event(event.kind, event.amount, host._world_pos_of(shot_target), event.text)
				if host._pending_enemy_target >= 0 and shot_target == host._pending_enemy_target:
					host._pending_enemy_shot_feedback = true
				if host.pacing_enabled and host.shot_popup_seconds > 0.0:
					await host.get_tree().create_timer(host.shot_popup_seconds).timeout
			BattleEvent.Kind.DAMAGE_DEALT, BattleEvent.Kind.HEDIFF_DAMAGE, BattleEvent.Kind.SHIELD_BROKEN, \
			BattleEvent.Kind.ARMOR_PIERCED, BattleEvent.Kind.UNIT_DOWNED, \
			BattleEvent.Kind.UNIT_DIED, \
			BattleEvent.Kind.OVERWATCH_SET, BattleEvent.Kind.OVERWATCH_TRIGGERED:
				host._refresh_view(event.unit_id)
				if event.other_id >= 0:
					host._refresh_view(event.other_id)
				# UI-12：飘字落在**受影响单位**身上（DAMAGE_DEALT 的 unit_id 是攻击者，other_id 才是目标）
				var affected: int = event.other_id if event.other_id >= 0 else event.unit_id
				if hud.fx != null:
					hud.fx.handle_event(event.kind, event.amount, host._world_pos_of(affected), event.text)
				# 敌方那一枪到底打中没有：命中才会有正伤害事件
				if event.kind == BattleEvent.Kind.DAMAGE_DEALT and event.amount > 0.0 \
						and host._pending_enemy_target >= 0 \
						and affected == host._pending_enemy_target:
					host._pending_enemy_hit = true


# ---------------------------------------------------------------- 开火时间轴

## 我方开火**前的表现序列**（与敌方同款，用户 2026-11-21 要求）：
##   ① 准星套在**敌方**身上（图标用 overwatch.png 红色十字）
##   ② 从我方站位拉一条虚线到敌方
##   ③ 停留 player_shot_seconds 秒
##   ④ 清掉，随后提交行动 → 结算 → 飘字落在敌方身上
##
## 监视开火的表现序列（用户 2026-11-24 指定，**缺一不可**）：
##   ① 移动者**停到**能被射击的那一格（先对齐视图，再动表现）
##   ② 敌方身上套**我方**准星（与我方开火同款 overwatch.png）
##   ③ 我方瞄准线（从来袭判定格出发，含探身箭头）+ 子弹飞出动画
##   ④ 我方头顶血条上方出现「OVERWATCH」
##   ⑤ 扣血 / MISS —— 由紧随其后的 SHOT_RESOLVED 事件逐发飘字
##   ⑥ 敌方继续行动 —— 移动被中断后由 session 自动续跑
##
## 与 present_player_shot 的区别：这里**不看 pacing**（步骤本身必须发生，只有停留时长受 pacing 影响），
## 否则 headless 下就完全测不到「表现有没有做」，而这个功能已经因为「静默生效」被用户报过一次（A-39）。
func _present_overwatch_shot(event: BattleEvent) -> void:
	var shooter: UnitState = scenario.unit_by_id(event.unit_id)
	var mover: UnitState = scenario.unit_by_id(event.other_id)
	if shooter == null or mover == null:
		return
	# ① 先让移动者的视图走到触发格（否则准星会套在他出发的那一格上）
	await host._sync_unit_positions()
	host._log_step("overwatch_hold")
	# ④ 我方头顶 OVERWATCH（与我方单位视图绑定，含血条上方位置）
	var shooter_view: UnitView = host.unit_views.view_of(shooter.unit_id)
	if shooter_view != null:
		shooter_view.show_overwatch_callout(host.overwatch_aim_seconds + 0.4)
	host._log_step("overwatch_callout")
	# ② 敌方身上出现**我方**准星（同一张 overwatch.png）
	if hud.fx != null:
		hud.fx.show_player_aim(host._world_pos_of(mover.unit_id))
	host._log_step("overwatch_aim")
	host._set_hud("监视开火：u%d 打 u%d" % [shooter.unit_id, mover.unit_id])
	# ③ 瞄准线：与真正结算**同源**的判定格（探身时线从判定格出发）
	var preview: AttackPreview = AttackPreview.compute(
		shooter, mover, scenario.main_weapon_of(shooter.unit_id), grid, balance)
	var shooter_cell: Vector2i = host._cell_of_unit(shooter.unit_id)
	var mover_cell: Vector2i = host._cell_of_unit(mover.unit_id)
	var line_from: Vector2i = board.aim_line_origin(preview, shooter_cell)
	var line_to: Vector2i = board.aim_line_target(preview, mover_cell)
	if line_from != BoardInteraction.OUT_OF_BOUNDS and line_to != BoardInteraction.OUT_OF_BOUNDS:
		board.set_aim_line(line_from, line_to)
		if line_from != shooter_cell and hud.board_view != null:
			hud.board_view.set_peek_arrow(shooter_cell, line_from)
		host._log_step("overwatch_aim_line")
	# 停留：pacing 打开时才真的等（headless 直接走完，但仍会留下上面那些步骤）
	if host.pacing_enabled:
		var delay: float = clampf(host.overwatch_line_delay, 0.0, host.overwatch_aim_seconds)
		if delay > 0.0:
			await host.get_tree().create_timer(delay).timeout
		var remain: float = host.overwatch_aim_seconds - delay
		if remain > 0.0:
			await host.get_tree().create_timer(remain).timeout
	# ③.5 子弹飞出（与普通开火同一个弹道素材）
	_fire_projectile(preview, line_from, line_to)
	host._log_step("overwatch_shot")
	# 收干净：准星/虚线/探身箭头都要清，否则会挂到下一段表现里
	if hud.fx != null:
		hud.fx.clear_enemy_aim()
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	board.set_peek_arrow(null)
	host._log_step("overwatch_clear")


## pacing_enabled=false 或 player_shot_seconds <= 0 时整段跳过且不 await（测试保持同步）。
func present_player_shot(target: UnitState, preview: AttackPreview = null) -> void:
	if not host.pacing_enabled or host.player_shot_seconds <= 0.0 or hud.fx == null:
		return
	if target == null:
		return
	var attacker: UnitState = session.current_unit()
	if attacker == null:
		return
	# ① 准星：指出「我要打谁」
	if not hud.fx.show_player_aim(host._world_pos_of(target.unit_id)):
		return
	host._log_step("player_aim")
	# ② 开火线条：从我方实际站位拉向目标（阻挡段同样标红）
	var delay: float = clampf(host.player_shot_line_delay, 0.0, host.player_shot_seconds)
	if delay > 0.0:
		await host.get_tree().create_timer(delay).timeout
	var attacker_cell: Vector2i = host._cell_of_unit(attacker.unit_id)
	var target_cell: Vector2i = host._cell_of_unit(target.unit_id)
	var line_from: Vector2i = board.aim_line_origin(preview, attacker_cell)
	var line_to: Vector2i = board.aim_line_target(preview, target_cell)
	if line_from != BoardInteraction.OUT_OF_BOUNDS and line_to != BoardInteraction.OUT_OF_BOUNDS:
		board.set_aim_line(line_from, line_to)
		if line_from != attacker_cell and hud.board_view != null:
			hud.board_view.set_peek_arrow(attacker_cell, line_from)
		host._log_step("player_aim_line")
		board.warn_if_legal_shot_shows_blocked(preview, line_from, line_to)
	# ③ 剩余停留（子弹在停留结束时才飞，见 ③.5）
	var remain: float = host.player_shot_seconds - delay
	if remain > 0.0:
		await host.get_tree().create_timer(remain).timeout
	# ③.5 停留结束，子弹飞出（UI-18）：从判定格飞向判定格，与瞄准线完全同源
	_fire_projectile(preview, line_from, line_to)
	# ④ 收干净再提交，避免虚线残留
	if hud.fx != null:
		hud.fx.clear_enemy_aim()
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	# 探身箭头也必须一起清：否则「探身射击完了、箭头还挂在棋盘上」（用户 2026-11-22 报）
	board.set_peek_arrow(null)
	host._log_step("player_aim_clear")


## 敌方开火**前的表现序列**（用户 2026-11-21 指定的顺序）：
##   ① 准星套在被瞄准的我方单位上 ② 拉敌方瞄准虚线 ③ 等待 ④ 清掉后由推进循环结算
##
## 这些都发生在「行动已 submit、尚未 advance」之间，所以是真正的**开火前**。
func present_enemy_shot() -> void:
	if host.enemy_aim_seconds <= 0.0 or hud.fx == null or ai_source == null:
		return
	var decision: AiDecision = ai_source.last_decision
	if decision == null or decision.kind != AiDecision.Kind.ATTACK:
		return
	var target_id: int = decision.target_unit_id
	var attacker: UnitState = session.current_unit()
	if attacker == null or target_id < 0:
		return
	# ① 准星：先让玩家看到「谁要被打了」
	if not hud.fx.show_enemy_aim(host._world_pos_of(target_id)):
		return
	host._log_step("enemy_aim")
	host._pending_enemy_target = target_id
	host._pending_enemy_hit = false
	host._pending_enemy_shot_feedback = false
	# ② 敌方瞄准虚线：从敌方实际站位拉到我方单位（阻挡段同样标红）
	var delay: float = clampf(host.enemy_aim_line_delay, 0.0, host.enemy_aim_seconds)
	if delay > 0.0:
		await host.get_tree().create_timer(delay).timeout
	var attacker_cell: Vector2i = host._cell_of_unit(attacker.unit_id)
	var target_cell: Vector2i = host._cell_of_unit(target_id)
	# 探身时线从**判定格**出发（否则会出现「红线却打中」）
	var enemy_preview: AttackPreview = null
	var target_unit: UnitState = scenario.unit_by_id(target_id)
	if target_unit != null:
		enemy_preview = AttackPreview.compute(
			attacker, target_unit, scenario.main_weapon_of(attacker.unit_id), grid, balance)
	var line_from: Vector2i = board.aim_line_origin(enemy_preview, attacker_cell)
	var line_to: Vector2i = board.aim_line_target(enemy_preview, target_cell)
	if line_from != BoardInteraction.OUT_OF_BOUNDS and line_to != BoardInteraction.OUT_OF_BOUNDS:
		board.set_aim_line(line_from, line_to)
		if line_from != attacker_cell and hud.board_view != null:
			# 敌方探身：用同一根箭头表示「他往哪一侧探出去打」
			hud.board_view.set_peek_arrow(attacker_cell, line_from)
		host._log_step("enemy_aim_line")
		board.warn_if_legal_shot_shows_blocked(enemy_preview, line_from, line_to)
	# ③ 剩余时间：让准星与虚线一起停留，够看清（子弹见 ③.5）
	var remain: float = host.enemy_aim_seconds - delay
	if remain > 0.0:
		await host.get_tree().create_timer(remain).timeout
	# ③.5 子弹飞出（UI-18）：敌我同款
	_fire_projectile(enemy_preview, line_from, line_to)
	# ④ 收干净再结算（否则虚线会残留到下一段表现里）
	if hud.fx != null:
		hud.fx.clear_enemy_aim()
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	# 同上：敌方开火的动作线（含探身箭头）也要收干净
	board.set_peek_arrow(null)
	host._log_step("enemy_aim_clear")


## UI-18：把武器定义里的弹道素材打出去。
## 素材为空（近战/无需弹道）或缺失时静默跳过 —— 表现层必须能优雅降级。
func _fire_projectile(preview: AttackPreview, from_cell: Vector2i, to_cell: Vector2i) -> void:
	if hud.fx == null or preview == null:
		return
	if preview.is_melee or preview.projectile_path.is_empty():
		return
	if from_cell == BoardInteraction.OUT_OF_BOUNDS or to_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	hud.fx.spawn_projectile(
		BoardInteraction.cell_center(from_cell), BoardInteraction.cell_center(to_cell),
		preview.projectile_path)


## 敌方那一枪结算完后调用：没打中（或 0 伤害）就补一个 MISS，
## 避免「准星出现了、却什么都没发生」这种更难看的情况。
func finish_enemy_shot(hit: bool) -> void:
	if host._pending_enemy_target < 0:
		return
	# T-106：已经有逐发反馈（每发都会出一条 SHOT_RESOLVED）时不再补兜底 MISS，避免重复
	if not hit and not host._pending_enemy_shot_feedback and hud.fx != null:
		hud.fx.spawn_miss(host._world_pos_of(host._pending_enemy_target))
	host._pending_enemy_target = -1
	host._pending_enemy_hit = false
	host._pending_enemy_shot_feedback = false
