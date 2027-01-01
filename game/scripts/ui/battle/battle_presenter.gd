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

const SlamStrikeActionClass = preload("res://scripts/core/slam_strike_action.gd")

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
## 开火时间轴（S2-2 拆出；presenter 只转发）
var shots: ShotPresentation = null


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
	shots = ShotPresentation.new()
	shots.setup(host, session, scenario, grid, balance, board, hud, ai_source)


# ---------------------------------------------------------------- 推进

## 推进**一轮**：一直跑到「轮到某个我方单位且等输入」为止，期间 AI 单位自己行动。
##
## ⚠️ 本函数**不是**入口：唯一入口是 `BattleDriver.kick()`（A-43）。
## 并行保护、防重入、latch 全部由 driver 负责 —— 本函数只负责「跑一轮」这一件事。
func advance_once() -> void:
	# 注意：**不要**在这里清 input_unit_id。过渡期间玩家点的「结束回合」要绑定的仍是
	# 画面上那个单位（它可能已经结束回合了 -> 会被当过期请求丢弃，不会吃掉下一个单位）。
	# 清空/改写只发生在 begin_player_turn（新回合开始）。
	await _advance_impl()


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
			# 战斗结束：欠账全部作废（否则残留的「可额外追击」会留在面板上，像卡住）
			for unit: UnitState in scenario.units:
				unit.clear_combo_shots()
			host._refresh_info_panel()
			await host._sync_unit_positions()
			host._refresh_top_bar(session.current_unit())
			# 死亡/撤离发生在 session.advance() 内部，而上面的同步是在推进**之前**做的；
			# 这里必须再同步一次，否则刚死掉的单位还留在屏幕上（头顶倒计时数字残留 = 2026-12-13 真机报障）
			host._sync_gone_units()
			host._sync_view()
			await host._sync_unit_positions()
			# 结束表现**按关卡类型分派**（唯一入口）：营救型出结算页（成绩/评价/继续/重玩），
			# 其它类型才弹胜负横幅。以前这里无条件弹横幅，营救关满档后卡在「胜利」横幅上出不去。
			if host._present_clear_result():
				return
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
		# 翔坠二段：非玩家手操（AI 控制玩家 / 敌方 / 特训白名单外自动跳过）也必须自动落地，
		# 不允许因为“没有可攻击敌人/无人选择”把二段吞掉或卡住飞行状态。
		if actor.has_delayed_strike() and (actor.side != UnitState.Side.PLAYER or host.ai_controls_player \
				or not session.is_player_controlled(actor.unit_id)):
			var pending_land: Dictionary = actor.delayed_strike()
			var origin_land: Vector2i = grid.get_cell_of(actor.unit_id)
			if origin_land.x < 0:
				session.end_turn()
				continue
			var landing: Vector2i = SlamStrikeActionClass.auto_landing_cell(
				origin_land, float(pending_land.get("radius", 0.0)), session.units, session.targets, grid)
			var land_action = SlamStrikeActionClass.new(
				actor, landing, session.units, session.targets, grid, balance, session.event_sink())
			if not session.submit(land_action):
				session.end_turn()
			continue
		# 特训白名单：没被选中的我方单位自动跳过回合（玩家无法操作其他民兵）
		if actor.side == UnitState.Side.PLAYER and not session.is_player_controlled(actor.unit_id):
			session.end_turn()
			continue
		if actor.side == UnitState.Side.PLAYER and not host.ai_controls_player:
			# 过期请求（点的时候是上一个单位）先丢掉：它只能结束那个单位，不能结束别人。
			if player_source.is_end_requested() and not player_source.end_requested_for(actor.unit_id):
				player_source.clear_end_request()
			# 玩家有排队的意图（待提交行动 / 请求结束回合）→ **必须在这里交给 session**，
			# 否则意图只会躺在 PlayerActionSource 里，单位永远不动（UI-04b 的 bug 就出在这）。
			if player_source.has_pending_action() or player_source.end_requested_for(actor.unit_id):
				var submitted: bool = player_source.submit_next(session, scenario, host.pathfinder)
				# 玩家的一次开火到这里就「演出 + 提交」完毕：门禁**在此释放**。
				# 不能等到 `_advance_until_player_turn()` 返回（那要等整个敌方回合）——
				# 否则敌方回合里玩家连点单位查看都会被当成「上一枪还在演出中」。
				host.end_fire_presentation()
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
		# 敌方/玩家 AI：门由决策层的 OPEN_DOOR 提出，这里不做额外的门预判，
		# 避免「表现层偷偷帮 AI 开门」造成两条门真相。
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
## 若该单位有待结算的翔坠（delayed_strike）：不自动结算，而是进入落点选择（绿色虚线）。
func begin_player_turn(actor: UnitState) -> void:
	if actor == null:
		return
	host.input_unit_id = actor.unit_id   # 界面从此「在等这个单位输入」
	# 进入战斗流程（第一个我方回合）：第 1 波 trigger=flow_start 在这里入场
	host._notify_flow_started()
	# 翔坠二段：必须在绿色虚线落点里点选（无目标/无敌人也不自动吞掉）
	if actor.has_delayed_strike():
		host._begin_slam_landing(actor)
		print("[Innertest] 轮到我方 u%d：翔坠等待落点选择（半径 %.2f）" % [
			actor.unit_id, float(actor.delayed_strike().get("radius", 0.0))])
		return
	selection.pick_unit(actor)
	host._recompute_move_range(actor)
	host._refresh_skill_bar(actor)
	host._refresh_top_bar(actor)
	host._refresh_info_panel()
	host._refresh_undo_button()
	var combo_hint: String = ""
	if actor.has_combo_shot():
		# 这是「回合看起来没结束」的唯一原因：AP 已耗尽，但还欠一次 0 AP 连击（R-10）。
		# 必须把两个选项都说出来，否则玩家以为是卡死（用户 2026-11-24 第三次报）。
		combo_hint = "AP 已耗尽，但还有一次连击机会：点敌人再打一发（0 AP）；或点「结束回合」放弃"
	host._set_hud("我方 u%d 的回合，AP %d，速度 %d%s" % [
		actor.unit_id, actor.get_ap(),
		actor.attributes.get_final_int(AttributeSet.SPEED), combo_hint])
	host._sync_view()
	# headless 冒烟验证用：能打印出这行就说明「推进到玩家回合」这条链是通的
	print("[Innertest] 轮到我方 u%d（AP %d，可达格 %d）" % [
		actor.unit_id, actor.get_ap(), 0 if host.move_range == null else host.move_range.count()])


