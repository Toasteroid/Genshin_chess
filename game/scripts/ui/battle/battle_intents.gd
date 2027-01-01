class_name BattleIntents
extends RefCounted
## 表现层：把「玩家的意图」翻译成**逻辑层的行动**（点击 / 技能按钮 / 结束回合 / 悔棋）。
##
## 为什么单独一个模块（TECH-01）：每张地图都要能走、能打、能悔棋，这段逻辑与关卡无关；
## 而它也是**唯一把 UI 输入翻译成 BattleAction 的地方**，单独一处才好守「先验后扣、不改状态」。
##
## 约定：
##   - 逻辑状态的修改一律交给 MoveCommit / AttackCommit / SkillCommit / UndoMoveAction；
##   - 表现层的复合动作（清选中、推进、日志）通过宿主 facade 调用（host._clear_selection 等）；
##   - 悔棋记录由 battle_undo_controller.gd 持有（它是「玩家意图的上下文」，不是棋盘状态）。
##
## 不做什么：不算公式、不直接改 UnitState/GridState、不 await 动画（只 await 宿主推进）。

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var pathfinder: BattlePathfinder = null
var balance: CombatBalance = null
var selection: SelectionState = null
var player_source: PlayerActionSource = null
var board: BattleBoardPresenter = null
var hud: BattleHud = null
var hediff_registry: HediffRegistry = null
var undo: BattleUndoController = null
const BattleSkillCasterClass = preload("res://scripts/ui/battle/battle_skill_caster.gd")
const BattleTargetIntentsClass = preload("res://scripts/ui/battle/battle_target_intents.gd")
var skill_caster = null
var target_intents = null
## 靶子瞄准：第一次左键只瞄准（不消耗 AP、不销毁靶子），第二次才开火

## 本轮玩家真正左键点过的单位（自动选中不算；靶场教学要求「先点阿廖莎」）
## 角色技能 effect → 处理函数注册表（AGENTS §13.6：UI 不做逐技能分支）
## 值 = {"handler": Callable(caster, chosen, cell, target), "needs_target": bool}
var skill_effect_handlers: Dictionary = {}
## 单向下报给剧本：已进入主/副武器目标选择（剧本只读，不反向依赖）
var on_aim_armed: Callable = Callable()


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_pathfinder: BattlePathfinder, p_balance: CombatBalance,
		p_selection: SelectionState, p_player_source: PlayerActionSource,
		p_board: BattleBoardPresenter, p_hud: BattleHud,
		p_hediff_registry: HediffRegistry, p_undo: BattleUndoController) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	pathfinder = p_pathfinder
	balance = p_balance
	selection = p_selection
	player_source = p_player_source
	board = p_board
	hud = p_hud
	hediff_registry = p_hediff_registry
	undo = p_undo
	_build_skill_effect_handlers()
	skill_caster = BattleSkillCasterClass.new()
	skill_caster.setup(host, session, scenario, grid, balance, selection,
		player_source, hud, hediff_registry)
	skill_caster.on_shot_fired = on_shot_fired
	target_intents = BattleTargetIntentsClass.new()
	target_intents.setup(host, session, scenario, grid, balance, selection,
		player_source, board, hud)
	target_intents.on_shot_fired = on_shot_fired


## 场景输入统一入口：悬停高亮 / 右键或 Esc 结束回合 / 左键点击。
## 屏幕坐标 → 世界坐标的换算是纯表现层的事，所以 camera 从外面传进来。
## 演出输入锁（用户口径 2026-12-05）：演出期间玩家只能看着。
## 统一在这里拦所有玩家操作入口，被拦下必须留痕（AGENTS §11 禁止静默失败）。
func _locked(scope: String) -> bool:
	if host == null or not host.input_locked:
		return false
	Reject.warn(scope, "演出中不能操作", "")
	return true


## 开火演出门禁：准星 → 瞄准线 → 停留 → 子弹 → 结算 是**一次开火的完整生命周期**。
## 这期间再点/再按键，会再造一条弹道、或把过期意图排进行动栈
## （用户 2026-12-07 报「先后两枚子弹、伤害不变」）。鼠标移动不拦（只影响高亮）。
## 被拦下的按键/点击必须留痕（AGENTS §11）。
func _blocked_by_fire_presentation(event: InputEvent) -> bool:
	if host == null or not host.is_fire_in_flight():
		return false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		Reject.warn("开火演出", "上一枪还在演出中，这次点击没有生效", "")
		if hud != null:
			hud.set_hud("上一枪还在演出中：等子弹打完再操作")
	elif event is InputEventKey and (event as InputEventKey).pressed \
			and not (event as InputEventKey).echo:
		Reject.warn("开火演出", "上一枪还在演出中，这次按键没有生效",
			str((event as InputEventKey).keycode))
		if hud != null:
			hud.set_hud("上一枪还在演出中：等子弹打完再操作")
	return true


## 技能 effect 注册表：新机制只加一行登记 + 一个处理函数（AGENTS §13.6）。
func _build_skill_effect_handlers() -> void:
	skill_effect_handlers = {
		"headhunt": {"handler": _cast_headhunt_skill, "needs_target": false},
		"splitter": {"handler": _cast_splitter_skill, "needs_target": true},
		"flail": {"handler": _cast_flail_skill, "needs_target": true},
		"control": {"handler": _cast_control_skill, "needs_target": true},
		"shield_bash": {"handler": _cast_shield_bash_skill, "needs_target": true},
		"rocket_burst": {"handler": _cast_rocket_burst_skill, "needs_target": true},
		"area_strike": {"handler": _cast_area_strike_skill, "needs_target": true},
		"carry": {"handler": _cast_carry_skill, "needs_target": true},
		"crowbar": {"handler": _cast_crowbar_skill, "needs_target": true},
		"middle_finger": {"handler": _cast_middle_finger_skill, "needs_target": true},
		"net": {"handler": _cast_net_skill, "needs_target": true},
		"rob": {"handler": _cast_rob_skill, "needs_target": true},
		"vanishing": {"handler": _cast_vanishing_skill, "needs_target": true},
		# 第六章作乱：可破坏道具选格（目标单位为空，needs_target=false）
		"target_destroy": {"handler": _cast_target_destroy_skill, "needs_target": false},
	}


## 枭首：点尸体格（没有目标单位）
func _cast_headhunt_skill(caster: UnitState, chosen: CharacterSkill, cell: Vector2i,
		_target: UnitState) -> void:
	skill_caster.cast_headhunt(caster, chosen, cell)


func _cast_splitter_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_splitter(caster, target, chosen)


func _cast_flail_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_flail(caster, target, chosen)


## 抱起：点中倒地的幸存者就抱起来（0 AP，不结束回合）
func _cast_carry_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_carry_target(caster, chosen, target)


func _cast_crowbar_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_crowbar(caster, chosen, target)


func _cast_middle_finger_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_middle_finger(caster, chosen, target)


func _cast_net_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_net_target(caster, chosen, target)


func _cast_rob_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_rob(caster, chosen, target)


func _cast_vanishing_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_vanishing(caster, chosen, target)


func _cast_target_destroy_skill(caster: UnitState, chosen: CharacterSkill, cell: Vector2i,
		_target: UnitState) -> void:
	skill_caster.cast_target_destroy(caster, chosen, cell)


