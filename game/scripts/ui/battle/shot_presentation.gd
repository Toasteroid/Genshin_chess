class_name ShotPresentation
extends RefCounted
## 表现层：**开火时间轴**（S2-2 从 BattlePresenter 拆出）。
##
## 三段时间轴：我方开火 / 敌方开火 / 监视开火。共同结构：
##   ① 准星套在目标身上 ② 拉瞄准虚线（探身时从判定格出发 + 探身箭头）
##   ③ 停留（pacing 决定时长）④ 子弹飞出 ⑤ 收干净，随后由 SHOT_RESOLVED 逐发飘字。
##
## 为什么单独一块：这是「唯一需要关心先后顺序」的表现，且是全项目 await 最密集处；
## 与推进（BattleDriver/Presenter）分开后，两边可以各自被测、各自演进。
##
## 约定：可调节奏（pacing_enabled / *_seconds / presentation_log / _pending_enemy_*）住在宿主上，
## 本模块每次现读现写 —— 测试中途改它们立刻生效（A-39 / A-40）。
##
## 不做什么：不决策、不改逻辑状态、不自己结算（只负责表现与等待）。

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var balance: CombatBalance = null
var board: BattleBoardPresenter = null
var hud: BattleHud = null
## 敌方开火表现需要读 AI 的决策（LAST_DECISION 里的目标）
var ai_source: AiActionSource = null


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_balance: CombatBalance,
		p_board: BattleBoardPresenter, p_hud: BattleHud,
		p_ai_source: AiActionSource = null) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	balance = p_balance
	board = p_board
	hud = p_hud
	ai_source = p_ai_source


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
func present_overwatch(event: BattleEvent) -> void:
	var shooter: UnitState = scenario.unit_by_id(event.unit_id)
	var mover: UnitState = scenario.unit_by_id(event.other_id)
	if shooter == null or mover == null:
		return
	if host.unit_views != null:
		host.unit_views.face_toward_cell(shooter.unit_id, host._cell_of_unit(mover.unit_id))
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
	fire_projectile(preview, line_from, line_to)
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
	fire_projectile(preview, line_from, line_to)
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
	if ai_source == null:
		return
	var decision: AiDecision = ai_source.last_decision
	if decision == null or decision.kind != AiDecision.Kind.ATTACK:
		return
	var target_id: int = decision.target_unit_id
	var attacker: UnitState = session.current_unit()
	if attacker == null or target_id < 0:
		return
	# 敌方开火也先转向目标（与 pacing 无关；这是战斗表现的一部分）
	if host.unit_views != null:
		host.unit_views.face_toward_cell(attacker.unit_id, host._cell_of_unit(target_id))
	if host.enemy_aim_seconds <= 0.0 or hud.fx == null:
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
	fire_projectile(enemy_preview, line_from, line_to)
	# ④ 收干净再结算（否则虚线会残留到下一段表现里）
	if hud.fx != null:
		hud.fx.clear_enemy_aim()
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	# 同上：敌方开火的动作线（含探身箭头）也要收干净
	board.set_peek_arrow(null)
	host._log_step("enemy_aim_clear")


## UI-18：把武器定义里的弹道素材打出去。
## 素材为空（近战/无需弹道）或缺失时静默跳过 —— 表现层必须能优雅降级。
func fire_projectile(preview: AttackPreview, from_cell: Vector2i, to_cell: Vector2i) -> void:
	if hud.fx == null or preview == null:
		return
	if preview.is_melee or preview.projectile_path.is_empty():
		return
	if from_cell == BoardInteraction.OUT_OF_BOUNDS or to_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	# 子弹从**枪口**出发（用户 2026-11-24）：小人手上的武器内容右缘中点，按 rot 旋转。
	# 拿不到枪口（没武器 / 没视图）时退回格子中心，表现层优雅降级。
	var from_pos: Vector2 = host._muzzle_pos_of(preview.attacker_id)
	if from_pos == Vector2.ZERO:
		from_pos = BoardInteraction.cell_center(from_cell)
	hud.fx.spawn_projectile(
		from_pos, BoardInteraction.cell_center(to_cell),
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