## 技能 id → 显示名：① 角色自带技能（CharacterSkill.display_name）；
## ② 装备授予的技能（grants 的 label，如 绷带 →「使用绷带」）；都没有就退回 id。
func _skill_display_name(unit_id: int, skill_id: String) -> String:
	var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
	if unit != null:
		for raw: Variant in scenario.character_skills_of(unit_id):
			var skill: CharacterSkill = raw as CharacterSkill
			if skill != null and str(skill.id) == skill_id:
				return skill.display_name
		var grant: Dictionary = unit.skill_grants().get(StringName(skill_id), {})
		var label: String = str(grant.get("label", ""))
		if not label.is_empty():
			return label
	return skill_id


# ---------------------------------------------------------------- 事件播放

## 重要战斗事件的统一控制台日志（用户 2026-12-21：灼烧/反击/爆炸等伤害没有 log 是严重漏记）。
## 所有来源（攻击/技能/区域/反击/Hediff）都经同一事件队列 → 这里统一记录，不在各动作里零散补 print。
func _log_battle_event(event: BattleEvent) -> void:
	if event == null:
		return
	match event.kind:
		BattleEvent.Kind.ROUND_START, BattleEvent.Kind.ROUND_END, \
		BattleEvent.Kind.TURN_START, BattleEvent.Kind.TURN_END, \
		BattleEvent.Kind.MOVED, BattleEvent.Kind.OVERWATCH_SET, BattleEvent.Kind.LINE_TRIGGER:
			return
	var tag_text: String = " tag=%s" % event.tag if not event.tag.is_empty() else ""
	print("[战报] %s%s" % [event.describe(), tag_text])