func _cast_control_skill(_caster: UnitState, _chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	var was_selected: bool = selection.pending_targets.has(target.unit_id)
	var before: int = selection.pending_targets.size()
	var count: int = selection.toggle_skill_target(target.unit_id)
	# 已选满时再点未选中的第 4 个敌人：拒绝并提示，不改变已选（用户 2026-12-28 确认）
	if not was_selected and count == before and selection.pending_skill_max_targets > 0 \
			and selection.pending_targets.size() >= selection.pending_skill_max_targets:
		var msg: String = "最多选择 %d 名敌人" % selection.pending_skill_max_targets
		hud.set_hud(msg)
		Reject.warn("技能", msg, "target=u%d" % target.unit_id)
		host._sync_view()
		return
	hud.set_hud("已选 %d/%d 名敌人：再次点技能确认，右键取消" % [count, selection.pending_skill_max_targets])
	host._sync_view()


## 受控敌方技能的选目标处理：与玩家技能走同一套注册表 + 同一套 Action，不新增第二入口。
func _cast_shield_bash_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_shield_bash(caster, chosen, target)


func _cast_rocket_burst_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_rocket_burst(caster, chosen, target)


func _cast_area_strike_skill(caster: UnitState, chosen: CharacterSkill, _cell: Vector2i,
		target: UnitState) -> void:
	skill_caster.cast_area_strike(caster, chosen, target)


## 处理「技能选目标」的一次落点。尸体格（枭首）没有目标单位，单独走分支。
## 抽成公开方法：既能被 on_input 调用，也能被测试直接驱动。
func handle_skill_target(cell: Vector2i, unit_id: int) -> void:
	if _inspect_only_active():
		_reject_inspect("技能目标")
		return
	var caster: UnitState = scenario.unit_by_id(selection.selected_unit_id) if scenario != null else null
	if caster == null:
		caster = session.current_unit()
	var chosen: CharacterSkill = _character_skill_of(caster, selection.pending_skill_id)
	if caster == null or chosen == null:
		Reject.warn("技能", "技能目标失效", str(unit_id))
		host._clear_selection()
		return
	# effect → 处理函数只查注册表（AGENTS §13.6）：新技能 = 加一行登记 + 一个函数，
	# 不再往这里追加 if/elif。needs_target=false 的技能（枭首打尸体格）不走「目标必须存在」校验。
	var entry: Dictionary = skill_effect_handlers.get(chosen.effect, {})
	var handler: Variant = entry.get("handler", null)
	if not (handler is Callable):
		Reject.warn("技能", "技能机制未实现：%s" % chosen.effect, str(chosen.id))
		hud.set_hud("技能机制未实现：%s" % chosen.effect)
		host._clear_selection()
		return
	var target: UnitState = scenario.unit_by_id(unit_id)
	if bool(entry.get("needs_target", true)) and target == null:
		Reject.warn("技能", "技能目标失效", str(unit_id))
		host._clear_selection()
		return
	(handler as Callable).call(caster, chosen, cell, target)


## 查看单位模式（只读）：所有战斗操作入口的统一闸门（棋盘点击走查看，不触发移动/攻击/选择）。
func _inspect_only_active() -> bool:
	return host != null and host.has_method("is_inspect_mode_active") and host.is_inspect_mode_active()


func _reject_inspect(scope: String) -> bool:
	if not _inspect_only_active():
		return false
	Reject.warn("查看模式", "查看模式下只读，不能执行战斗操作（%s）" % scope)
	if hud != null:
		hud.set_hud("查看单位：只读查看中（Esc 或再点「查看单位」退出后继续操作）")
	return true


func on_input(event: InputEvent, camera: Camera2D) -> void:
	# 查看单位模式：面板/棋盘输入由 BattleScene 的查看分支处理；直接调用意图层也不得执行战斗动作
	if _inspect_only_active():
		return
	# 演出输入锁：玩家的键鼠输入一律不生效（AI/剧本推进不经过这里）
	if host != null and host.input_locked:
		# 演出期间玩家只能看着，但**拦下必须留痕**（AGENTS §11）：
		# 键盘与鼠标按下都记；鼠标移动不记（否则每帧一条，日志会被刷爆）。
		if event is InputEventKey and (event as InputEventKey).pressed \
				and not (event as InputEventKey).echo:
			Reject.warn("按键", "演出中不能操作", str((event as InputEventKey).keycode))
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			Reject.warn("点击", "演出中不能操作", "button=%d" % (event as InputEventMouseButton).button_index)
		return
	if _blocked_by_fire_presentation(event):
		return
	if session == null:
		return
	# 战斗结束后冻结输入：否则点一下就会把「战斗结束：defeat」这句 HUD 文案覆盖掉，
	# 玩家看到的就是「全倒地了、界面上什么都没有」（用户 2026-11-22 报）。
	# 但**冻结 ≠ 静默**（AGENTS §11）：按下的鼠标键必须留痕。胜负结果由常驻横幅
	# （hud.show_result）展示，小提示行被覆盖不会丢掉结果；鼠标移动不记（否则日志刷爆）。
	if session.is_over():
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_reject_battle_over()
		return
	if event is InputEventMouseMotion:
		var hover: Vector2i = BoardInteraction.cell_of(_world_of(event.position, camera))
		selection.set_hover(hover)
		if board.board_view != null:
			board.board_view.set_hover(hover)
			target_intents.update_hover_hit_chance(hover)
		return
	# 右键 / Esc = 结束当前单位回合（放弃剩余 AP）。
	# 技能栏做好前必须有这个入口：否则单位还剩 1 AP 时走完一步就无事可做 == 卡死。
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_RIGHT:
		request_end_turn()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		request_end_turn()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_R:
		try_reload()
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		on_click(BoardInteraction.cell_of(_world_of(mouse.position, camera)), mouse.shift_pressed)


func _world_of(screen_pos: Vector2, camera: Camera2D) -> Vector2:
	if camera == null:
		return screen_pos
	return BoardInteraction.screen_to_world(screen_pos, camera.get_canvas_transform())


## 「这格有什么可交互的东西」——路由的注入点（目前只有靶子；新玩法加这里，ClickRouter 不改）
func _interactable_at(cell: Vector2i) -> String:
	if scenario != null and scenario.targets != null and scenario.targets.has(cell):
		return "target"
	return ""


## 当前行动单位隐式选中（用户 2026-12-06 口径：操控当前单位时无需单独点选）。
## 只修「选中还停在上一个人」这一种情况；点别的我方单位仍然能正常选中/查看。
func _ensure_actor_selected() -> void:
	if session == null or session.is_over() or scenario == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	if selection.selected_unit_id == actor.unit_id:
		return
	selection.pick_unit(actor)
	host._recompute_move_range(actor)
	print("[Innertest] 自动选中当前单位 u%d（之前的选中已过期）" % actor.unit_id)


## 战斗结束后的统一拒绝出口：控制台 + HUD 双通道（AGENTS §11）。
## 结果横幅由 BattleHud.show_result 常驻显示，这里只覆盖小提示行，不会丢掉胜负信息。
func _reject_battle_over() -> void:
	target_intents.disarm()
	var result: String = session.over_text() if session != null else ""
	Reject.warn("点击", "战斗已结束，不再接受操作", "result=%s" % result)
	if hud != null:
		hud.set_hud("战斗结束：%s（战斗已结束，不再接受操作）" % result)


## secondary=true（Shift+点击）= 用副武器开火（1 AP，不结束回合）
func on_click(cell: Vector2i, secondary: bool = false) -> void:
	# 查看单位模式：点击格只做查看（直接调用意图层也走同一语义）
	if _inspect_only_active():
		if host.has_method("inspect_mode_inspect_cell"):
			host.call("inspect_mode_inspect_cell", cell)
		return
	if _locked("点击"):
		return
	# 直接调用（测试/程序入口）也要过开火演出门禁：与鼠标点击是同一条语义。
	if host != null and host.is_fire_in_flight():
		Reject.warn("开火演出", "上一枪还在演出中，这次点击没有生效", str(cell))
		if hud != null:
			hud.set_hud("上一枪还在演出中：等子弹打完再操作")
		return
	if session == null or session.is_over():
		# 战斗已结束：不再接受选中/移动/开火，但必须留痕（AGENTS §11）
		_reject_battle_over()
		return
	# 点敌人/空地：意图属于**当前行动单位**（选中过期时自动补回，不静默失败）
	var occupant_now: int = grid.get_occupant(cell) if grid != null else -1
	var occupant_unit: UnitState = scenario.unit_by_id(occupant_now) if (scenario != null and occupant_now >= 0) else null
	if occupant_unit == null or occupant_unit.side != UnitState.Side.PLAYER:
		_ensure_actor_selected()
	var result: ClickRouter.Result = ClickRouter.decide(
		cell, grid, scenario, selection, host.move_range, _interactable_at,
		session.corpses if session != null else null)
	if result.pick != ClickRouter.Pick.INTERACT:
		target_intents.clear_target_aim()
		# 瞄准中：绿色射程是「这个槽位能打到哪」的提示，锁定目标（第一次点敌人）时不能收掉 ——
		# 否则会出现「绿三角还在、绿框没了」（违反 armed ⇔ 绿框+三角 的不变量）。
		if not target_intents.is_armed():
			target_intents.clear_weapon_range()
	match result.pick:
		ClickRouter.Pick.SELECT_UNIT:
			var unit: UnitState = scenario.unit_by_id(result.unit_id)
			if selection.pick_unit(unit):
				# 换操控对象 = 取消当前瞄准（三角/绿框一起收）
				target_intents.disarm()
				host._recompute_move_range(unit)
				var hint: String = "选中 u%d（AP %d）" % [unit.unit_id, unit.get_ap()]
				if scenario.side_weapon_of(unit.unit_id) != null:
					hint += "，Shift+点击 = 副武器（1 AP，不结束回合）"
				hud.set_hud(hint)
			host._sync_view()
		ClickRouter.Pick.TARGET_ENEMY:
			var enemy: UnitState = scenario.unit_by_id(result.unit_id)
			if selection.pick_enemy(enemy):
				host.move_range = null
				var preview_actor: UnitState = session.current_unit()
				var preview_weapon: WeaponState = target_intents.weapon_of_slot(
					preview_actor, target_intents.armed_slot) if target_intents.is_armed() else null
				show_attack_preview(enemy, preview_weapon)
				if target_intents.is_armed():
					# 瞄准状态下点敌人 = **只锁定**（三角显示 [LOCK ON]，详情/命中率/公式给玩家看），不在这里开火。
					target_intents.lock(enemy.unit_id)
					hud.set_hud("已锁定 u%d：再点一次同一个敌人开火（点别处取消）" % enemy.unit_id)
				hud.refresh_info_panel(preview_weapon)
			host._sync_view()
		ClickRouter.Pick.CONFIRM_TARGET:
			var enemy2: UnitState = scenario.unit_by_id(result.unit_id)
			# 用户 2026-12-06 口径：瞄准后**第一次**点敌人只锁定（哪怕是已经选过的目标），
			# 再点同一个才开火 —— 否则「先锁敌、后按开火按钮」会一点就走火。
			if target_intents.is_armed() and not target_intents.is_locked(enemy2.unit_id):
				var lock_actor: UnitState = session.current_unit()
				var lock_weapon: WeaponState = target_intents.weapon_of_slot(lock_actor, target_intents.armed_slot)
				target_intents.lock(enemy2.unit_id)
				show_attack_preview(enemy2, lock_weapon)
				hud.refresh_info_panel(lock_weapon)
				hud.set_hud("已锁定 u%d：再点一次同一个敌人开火（点别处取消）" % enemy2.unit_id)
				host._sync_view()
				return
			var actor_now: UnitState = session.current_unit()
			var weapon_now: WeaponState = null
			var cost_now: ApEconomy.Cost = null
			var slot_now: String = target_intents.armed_slot
			if slot_now.is_empty():
				slot_now = "secondary" if secondary else "main"
			if actor_now != null:
				weapon_now = target_intents.weapon_of_slot(actor_now, slot_now)
				if slot_now == "secondary":
					cost_now = ApEconomy.fixed_cost(1, false)
			if weapon_now == null:
				Reject.warn("开火", "没有可用武器", "slot=%s" % slot_now)
				hud.set_hud("没有%s可用" % BattleTargetIntents.slot_label(slot_now))
				target_intents.disarm()
				host._clear_selection()
				return
			try_attack(enemy2, weapon_now, cost_now)
		ClickRouter.Pick.HEAL_TARGET:
			var heal_target: UnitState = scenario.unit_by_id(result.unit_id)
			cast_heal(session.current_unit(), selection.pending_skill_id, heal_target)
		ClickRouter.Pick.HEAL_INVALID:
			# 用户口径：不能治疗敌人 —— 不静默失败，明确告诉玩家该点谁
			hud.set_hud("不能治疗敌人：请点一个友方单位或自己（点空地取消）")
			print("[Innertest] 治疗选择被拒：u%d 不是友方" % result.unit_id)
		ClickRouter.Pick.SKILL_DIRECTION:
			var direction_actor: UnitState = session.current_unit()
			var chosen_dir: CharacterSkill = _character_skill_of(direction_actor, selection.pending_skill_id)
			if direction_actor == null or chosen_dir == null:
				host._clear_selection()
				return
			var caster_cell: Vector2i = scenario.grid.get_cell_of(direction_actor.unit_id)
			skill_caster.cast_direction_skill(direction_actor, chosen_dir, cell - caster_cell)
		ClickRouter.Pick.SKILL_ENDPOINT:
			var end_actor: UnitState = session.current_unit()
			var chosen_end: CharacterSkill = _character_skill_of(end_actor, selection.pending_skill_id)
			if end_actor == null or chosen_end == null:
				host._clear_selection()
				return
			skill_caster.cast_whirlwind(end_actor, chosen_end, cell)
		ClickRouter.Pick.SKILL_LANDING:
			skill_caster.cast_slam_land(session.current_unit(), cell)
		ClickRouter.Pick.SKILL_TARGET:
			handle_skill_target(cell, result.unit_id)
			return
		ClickRouter.Pick.GEAR_TARGET:
			cast_gear_throw(session.current_unit(), selection.pending_skill_id, cell)
			return
		ClickRouter.Pick.INTERACT:
			if result.interactable == "target":
				# 靶场同样是两段式（第一次瞄准/锁定，第二次同一个靶子才开火）——
				# 这里**不能**在 armed 时直接 try_target_shot，否则用户一打就走火。
				var target_slot: String = target_intents.armed_slot if target_intents.is_armed() else ("secondary" if secondary else "main")
				target_intents.interact_target(cell, target_slot == "secondary", target_slot)
			else:
				Reject.warn("交互", "未知的可交互对象：%s" % result.interactable, str(cell))
				host._clear_selection()
		ClickRouter.Pick.MOVE_TO:
			try_move(cell)
		_:
			# 瞄准中点空白/别处 = 取消瞄准（用户口径：点别处取消）
			if target_intents.is_armed():
				target_intents.disarm("已取消瞄准")
				host._clear_selection()
				return
			# 点了一格**走不到**的位置：绝大多数是「目标被一扇关着的门挡着」（用户 2026-12-06 报障：
			# 标黄格子点上去没反应）。不许静默 —— 明确告诉玩家先走到门边开门。
			_explain_blocked_cell(cell)
			host._clear_selection()


## 点到的格子走不过去时，给出**玩家能看懂**的原因（门/完全不可达），不静默（AGENTS §11）。
func _explain_blocked_cell(cell: Vector2i) -> void:
	if grid == null or scenario == null or session == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER or session.is_over():
		return
	if not grid.is_inside(cell) or not grid.is_terrain_walkable(cell):
		return
	if grid.get_occupant(cell) >= 0:
		return   # 有单位占着：那是另一条交互（选中/开火），不在这里解释
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	# ① 超出本次移动范围（最常见：格子太远 / AP 不够）—— 以前也是静默没反应
	if host.move_range != null and not host.move_range.is_reachable(cell):
		Reject.warn("移动", "超出本次移动范围", "u%d -> %s" % [actor.unit_id, str(cell)])
		hud.set_hud("这一格走不到：太远了（超出本次移动范围）")
		return
	if pathfinder.find_path(from_cell, cell, actor.is_flying(), actor.side).is_empty():
		# 闭门感知：把门临时当作可通行，看是不是「开门就能到」
		if not pathfinder.find_path_through_doors(from_cell, cell, actor.side).is_empty():
			Reject.warn("移动", "目标被关闭的门挡住", "u%d -> %s" % [actor.unit_id, str(cell)])
			hud.set_hud("要先开门：走到门旁点「开门」，再往那边走")
			return
	# 其它不可达（太远/被墙围住）：给一句人话，而不是让点击消失
	Reject.warn("移动", "这一格走不到", "u%d -> %s（路径为空）" % [actor.unit_id, str(cell)])
	hud.set_hud("这一格走不到（太远或被挡住）")


## 兼容旧测试/入口：目标射击表现委托 target_intents。
func _present_target_shot(cell: Vector2i, secondary: bool = false) -> void:
	await target_intents.present_target_shot(cell, secondary)


func _update_hover_hit_chance(cell: Vector2i) -> void:
	target_intents.update_hover_hit_chance(cell)


## 选中敌人时把命中/伤害预判显示到 HUD（正式排版在 UI-10 的信息面板）。
func show_attack_preview(enemy: UnitState, weapon_override: WeaponState = null) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or balance == null or enemy == null:
		return
	var preview_cost: ApEconomy.Cost = ApEconomy.free_action() if actor.has_combo_shot() else ApEconomy.all_remaining()
	var weapon_for_preview: WeaponState = weapon_override
	if weapon_for_preview == null:
		weapon_for_preview = scenario.main_weapon_of(actor.unit_id)
	var preview: AttackPreview = AttackPreview.compute(
		actor, enemy, weapon_for_preview, grid, balance, preview_cost)
	# 探身箭头（R-46）：把「往哪个方向探出身」画在棋盘上
	board.set_peek_arrow(preview)
	var lines: PackedStringArray = preview.describe()
	var head: String = lines[0] if lines.size() > 0 else "-"
	hud.set_hud("目标 u%d，%s" % [enemy.unit_id, head])
	print("[Innertest] 预判 u%d -> u%d：%s" % [actor.unit_id, enemy.unit_id, ", ".join(lines)])


## 开火上报（剧本 weapon_fired 用）：由场景注入，意图层不依赖剧本
var _on_shot_fired: Callable = Callable()
var on_shot_fired: Callable:
	get:
		return _on_shot_fired
	set(value):
		_on_shot_fired = value
		if skill_caster != null:
			skill_caster.on_shot_fired = value
		if target_intents != null:
			target_intents.on_shot_fired = value
## 移动上报（剧本 moved 触发用）：(unit_id, ap_cost)
var on_moved: Callable = Callable()
## 换弹上报（剧本 reloaded 触发用）：(unit_id)
var on_reloaded: Callable = Callable()


## 上一次结束的是哪个单位（防抖只对「同一个单位」生效）


## 确认开火：先过一遍预判（不合法就只报原因、不提交），再构造 AttackAction 交给玩家来源。
## 放弃剩余 AP、结束当前单位回合。（临时入口：右键 / Esc；正式按钮在 UI-08 技能栏）
## 新回合开始：自动选中不算「玩家点过」，必须重新点一次阿廖莎。
func reset_clicked_actor() -> void:
	# 换人（回合开始）：瞄准态必须清干净（AGENTS §14.1 不变量：armed 与绿框/三角同生同灭）
	target_intents.disarm()


func request_end_turn() -> void:
	if _reject_inspect("结束回合"):
		return
	if _locked("结束回合"):
		return
	if selection != null and selection.mode == SelectionState.Mode.SKILL_LANDING:
		Reject.warn("结束回合", "翔坠必须选择落点", "mode=SKILL_LANDING")
		hud.set_hud("翔坠尚未落地：请点击绿色虚线格选择落点（不能结束回合/取消）")
		return
	target_intents.disarm()
	if session == null or session.is_over():
		Reject.warn("结束回合", "战斗已结束或会话不存在")
		hud.set_hud("不能结束回合：战斗已结束")
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		Reject.warn("结束回合", "当前不是可操作的我方单位",
			"current=u%s side=%s" % [
				str(actor.unit_id) if actor != null else "-",
				str(actor.side) if actor != null else "-"])
		hud.set_hud("不能结束回合：现在不是你方回合（u%s）" % (str(actor.unit_id) if actor != null else "-"))
		return
	# 绑定到**界面上正在等输入的那个单位**（不是逻辑当前单位）：
	#   · 过渡动画还没播完时点击也照样生效（不会「点了没反应」）；
	#   · 但它只会结束**这个单位**的回合，绝不会跑去结束下一个队友的回合。
	var owner_id: int = host.input_unit_id if host.input_unit_id >= 0 else actor.unit_id
	player_source.request_end_turn(owner_id)
	host._clear_selection()
	await host._advance_until_player_turn()


# ---------------------------------------------------------------- 技能栏分发（UI-08）

func on_skill_pressed(id: StringName) -> void:
	if _reject_inspect("技能 %s" % str(id)):
		return
	if _locked("技能"):
		return
	if selection != null and selection.mode == SelectionState.Mode.SKILL_LANDING:
		Reject.warn("技能:%s" % str(id), "翔坠尚未选择落点", "mode=SKILL_LANDING")
		hud.set_hud("请先点击绿色虚线格选择翔坠落点")
		return
	# 开火演出期间技能栏按钮（含结束回合/换弹）同样不生效：否则会把过期行动排进队列。
	# 技能栏在演出期间是可见的，所以这条不能只写在鼠标/键盘入口上。
	if host != null and host.is_fire_in_flight():
		Reject.warn("开火演出", "上一枪还在演出中，技能按钮没有生效", str(id))
		if hud != null:
			hud.set_hud("上一枪还在演出中：等子弹打完再操作")
		return
	if session == null or session.is_over():
		Reject.warn("技能:%s" % str(id), "战斗已结束或会话不存在", "is_over=%s" % str(session != null and session.is_over()))
		return
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		hud.set_hud("现在不是你方回合")
		return
	# **唯一判定点**（A-45）：用实时状态现算，不信按钮上的缓存。
	# 拒绝时必须让玩家看见原因 —— 否则就是「点了没反应」。
	if not _skill_is_usable_now(id, actor):
		return
	# 关卡级单位限制（第二关：阿廖莎本关不能开火/近战/协助撤退，只能抱起）。
	# 必须在分发之前拦：按钮可能是亮的，但语义上本关不许用 —— 点了要说出原因（§11）。
	if scenario != null and scenario.is_action_forbidden(actor.unit_id, str(id)):
		Reject.warn("技能:%s" % str(id), "本关不允许使用这个动作", str(id))
		hud.set_hud("本关不允许使用这个动作：%s" % str(id))
		return
	# 角色技能优先分发（id 来自单位配置的 skills）
	var character_skill: CharacterSkill = _character_skill_of(actor, id)
	if character_skill != null:
		# 开火瞄准态与技能选择态互斥（用户 2026-12-30 报障：先点「开火」再点「伴尔共沦」，
		# 瞄准态还挂着 → 点敌人显示的是 X% 命中率而不是心控数字）。
		# 进入任何技能选择之前先把瞄准态取消（绿框/绿三角/命中率预览一起收）。
		target_intents.disarm()
		skill_caster.cast_character_skill(actor, character_skill)
		return
	match id:
		SkillCatalog.END_TURN:
			request_end_turn()
		SkillCatalog.DOOR:
			do_door(actor)
		SkillCatalog.WAIT:
			do_wait()
		SkillCatalog.RELOAD:
			# 换弹：点击技能栏与 R 键走同一入口（try_reload → SkillCatalog.reload_target 选目标武器），
			# 避免出现两套「换哪把武器」的判定（用户 2026-12-30 bug 4）。
			try_reload()
		SkillCatalog.OVERWATCH:
			# 监视用哪把枪（用户 2026-12-30 第 2 轮 bug 1）：远程主武器优先，否则远程副武器；
			# 都没有远程武器 → Reject + HUD 明说（按钮置灰的同一条文案）。
			var ow_weapon: WeaponState = SkillCatalog.overwatch_weapon(
				scenario.main_weapon_of(actor.unit_id), scenario.side_weapon_of(actor.unit_id))
			if ow_weapon == null:
				Reject.warn("技能:overwatch", "监视不可用：该角色未装备远程武器", "u%d" % actor.unit_id)
				hud.set_hud("监视不可用：该角色未装备远程武器")
				return
			do_skill_action(SkillCommit.build_overwatch(
				actor, ow_weapon, grid, balance,
				session.rng, scenario.lookup(), session.register_reaction, session.event_sink(),
				scenario.reaction_registry()))
		SkillCatalog.MAIN_FIRE:
			# 用户 2026-12-06 口径：点一次 = 显示射程 + 绿三角；再点一次 = 取消。
			_cancel_skill_selection_before_aim()
			target_intents.switch_weapon_visual(actor, "main")
			hud.refresh_top_bar(actor, "main")
			target_intents.arm_fire(actor, "main", on_aim_armed)
		SkillCatalog.MELEE_FIRE:
			_cancel_skill_selection_before_aim()
			target_intents.arm_fire(actor, "melee", on_aim_armed)
		SkillCatalog.SUB_FIRE:
			# 副武器射击：1 AP、不结束回合（R-27 / UI-22）
			_cancel_skill_selection_before_aim()
			target_intents.switch_weapon_visual(actor, "secondary")
			hud.refresh_top_bar(actor, "secondary")
			target_intents.arm_fire(actor, "secondary", on_aim_armed)
		SkillCatalog.CROUCH:
			do_skill_action(SkillCommit.build_crouch(
				actor, scenario.main_weapon_of(actor.unit_id), hediff_registry, session.event_sink()))
		SkillCatalog.RESCUE:
			do_assist_retreat(actor)
		SkillCatalog.MOVE:
			host._begin_player_turn(actor)
		_:
			# 装备授予的技能（T-108）：按 **kind** 分发，不按技能 id 写死（A-04）
			var kind: StringName = granted_kind_of(id)
			if kind == &"heal":
				target_intents.disarm()
				begin_heal_target(actor, id)
			elif kind == &"throw":
				target_intents.disarm()
				begin_gear_throw_target(actor, id)
			elif kind != &"":
				push_warning("[Innertest] 授予技能 %s 的种类 %s 还没有接线" % [id, kind])
			else:
				push_warning("[Innertest] 技能 %s 未接线" % id)


## 反向互斥：进入开火瞄准态之前，若正停在某个技能选择模式（心控/方向/终点/落点/投掷/治疗），
## 先把选择态清掉（selection.clear 会连 pending_targets / 候选格一起收）。
func _cancel_skill_selection_before_aim() -> void:
	if selection == null or host == null:
		return
	match selection.mode:
		SelectionState.Mode.SKILL_TARGET, SelectionState.Mode.SKILL_DIRECTION, 		SelectionState.Mode.SKILL_ENDPOINT, SelectionState.Mode.SKILL_LANDING, \
		SelectionState.Mode.GEAR_TARGET, SelectionState.Mode.HEAL_TARGET:
			host._clear_selection()
		_:
			pass


## 现算「这个技能此刻能不能点」，并在不能时给出玩家可见的解释（A-45）。
## 返回 true 表示可以继续分发。
func _skill_is_usable_now(id: StringName, actor: UnitState) -> bool:
	if hud == null:
		return true
	var entry: SkillCatalog.Entry = hud.entry_of_skill(id)
	if entry == null:
		# 技能栏里没有这个条目：当前单位的技能集里没有它（例如换了人/没装备）
		hud.set_hud("当前单位没有这个技能：%s" % str(id))
		print("[技能] 未接线/不在技能栏：%s" % str(id))
		return false
	var door_cell: Vector2i = DoorAction.adjacent_door(grid, actor.unit_id)
	var state: Dictionary = SkillCatalog.availability_of(
		entry, actor, scenario.main_weapon_of(actor.unit_id),
		scenario.side_weapon_of(actor.unit_id), scenario.units,
		door_cell.x >= 0, door_cell.x >= 0 and grid.is_door_open(door_cell))
	if bool(state.get("enabled", false)):
		return true
	var reason: String = str(state.get("reason", ""))
	# 文案已经自带「<技能名>不可用：…」（如「监视不可用：该角色未装备远程武器」）时不再重复前缀
	var hud_line: String = reason if (not reason.is_empty() and reason.begins_with(entry.label)) \
		else "%s：%s" % [entry.label, reason if not reason.is_empty() else "当前不可用"]
	hud.set_hud(hud_line)
	Reject.warn("技能:%s" % str(id), reason if not reason.is_empty() else "当前不可用")
	return false


## 从当前单位配置里找角色技能（没有返回 null）
func _character_skill_of(actor: UnitState, id: StringName) -> CharacterSkill:
	if actor == null or scenario == null:
		return null
	for skill: CharacterSkill in scenario.character_skills_of(actor.unit_id):
		if skill.id == id:
			return skill
	return null


## 这个技能 id 是「装备授予」的哪一类（没有 / 未知返回空）。
## 从技能栏的条目读：条目由 `SkillCatalog.granted_entries()` 从装备数据生成。
func granted_kind_of(id: StringName) -> StringName:
	if hud == null or hud.skill_bar == null:
		return &""
	var entry: SkillCatalog.Entry = hud.skill_bar.entry_of(id)
	if entry == null or not entry.granted:
		return &""
	return entry.kind


## 治疗类授予技能（绷带）：**先选目标**（友方或自己，不能是敌人），再结算。
## 数值 / 次数 / AP 全部来自装备数据（A-04）。
func begin_heal_target(actor: UnitState, id: StringName) -> void:
	if actor == null:
		Reject.warn("治疗:%s" % str(id), "没有治疗者")
		return
	var entry: SkillCatalog.Entry = hud.skill_bar.entry_of(id) if hud != null and hud.skill_bar != null else null
	var label: String = entry.label if entry != null else str(id)
	# 先做一次「这个技能现在能不能用」的粗判，避免让玩家进到空模式
	var grant: Dictionary = actor.skill_grants().get(id, {})
	var amount: int = int((grant as Dictionary).get("amount", 0))
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(
		int((grant as Dictionary).get("ap_cost", 1)),
		bool((grant as Dictionary).get("ends_turn", false)))
	if actor.skill_uses_left(id) == 0:
		hud.set_hud("%s：技能已耗尽：不可用" % label)
		return
	if not ApEconomy.can_purchase(actor.get_ap(), cost):
		hud.set_hud("%s：AP 不足（需要 %d）" % [label, cost.ap])
		return
	selection.begin_heal_target(actor.unit_id, id)
	host.move_range = null
	hud.set_hud("%s：点一个友方单位或自己完成治疗（点敌人无效，点空地取消）" % label)
	host._sync_view()
	print("[Innertest] 进入治疗选择：%s（u%d）" % [str(id), actor.unit_id])


## 对指定目标施放治疗（点谁治谁；目标由点击或 AI 决定）。
func cast_heal(actor: UnitState, id: StringName, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("治疗:%s" % str(id), "治疗者或目标为空",
			"actor=%s target=%s" % [str(actor), str(target)])
		return
	var entry: SkillCatalog.Entry = hud.skill_bar.entry_of(id) if hud != null and hud.skill_bar != null else null
	var grant: Dictionary = actor.skill_grants().get(id, {})
	var label: String = entry.label if entry != null else str(grant.get("label", str(id)))
	var amount: int = int((grant as Dictionary).get("amount", 0))
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(
		int((grant as Dictionary).get("ap_cost", 1)),
		bool((grant as Dictionary).get("ends_turn", false)))
	var action: HealAction = HealAction.new(
		actor, target, amount, id, cost, session.event_sink())
	var reason: String = action.reject_reason()
	if not reason.is_empty():
		hud.set_hud("用不了 %s：%s" % [label, _heal_reason_text(reason)])
		Reject.warn("治疗:%s" % str(id), _heal_reason_text(reason), "raw=%s target=u%s" % [reason, str(target.unit_id)])
		return
	do_skill_action(action)


func _heal_reason_text(reason: String) -> String:
	match reason:
		"no_uses_left":
			return "技能已耗尽：不可用"
		"target_full_hp":
			return "血量已满，不需要包扎"
		"no_ap":
			return "AP 不足"
		"healer_inactive", "target_inactive":
			return "单位无法行动"
	return reason


## 投掷类授予技能（装备 grants.kind = "throw"）：进入选落点模式。
## 射程 / 范围 / Hediff 全部来自装备数据（不按道具名写死）。
func begin_gear_throw_target(actor: UnitState, id: StringName) -> void:
	if actor == null:
		Reject.warn("投掷:%s" % str(id), "没有投掷者")
		return
	var entry: SkillCatalog.Entry = hud.skill_bar.entry_of(id) if hud != null and hud.skill_bar != null else null
	var grant: Dictionary = actor.skill_grants().get(id, {}) as Dictionary
	var label: String = entry.label if entry != null else str(grant.get("label", str(id)))
	if str(grant.get("kind", "")) != "throw":
		Reject.warn("投掷:%s" % str(id), "技能不是投掷类", "kind=%s" % str(grant.get("kind", "")))
		hud.set_hud("%s：技能数据有误" % label)
		return
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(
		int(grant.get("ap_cost", 1)), bool(grant.get("ends_turn", false)))
	if actor.skill_uses_left(id) <= 0:
		Reject.warn("投掷:%s" % str(id), "技能已耗尽：不可用")
		hud.set_hud("%s：技能已耗尽：不可用" % label)
		return
	if not ApEconomy.can_purchase(actor.get_ap(), cost):
		Reject.warn("投掷:%s" % str(id), "AP 不足（需要 %d）" % cost.ap)
		hud.set_hud("%s：AP 不足（需要 %d）" % [label, cost.ap])
		return
	var hediff_id: String = str(grant.get("hediff", ""))
	if hediff_registry == null or hediff_registry.get_definition(hediff_id) == null:
		Reject.warn("投掷:%s" % str(id), "Hediff 不存在：%s" % hediff_id)
		hud.set_hud("%s：技能数据有误（%s）" % [label, hediff_id])
		return
	var range_tiles: float = float(grant.get("range", 8.0))
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	if origin.x < 0 or ThrowItemAction.target_cells(origin, range_tiles, grid).is_empty():
		Reject.warn("投掷:%s" % str(id), "当前没有可投掷的落点", "origin=%s range=%.1f" % [str(origin), range_tiles])
		hud.set_hud("%s：当前没有可投掷的落点" % label)
		return
	selection.begin_gear_target(actor.unit_id, id, range_tiles)
	host.move_range = null
	hud.set_hud("%s：点一个绿色虚线内的可站立地块投掷（3×3 范围不分敌我）" % label)
	host._sync_view()
	print("[Innertest] 进入投掷落点选择：%s（u%d，射程 %.0f 格，3×3）" % [str(id), actor.unit_id, range_tiles])


## 对指定落点投掷（玩家点击 / 直接调用）。合法性全部由 ThrowItemAction.reject_reason() 判定。
func cast_gear_throw(actor: UnitState, id: StringName, target_cell: Vector2i) -> void:
	if actor == null:
		Reject.warn("投掷:%s" % str(id), "没有投掷者")
		return
	var entry: SkillCatalog.Entry = hud.skill_bar.entry_of(id) if hud != null and hud.skill_bar != null else null
	var grant: Dictionary = actor.skill_grants().get(id, {}) as Dictionary
	var label: String = entry.label if entry != null else str(grant.get("label", str(id)))
	var hediff_id: String = str(grant.get("hediff", ""))
	var definition: HediffDefinition = hediff_registry.get_definition(hediff_id) if hediff_registry != null else null
	if str(grant.get("kind", "")) != "throw" or definition == null:
		Reject.warn("投掷:%s" % str(id), "技能数据有误", "hediff=%s" % hediff_id)
		hud.set_hud("%s：技能数据有误" % label)
		return
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(
		int(grant.get("ap_cost", 1)), bool(grant.get("ends_turn", false)))
	var range_tiles: float = float(grant.get("range", 8.0))
	var area_radius: int = int(grant.get("area_radius", 1))
	var action: ThrowItemAction = ThrowItemAction.new(
		actor, target_cell, scenario.units, grid, definition, id, cost,
		session.event_sink(), range_tiles, area_radius)
	var reason: String = action.reject_reason()
	if not reason.is_empty():
		var text: String = _gear_throw_reason_text(reason)
		hud.set_hud("用不了 %s：%s" % [label, text])
		Reject.warn("投掷:%s" % str(id), text, "raw=%s target=%s" % [reason, str(target_cell)])
		return
	do_skill_action(action)


func _gear_throw_reason_text(reason: String) -> String:
	match reason:
		"no_uses_left":
			return "技能已耗尽：不可用"
		"no_ap":
			return "AP 不足"
		"target_not_standable":
			return "不能投墙或障碍格，请选择可站立/空格/已占用单位格"
		"target_out_of_range":
			return "超出投掷距离（欧氏 8 格）"
		"target_out_of_bounds":
			return "目标格在地图外"
		"thrower_inactive":
			return "单位无法行动"
		"no_hediff":
			return "道具数据有误：缺少 Hediff"
	return reason


## 把玩家提交的技能行动交给 session，然后推到我方下一个回合。
func do_skill_action(action: BattleAction) -> void:
	if action == null:
		hud.set_hud("技能不可用")
		return
	player_source.push_action(action)
	host._clear_selection()
	await host._advance_until_player_turn()


## 开门/关门：0 AP、不结束回合；只对周围 8 格的门。
func do_door(actor: UnitState) -> void:
	var cell: Vector2i = DoorAction.adjacent_door(grid, actor.unit_id)
	if cell.x < 0:
		hud.set_hud("周围 8 格没有门")
		Reject.warn("开门", "周围 8 格没有门", "u%s @ %s" % [str(actor.unit_id), str(grid.get_cell_of(actor.unit_id))])
		return
	var action: DoorAction = DoorAction.new(grid, actor.unit_id, cell, Callable(pathfinder, "sync_cell"))
	var reason: String = action.reject_reason()
	if not reason.is_empty():
		hud.set_hud("不能用开门/关门：" + reason)
		Reject.warn("开门", reason, "cell=%s" % str(cell))
		return
	var was_open: bool = grid.is_door_open(cell)
	hud.set_hud("门已" + ("关闭" if was_open else "打开"))
	do_skill_action(action)


## 等待：0 AP，把自己推到本大回合行动轴末端（R-28）。
func do_wait() -> void:
	if not session.wait_current():
		hud.set_hud("现在不能等待")
		return
	host._clear_selection()
	await host._advance_until_player_turn()


## 协助撤退（UI-21）：找相邻 8 格内**倒地的队友**，把人撤走。
func do_assist_retreat(actor: UnitState) -> void:
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var target: UnitState = null
	var downed_total: int = 0
	var nearest_distance: int = 9999
	var off_board: int = 0
	for unit: UnitState in scenario.units:
		if unit.side != actor.side or unit.unit_id == actor.unit_id:
			continue
		if not unit.is_downed():
			continue
		downed_total += 1
		if not grid.has_unit(unit.unit_id):
			off_board += 1
			continue
		var distance: int = BoardMetrics.chebyshev(actor_cell, grid.get_cell_of(unit.unit_id))
		nearest_distance = mini(nearest_distance, distance)
		print("[Innertest] 倒地队友 u%d 在 %s，与 u%d 相距 %d 格" % [
			unit.unit_id, str(grid.get_cell_of(unit.unit_id)), actor.unit_id, distance])
		if target == null and distance <= 1:
			target = unit
	if target == null:
		# 把「为什么不行」说清楚：没有倒地者 / 不在棋盘上 / 只是不相邻
		var reason: String = "暂无倒地的队友"
		if downed_total > 0 and off_board == downed_total:
			reason = "倒地的队友不在棋盘上"
		elif downed_total > 0 and nearest_distance != 9999:
			reason = "最近的倒地队友在 %d 格外（需相邻 8 格）" % nearest_distance
		hud.set_hud("不能协助撤退：%s" % reason)
		print("[Innertest] 协助撤退被拒：%s（倒地 %d 人，棋盘外 %d 人）" % [
			reason, downed_total, off_board])
		return
	# 血脉相连：救人不耗 AP、不结束回合
	var rescue_cost: ApEconomy.Cost = ApEconomy.free_action() if actor.has_passive("bloodline") else null
	do_skill_action(SkillCommit.build_assist_retreat(actor, target, grid, session.event_sink(), rescue_cost))


## 射击靶子（可破坏道具）：靶场教学用。AP 规则与主武器一致（消耗全部剩余 AP、结束回合）；
## 不写伤害公式，交给 TargetShotAction + TargetState（AGENTS §3.2 / §8.3）。
## 换弹（R 键）：消耗 1 AP、不结束回合（ReloadAction 自己的规则）
func try_reload() -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		Reject.warn("换弹", "当前不是我方回合", "")
		return
	# 换弹目标（用户 2026-12-30 bug 4）：与 SkillCatalog.availability 同一口径（reload_target）——
	# 依次 当前手持 → 主武器 → 副武器，取第一把「可换弹且需要换弹」的；副武器打空后不再因最后开火的是主武器而换不了弹。
	var main_weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var side_weapon: WeaponState = scenario.side_weapon_of(actor.unit_id)
	var held_weapon: WeaponState = SkillCatalog._held_weapon(actor, main_weapon, side_weapon)
	var weapon: WeaponState = SkillCatalog.reload_target(actor, main_weapon, side_weapon)
	if weapon == null:
		if not SkillCatalog.is_reloadable(held_weapon) and not SkillCatalog.is_reloadable(main_weapon) \
				and not SkillCatalog.is_reloadable(side_weapon):
			Reject.warn("换弹", "这把武器不需要换弹", "u%d" % actor.unit_id)
			hud.set_hud("这把武器不需要换弹")
			return
		if not SkillCatalog.is_reloadable(held_weapon):
			# 手持近战/无限弹药，且两把带弹匣的武器都是满弹匣：无需换弹（与 availability 同口径）
			Reject.warn("换弹", "副武器/主武器弹匣都是满的", "u%d" % actor.unit_id)
			hud.set_hud("弹夹是满的，无需换弹")
			return
		# 弹匣都是满的：沿用「无需换弹」路径（ReloadAction 会拒绝 no_reload_needed，下方按教学口径照常放行）
		weapon = held_weapon
	var action: ReloadAction = ReloadAction.new(actor, weapon, session.event_sink())
	player_source.push_action(action)
	await host._advance_until_player_turn()
	if action.rejected_reason == "no_reload_needed":
		# 弹夹本来就是满的：对玩家来说「换弹」这件事已经完成（教学步骤继续，不卡流程）
		hud.set_hud("弹夹是满的，无需换弹")
		if on_reloaded.is_valid():
			on_reloaded.call(actor.unit_id)
		return
	if not action.rejected_reason.is_empty():
		Reject.warn("换弹", "换弹被拒：%s" % action.rejected_reason, "u%d" % actor.unit_id)
		hud.set_hud("换弹失败：%s" % action.rejected_reason)
		return
	if action.reloaded:
		if on_reloaded.is_valid():
			on_reloaded.call(actor.unit_id)
		hud.set_hud("换弹完成（弹夹 %d）" % weapon.ammo)
	else:
		Reject.warn("换弹", "换弹没有生效", "u%d" % actor.unit_id)


func try_attack(enemy: UnitState, weapon: WeaponState, cost: ApEconomy.Cost = null) -> void:
	_ensure_actor_selected()
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("攻击", "发起条件不满足", "actor=%s selected=%d" % [
			str(actor.unit_id) if actor != null else "-", selection.selected_unit_id])
		host._clear_selection()
		return
	# 一次开火 = 一条演出 + 一次提交：门禁从这里开始，到结算完成才释放。
	# 中途每一条早退分支都必须 end（begin/end 配对，否则输入会被永久挡住）。
	if not host.begin_fire_presentation("开火"):
		host._clear_selection()
		return
	# **连击那一枪是 0 AP**：预览必须按 free_action 算，否则 AP 0 时会被判「AP 不足」，
	# 连击就永远发不出去（用户 2026-11-24 报：AP 0 有连击，点主武器开火提示 AP 不足）。
	target_intents.disarm()
	var is_combo: bool = cost == null and actor.has_combo_shot()
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.free_action() if is_combo else ApEconomy.all_remaining()
	# 开火前先转向目标（表现层，通用；斜向按主轴取邻近朝向）
	if host.unit_views != null:
		host.unit_views.face_toward_cell(actor.unit_id, grid.get_cell_of(enemy.unit_id))
	var preview: AttackPreview = AttackPreview.compute(actor, enemy, weapon, grid, balance, effective_cost)
	if not preview.legal:
		var reason: String = "开火不成立：%s（%s，当前 %d 格）" % [
			AttackPreview.reason_text(preview.reject_reason), preview.weapon_text(), preview.grid_distance]
		hud.set_hud(reason)
		hud.show_toast(reason)
		print("[Innertest] 开火被拒：%s" % preview.reject_reason)
		host._clear_selection()
		host.end_fire_presentation()
		return
	# 我方开火前的表现（准星 + 开火线条），必须在提交行动之前播完
	await host._present_player_shot(enemy, preview)
	# R-10：is_combo 已在上面算好（预览用同一份代价，避免「预览说不可、实际可」或反过来）
	var attack: BattleAction = null
	if is_combo:
		attack = AttackCommit.build_combo(
			actor, enemy, weapon, grid, balance,
			session.rng, session.event_sink(), Callable(session, "broadcast_damage_will"))
	else:
		attack = AttackCommit.build(
			actor, enemy, weapon, grid, balance,
			session.rng, session.event_sink(), Callable(session, "broadcast_damage_will"), cost,
			session.units)
	if attack == null:
		Reject.warn("攻击", "行动构造失败（AttackCommit 返回 null）")
		host._clear_selection()
		host.end_fire_presentation()
		return
	var hp_before: int = enemy.get_hp()
	var shield_before: float = enemy.get_shield()
	player_source.push_action(attack)
	host._clear_selection()
	var used_slot: String = "secondary" if weapon == scenario.side_weapon_of(actor.unit_id) else "main"
	if on_shot_fired.is_valid():
		on_shot_fired.call(actor.unit_id, used_slot)
	await host._advance_until_player_turn()
	# 兜底：正常路径上门禁已在 presenter 的**提交点**释放（所以敌方回合不会锁输入）；
	# 这里覆盖「战斗结束 / 提交被丢弃」的提前返回分支（end 幂等）。
	host.end_fire_presentation()
	# 必须把结果说给玩家听：否则「打空了」和「指令没执行」看起来一模一样
	var dealt: int = hp_before - enemy.get_hp()
	var shield_dealt: float = maxf(0.0, shield_before - enemy.get_shield())
	var any_hit: bool = _attack_any_hit(attack)
	hud.refresh_top_bar(session.current_unit(), used_slot)
	hud.refresh_info_panel()
	if dealt > 0:
		hud.set_hud("命中 u%d：造成 %d 伤害，剩 %d/%d HP" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
		print("[Innertest] 开火命中 u%d：%d 伤害，剩 %d/%d" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
	elif shield_dealt > 0.0:
		hud.set_hud("命中 u%d 的护盾：削减 %.0f 护盾（护盾 %.0f/%.0f）" % [
			enemy.unit_id, shield_dealt, enemy.get_shield(), enemy.shield_display_max()])
		print("[Innertest] 开火命中护盾 u%d：削盾 %.0f，HP 未降（%d/%d）" % [
			enemy.unit_id, shield_dealt, enemy.get_hp(), enemy.get_max_hp()])
	elif any_hit:
		hud.set_hud("命中 u%d：未造成伤害（护甲/减伤吸收）" % enemy.unit_id)
		print("[Innertest] 命中未破防：u%d 未受伤" % enemy.unit_id)
	else:
		# MISS 视觉只由逐发 SHOT_RESOLVED(text=miss) 事件产生（VolleyEvents.emit_shot）；
		# 这里不能再调 on_miss 兜底，否则一次 MISS 会显示两次（用户 2026-12-21 报障）。
		hud.set_hud("打空：%s 未造成伤害（%s）" % [weapon.definition.display_name,
			"连击机会已用掉" if is_combo else "AP 已用光"])
		print("[Innertest] 打空：u%d 未受伤" % enemy.unit_id)


## 本次开火结果是否至少命中一发（真实结果由 AttackResolver 给出，UI 不重算）。
func _attack_any_hit(action: BattleAction) -> bool:
	if action == null:
		return false
	if action is AttackAction:
		var res: AttackResolver.VolleyResult = (action as AttackAction).result
		return res != null and res.any_hit
	if action is ComboShotAction:
		var inner: AttackAction = (action as ComboShotAction).inner
		return inner != null and inner.result != null and inner.result.any_hit
	return false


func try_move(cell: Vector2i) -> void:
	_ensure_actor_selected()
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("移动", "发起条件不满足", "actor=%s selected=%d" % [
			str(actor.unit_id) if actor != null else "-", selection.selected_unit_id])
		host._clear_selection()
		return
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	# 与 MoveRange 同一口径（bug 7）：友军可穿过但不可停留；飞行穿人不穿墙
	var path: Array[Vector2i] = pathfinder.find_path(from_cell, cell, actor.is_flying(), actor.side)
	var action: MoveAction = MoveCommit.build(actor, path, grid, pathfinder)
	if action == null:
		# 用户 2026-12-30 bug 8：黄区最边缘的格子点了没反应（静默）。
		# MoveCommit 返回 null = 路径为空或预估代价 impossible（>2×SPEED）；必须 HUD + 日志双通道，并重算移动范围。
		var speed_now: int = actor.attributes.get_final_int(AttributeSet.SPEED)
		var steps_now: int = maxi(0, path.size())
		Reject.warn("移动", "行动构造失败（路径 %d 步 / SPEED %d / AP %d）" % [steps_now, speed_now, actor.get_ap()],
			"u%d -> %s" % [actor.unit_id, str(cell)])
		hud.set_hud("这一格走不到（%s）" % ("路径为空（被挡住）" if steps_now <= 0 else "超出 %d 倍速度上限" % 2))
		host._recompute_move_range(actor)
		host._clear_selection()
		return
	# 先校验后提交（§3.4）：真实路径代价付不起时（例：冲刺需要满 AP=2，只剩 1 AP）绝不静默丢弃
	if action.ap_cost != null and not ApEconomy.can_purchase(actor.get_ap(), action.ap_cost):
		Reject.warn("移动", "AP 不足（需要满 %d AP 冲刺 / 当前 AP %d）" % [ApEconomy.FULL_AP, actor.get_ap()],
			"u%d -> %s（%d 步）" % [actor.unit_id, str(cell), path.size()])
		hud.set_hud("AP 不足：冲刺需要满 2 AP 才能发起（先休息/结束回合，或改走蓝区）")
		host._recompute_move_range(actor)
		host._clear_selection()
		return
	# 移动即取消瞄准（绿框/三角跟着收；否则会把「走位范围」和「射程」画在一起）
	target_intents.disarm()
	# 记录「上一步移动」，供悔棋使用（AP 取移动前的值）
	var ap_before: int = actor.get_ap()
	undo.record_move(actor.unit_id, from_cell, cell, ap_before)
	player_source.push_action(action)
	host._clear_selection()
	var distance: int = maxi(0, path.size() - 1)
	var move_cost: ApEconomy.Cost = ApEconomy.move_cost(distance, int(actor.attributes.get_final(AttributeSet.SPEED)))
	await host._advance_until_player_turn()
	if action.status == BattleAction.Status.ABORTED or not action.rejected_reason.is_empty():
		# 提交后被拒（例：中途被拦截/落格失败）：必须留痕，不能让点击静默消失
		Reject.warn("移动", "移动作废：%s" % ("no_ap" if action.rejected_reason.is_empty() else action.rejected_reason),
			"u%d -> %s" % [actor.unit_id, str(cell)])
		hud.set_hud("移动没有生效（%s）" % ("AP 不足" if action.rejected_reason.is_empty() else action.rejected_reason))
		host._recompute_move_range(actor)
		return
	if on_moved.is_valid():
		# 用「移动前的代价」上报，而不是 AP 差值（回合可能在移动后刷新 AP，差分会算成 0）
		var spent: int = ApEconomy.FULL_AP if move_cost.consumes_all else move_cost.ap
		on_moved.call(actor.unit_id, spent)