func play_events() -> void:
	for event: BattleEvent in session.drain_events():
		_log_battle_event(event)
		# 数据驱动特效规则（skill_effects.json 的 _event_rules）：只读事件，不改战斗状态。
		host._fx_on_event(event)
		match event.kind:
			BattleEvent.Kind.SKILL_USED:
				# 任何单位使用技能：小人头上飘蓝字「技能：【名字】」（飘字层，一过性）。
				# 事件由 BattleSession.submit 发（玩家点击与 AI 决策同一入口）；这里只负责把 id 说成人话。
				if hud.float_text != null:
					hud.float_text.on_event(event.kind, 0.0, host._world_pos_of(event.unit_id),
						_skill_display_name(event.unit_id, event.text))
			BattleEvent.Kind.VALUABLE_DESTROYED:
				# 第六章作乱：高价值物品被打碎 → 弹窗「你砸了什么」（表现层非阻塞队列）
				host._on_valuable_destroyed(event)
			BattleEvent.Kind.ROUND_START:
				host._refresh_turn_order_bar()
				# 新回合：给所有敌人算一次「下一手」图标（玩家先看到，再看它执行）
				host._refresh_enemy_intent_icons()
				# 救援关：幸存者可能刚在回合交界处死光 -> 该结算了
				host._evaluate_rescue_result()
				if hud.turn_banner != null:
					hud.turn_banner.show_round(int(round(event.amount)))
			BattleEvent.Kind.TURN_START:
				host._refresh_turn_order_bar()
				var started: UnitState = scenario.unit_by_id(event.unit_id)
				if hud.turn_banner != null and started != null:
					hud.turn_banner.show_turn(scenario.name_of(event.unit_id), started.side)
				if started != null:
					# 回合开始会移回合类 hediff（如【被困网中】整回合解网）：刷新视图让覆盖层随 hediff 一起消失
					host._refresh_view(started.unit_id)
					# 我方行动完之后，镜头先停 1 秒再切到下一个人（用户 2026-12-06）
					host._focus_camera_on_turn(started, host.camera_delay_for_next_turn())
					host.note_turn_end_side(-1)
					# 轮到自己时按当前局面重算意图：公示的计划必须和它**即将做**的事一致
					# （回合开始时算的计划会因为别人移动/死亡而过期，用户 2026-12-05：显示的意图和实际不符）
					if started.side == UnitState.Side.ENEMY:
						# 轮到它了：按当前局面重算它的「下一手」图标
						host._update_enemy_intent_icon(started.unit_id)
			BattleEvent.Kind.ROUND_END, BattleEvent.Kind.TURN_END:
				host._refresh_turn_order_bar()
				# 敌人回合结束：它的意图立刻清掉（用户口径：行动后立刻清，不等下回合）
				if event.kind == BattleEvent.Kind.TURN_END:
					# 这一回合结束：它的意图图标清空（用户 2026-12-06 口径）
					host._clear_enemy_intent_icon(event.unit_id)
					var ended: UnitState = scenario.unit_by_id(event.unit_id)
					if ended != null:
						host.note_turn_end_side(ended.side)
			BattleEvent.Kind.ACTION_PERFORMED:
				# 敌人刚做完一个动作：立刻按剩余 AP 重算它的意图（用完了就清掉）；
				# 玩家刚行动完：只重算「目标已经失效」的那几个敌人。
				# 被动到的单位（other_id）必须重画：与海为敌让被心控的敌人自杀时，
				# 受害者的视图不刷新就会停在旧画面（真机 2026-12-05：8/8 的活人身上盖着红叉）
				if event.other_id >= 0:
					host._refresh_view(event.other_id)
				var actor_after: UnitState = scenario.unit_by_id(event.unit_id)
				if actor_after != null and actor_after.side == UnitState.Side.ENEMY:
					# 做完一手：图标换成它的「下一手」
					host._update_enemy_intent_icon(event.unit_id)
			BattleEvent.Kind.MOVED:
				# 移动本身不发 ACTION_PERFORMED。这里**先**重算意图、再播走位动画：
				# 动画期间格子已经变了，晚一步重算就会有一小段「虚线还挂在旧格子」的观感
				# （真机 2026-12-05 截图：虚线起点不在敌人脚下）。
				# 关键：等走位动画播完，再处理同一批里的后续事件
				await host._move_view(event.unit_id)
				# 传送型移动（翔闪 / 来去无踪）：寻路缓存按新位置整体重建（AStar 占用是缓存的）
				if event.text == "blink" or event.text == "vanishing":
					host._rebuild_pathfinder()
				# 走位动画结束：移动期间循环的特效（大风车）收掉。
				host._fx_stop_travel_loop(event.unit_id)
				# 动画结束后格子才是最终格，此时按新格子重算意图（走位期间那条计划已经清掉）
				var moved_unit: UnitState = scenario.unit_by_id(event.unit_id)
				if moved_unit != null and moved_unit.side == UnitState.Side.ENEMY:
					# 走完这一手：图标换成它的「下一手」
					host._update_enemy_intent_icon(event.unit_id)
			BattleEvent.Kind.UNIT_EVACUATED, BattleEvent.Kind.UNIT_RETREATED, \
			BattleEvent.Kind.FORCED_RETREAT:
				# 契约：死亡**或离场**都要清空意图图标（用户在 2026-12-06 口径里点名「离场」）。
				# 只把视图删掉是不够的：icons 字典还留着它，而 `ensure_missing` 只补「缺的」，
				# 这份陈旧图标永远不会被清掉，`enemy_intent_icon_of()` 会谎报一个已离场的单位。
				# 先清图标再删视图（视图还活着时才能把图标收干净）。
				host._clear_enemy_intent_icon(event.unit_id)
				# 用户 2026-11-21：已撤退/被撤走的小人要从棋盘上**直接消失**
				host._remove_gone_unit(event.unit_id)
				host._refresh_view(event.unit_id)
			BattleEvent.Kind.REVEALED:
				# 幽灵隐现被解除：虚化 → 实体，重画该单位（逻辑 can_be_targeted 已恢复）。
				host._refresh_view(event.unit_id)
			BattleEvent.Kind.OVERWATCH_TRIGGERED:
				await present_overwatch(event)
			BattleEvent.Kind.SHOT_RESOLVED:
				# T-106：一发一条飘字，**依次**跳（三连发 -> -4 / MISS / -6），不是合计一个数
				host._refresh_view(event.unit_id)
				if event.other_id >= 0:
					host._refresh_view(event.other_id)
				var shot_target: int = event.other_id if event.other_id >= 0 else event.unit_id
				if hud.float_text != null:
					hud.float_text.on_event(event.kind, event.amount, host._world_pos_of(shot_target), event.text)
				if host._pending_enemy_target >= 0 and shot_target == host._pending_enemy_target:
					host._pending_enemy_shot_feedback = true
				if host.pacing_enabled and host.shot_popup_seconds > 0.0:
					await host.get_tree().create_timer(host.shot_popup_seconds).timeout
			BattleEvent.Kind.HEALED:
				# 治疗必须「看得见」：刷新被治疗者的视图 + 跳 +N。
				# 以前这个事件发出来**没有任何分支处理**（用户 2026-11-24 第四次报「AP 消耗了但没加血」：
				# 逻辑其实加了，但视图不重绘、也没有飘字，玩家看到的就是没加血）。
				host._refresh_view(event.other_id)
				if hud.float_text != null:
					hud.float_text.on_event(event.kind, event.amount, host._world_pos_of(event.other_id), event.text)
				# 被治疗的是当前行动者时，左上角血条与右侧面板也要立刻更新
				var current: UnitState = session.current_unit()
				if current != null and current.unit_id == event.other_id:
					host._refresh_top_bar(current)
					host._refresh_info_panel()
				print("[治疗] u%d 回复 %d HP -> %d/%d" % [
					event.other_id, int(round(event.amount)),
					(scenario.unit_by_id(event.other_id).get_hp() if scenario.unit_by_id(event.other_id) != null else -1),
					(scenario.unit_by_id(event.other_id).get_max_hp() if scenario.unit_by_id(event.other_id) != null else -1)])
			BattleEvent.Kind.DAMAGE_DEALT, BattleEvent.Kind.HEDIFF_DAMAGE, BattleEvent.Kind.SHIELD_BROKEN, \
			BattleEvent.Kind.SHIELD_DAMAGED, BattleEvent.Kind.ARMOR_PIERCED, BattleEvent.Kind.ARMOR_BLOCKED, \
			BattleEvent.Kind.UNIT_DOWNED, BattleEvent.Kind.UNIT_DIED, \
			BattleEvent.Kind.OVERWATCH_SET, BattleEvent.Kind.OVERWATCH_TRIGGERED:
				host._refresh_view(event.unit_id)
				if event.kind == BattleEvent.Kind.UNIT_DIED:
					host._clear_enemy_intent_icon(event.unit_id)
				if event.other_id >= 0:
					host._refresh_view(event.other_id)
				# UI-12：飘字落在**受影响单位**身上（DAMAGE_DEALT 的 unit_id 是攻击者，other_id 才是目标）
				var affected: int = event.other_id if event.other_id >= 0 else event.unit_id
				if hud.float_text != null:
					hud.float_text.on_event(event.kind, event.amount, host._world_pos_of(affected), event.text)
				# 敌方那一枪到底打中没有：命中才会有正伤害事件
				if (event.kind == BattleEvent.Kind.DAMAGE_DEALT and event.amount > 0.0 \
						or event.kind == BattleEvent.Kind.ARMOR_BLOCKED) \
						and host._pending_enemy_target >= 0 \
						and affected == host._pending_enemy_target:
					host._pending_enemy_hit = true
				# 颅具链枷：每段连接特效完整循环 1 遍后再播下一段（flail:1..N 逐段事件）。
				# 不等待会把 N 个连接节点在同一帧叠在一起，看起来只播了一次（2026-12-27 用户报障）。
				if event.kind == BattleEvent.Kind.DAMAGE_DEALT and event.text.begins_with("flail:") \
						and host.pacing_enabled and host.flail_segment_fx_seconds > 0.0:
					await host.get_tree().create_timer(host.flail_segment_fx_seconds).timeout



# ---------------------------------------------------------------- 开火时间轴（转发给 ShotPresentation）

## 我方开火前的表现序列（准星 -> 瞄准线 -> 子弹）。
func present_player_shot(target: UnitState, preview: AttackPreview = null) -> void:
	await shots.present_player_shot(target, preview)


## 敌方开火前的表现序列。
func present_enemy_shot() -> void:
	await shots.present_enemy_shot()


## 监视开火的表现序列（6 步缺一不可，A-40）。
func present_overwatch(event: BattleEvent) -> void:
	await shots.present_overwatch(event)


## UI-18：把弹道打出去（转给 ShotPresentation；近战/无弹道素材时静默跳过）。
func fire_projectile(preview: AttackPreview, from_cell: Vector2i, to_cell: Vector2i) -> void:
	shots.fire_projectile(preview, from_cell, to_cell)


## 敌方那一枪结算完后补 MISS（转给 ShotPresentation）。
func finish_enemy_shot(hit: bool) -> void:
	shots.finish_enemy_shot(hit)
