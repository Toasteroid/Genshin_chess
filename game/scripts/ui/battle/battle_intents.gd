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
## 靶子瞄准：第一次左键只瞄准（不消耗 AP、不销毁靶子），第二次才开火
var _aimed_target_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
## 已点按开火按钮、正在等玩家点靶子："main"/"secondary"；空 = 未举枪
var _armed_slot: String = ""
## 本轮玩家真正左键点过的单位（自动选中不算；靶场教学要求「先点阿廖莎」）
var _clicked_unit_id: int = -1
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


## 场景输入统一入口：悬停高亮 / 右键或 Esc 结束回合 / 左键点击。
## 屏幕坐标 → 世界坐标的换算是纯表现层的事，所以 camera 从外面传进来。
func on_input(event: InputEvent, camera: Camera2D) -> void:
	if session == null:
		return
	# 战斗结束后冻结输入：否则点一下就会把「战斗结束：defeat」这句 HUD 文案覆盖掉，
	# 玩家看到的就是「全倒地了、界面上什么都没有」（用户 2026-11-22 报）。
	if session.is_over():
		return
	if event is InputEventMouseMotion:
		var hover: Vector2i = BoardInteraction.cell_of(_world_of(event.position, camera))
		selection.set_hover(hover)
		if board.board_view != null:
			board.board_view.set_hover(hover)
			_update_hover_hit_chance(hover)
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


## secondary=true（Shift+点击）= 用副武器开火（1 AP，不结束回合）
func on_click(cell: Vector2i, secondary: bool = false) -> void:
	if session == null or session.is_over():
		return   # 战斗已结束：不再接受选中/移动/开火（同上，避免覆盖结果文案）
	var result: ClickRouter.Result = ClickRouter.decide(
		cell, grid, scenario, selection, host.move_range, _interactable_at,
		session.corpses if session != null else null)
	if result.pick != ClickRouter.Pick.INTERACT:
		_clear_target_aim()
		_clear_weapon_range()
	match result.pick:
		ClickRouter.Pick.SELECT_UNIT:
			var unit: UnitState = scenario.unit_by_id(result.unit_id)
			if selection.pick_unit(unit):
				_armed_slot = ""
				_clicked_unit_id = unit.unit_id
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
				show_attack_preview(enemy)
			hud.refresh_info_panel()
			host._sync_view()
		ClickRouter.Pick.CONFIRM_TARGET:
			# 再点一次同一个敌人 = 确认开火（临时交互；正式按钮在技能栏 UI-08）
			var enemy2: UnitState = scenario.unit_by_id(result.unit_id)
			var actor_now: UnitState = session.current_unit()
			var weapon_now: WeaponState = null
			var cost_now: ApEconomy.Cost = null
			if actor_now != null:
				weapon_now = scenario.side_weapon_of(actor_now.unit_id) if secondary else scenario.main_weapon_of(actor_now.unit_id)
				cost_now = ApEconomy.fixed_cost(1, false) if secondary else null
			if secondary and weapon_now == null:
				Reject.warn("开火", "这把枪没有副武器", "u%d" % (actor_now.unit_id if actor_now != null else -1))
				hud.set_hud("这把枪没有副武器")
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
			_cast_terrain(direction_actor, chosen_dir, cell - caster_cell)
		ClickRouter.Pick.SKILL_TARGET:
			var caster: UnitState = session.current_unit()
			var target: UnitState = scenario.unit_by_id(result.unit_id)
			var chosen: CharacterSkill = _character_skill_of(caster, selection.pending_skill_id)
			if caster == null or target == null or chosen == null:
				Reject.warn("技能", "技能目标失效", str(result.unit_id))
				host._clear_selection()
				return
			if chosen.effect == "splitter":
				_cast_splitter(caster, target, chosen)
			elif chosen.effect == "headhunt":
				_cast_headhunt(caster, chosen, result.cell)
			elif chosen.effect == "flail":
				_cast_flail(caster, target, chosen)
			elif chosen.effect == "control":
				var count: int = selection.toggle_skill_target(target.unit_id)
				hud.set_hud("已选 %d/%d 名敌人：再次点技能确认，右键取消" % [count, selection.pending_skill_max_targets])
				host._sync_view()
			else:
				Reject.warn("技能", "技能机制未实现：%s" % chosen.effect, str(chosen.id))
				hud.set_hud("技能机制未实现：%s" % chosen.effect)
				host._clear_selection()
		ClickRouter.Pick.INTERACT:
			if result.interactable == "target":
				if not _armed_slot.is_empty():
					var slot: String = _armed_slot
					_armed_slot = ""
					try_target_shot(cell, slot == "secondary")
				else:
					_interact_target(cell, secondary)
			else:
				Reject.warn("交互", "未知的可交互对象：%s" % result.interactable, str(cell))
				host._clear_selection()
		ClickRouter.Pick.MOVE_TO:
			try_move(cell)
		_:
			host._clear_selection()


## 选中敌人时把命中/伤害预判显示到 HUD（正式排版在 UI-10 的信息面板）。
func show_attack_preview(enemy: UnitState) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or balance == null or enemy == null:
		return
	var preview_cost: ApEconomy.Cost = ApEconomy.free_action() if actor.has_combo_shot() else ApEconomy.all_remaining()
	var preview: AttackPreview = AttackPreview.compute(
		actor, enemy, scenario.main_weapon_of(actor.unit_id), grid, balance, preview_cost)
	# 探身箭头（R-46）：把「往哪个方向探出身」画在棋盘上
	board.set_peek_arrow(preview)
	var lines: PackedStringArray = preview.describe()
	var head: String = lines[0] if lines.size() > 0 else "-"
	hud.set_hud("目标 u%d，%s" % [enemy.unit_id, head])
	print("[Innertest] 预判 u%d -> u%d：%s" % [actor.unit_id, enemy.unit_id, ", ".join(lines)])


## 开火上报（剧本 weapon_fired 用）：由场景注入，意图层不依赖剧本
var on_shot_fired: Callable = Callable()
## 移动上报（剧本 moved 触发用）：(unit_id, ap_cost)
var on_moved: Callable = Callable()
## 换弹上报（剧本 reloaded 触发用）：(unit_id)
var on_reloaded: Callable = Callable()


## 上一次结束的是哪个单位（防抖只对「同一个单位」生效）


## 确认开火：先过一遍预判（不合法就只报原因、不提交），再构造 AttackAction 交给玩家来源。
## 放弃剩余 AP、结束当前单位回合。（临时入口：右键 / Esc；正式按钮在 UI-08 技能栏）
## 新回合开始：自动选中不算「玩家点过」，必须重新点一次阿廖莎。
func reset_clicked_actor() -> void:
	_clicked_unit_id = -1
	_armed_slot = ""


func request_end_turn() -> void:
	_armed_slot = ""
	_clear_target_aim()
	_clear_weapon_range()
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
	# 角色技能优先分发（id 来自单位配置的 skills）
	var character_skill: CharacterSkill = _character_skill_of(actor, id)
	if character_skill != null:
		_cast_character_skill(actor, character_skill)
		return
	match id:
		SkillCatalog.END_TURN:
			request_end_turn()
		SkillCatalog.DOOR:
			do_door(actor)
		SkillCatalog.WAIT:
			do_wait()
		SkillCatalog.RELOAD:
			do_skill_action(SkillCommit.build_reload(
				actor, scenario.main_weapon_of(actor.unit_id), session.event_sink()))
		SkillCatalog.OVERWATCH:
			do_skill_action(SkillCommit.build_overwatch(
				actor, scenario.main_weapon_of(actor.unit_id), grid, balance,
				session.rng, scenario.lookup(), session.register_reaction, session.event_sink(),
				scenario.reaction_registry()))
		SkillCatalog.MAIN_FIRE:
			_switch_weapon_visual(actor, "main")
			hud.refresh_top_bar(actor, "main")
			if selection.mode == SelectionState.Mode.ATTACK_TARGET and selection.target_unit_id >= 0:
				try_attack_selected(scenario.main_weapon_of(actor.unit_id))
			else:
				_arm_for_targets(actor, "main")
		SkillCatalog.MELEE_FIRE:
			try_attack_selected(melee_weapon_of(actor))
		SkillCatalog.SUB_FIRE:
			# 副武器射击：1 AP、不结束回合（R-27 / UI-22）
			_switch_weapon_visual(actor, "secondary")
			hud.refresh_top_bar(actor, "secondary")
			if selection.mode == SelectionState.Mode.ATTACK_TARGET and selection.target_unit_id >= 0:
				try_attack_selected(scenario.side_weapon_of(actor.unit_id), ApEconomy.minor_action_cost())
			else:
				_arm_for_targets(actor, "secondary")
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
				begin_heal_target(actor, id)
			elif kind != &"":
				push_warning("[Innertest] 授予技能 %s 的种类 %s 还没有接线" % [id, kind])
			else:
				push_warning("[Innertest] 技能 %s 未接线" % id)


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
	hud.set_hud("%s：%s" % [entry.label, reason if not reason.is_empty() else "当前不可用"])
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


## 角色技能分发：自身类立即施放；需要选目标的进入 SKILL_TARGET 模式
func _cast_character_skill(actor: UnitState, skill: CharacterSkill) -> void:
	match skill.effect:
		"self_hediff":
			if hediff_registry == null:
				Reject.warn("技能", "没有 Hediff 注册表", str(skill.id))
				return
			var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff)
			if definition == null:
				Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
				hud.set_hud("技能数据有误：%s" % skill.hediff)
				return
			var action: HediffSelfAction = HediffSelfAction.new(actor, definition, session.event_sink())
			_apply_character_skill(actor, skill, action)
		"splitter":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1)
			hud.set_hud("选择分裂人的目标（近战 1 格），右键/Esc 取消")
			host._sync_view()
		"control":
			if selection.mode == SelectionState.Mode.SKILL_TARGET 					and selection.pending_skill_id == skill.id and not selection.pending_targets.is_empty():
				_cast_control(actor, skill, selection.pending_targets.duplicate())
			else:
				selection.begin_skill_target(actor.unit_id, skill.id, -1, skill.max_targets)
				hud.set_hud("选择 1~%d 名敌人（点敌人加入/取消），再次点技能确认；右键/Esc 取消" % skill.max_targets)
				host._sync_view()
		"sea_suicide":
			_cast_sea_suicide(actor, skill)
		"terrain_tactic":
			selection.begin_skill_direction(actor.unit_id, skill.id, skill.direction_range)
			hud.set_hud("选择方向：点正上/正下/正左/正右 1~%d 格（冰墙飞行 6 格），右键/Esc 取消" % skill.direction_range)
			host._sync_view()
		"high_ground":
			_cast_high_ground(actor, skill)
		"headhunt":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, true)
			hud.set_hud("选择相邻的敌人尸体（红叉）枭首，右键/Esc 取消")
			host._sync_view()
		"flail":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, false)
			hud.set_hud("选择周围 8 格（相邻格）内的敌人甩出颅具链枷，右键/Esc 取消")
			host._sync_view()
		_:
			Reject.warn("技能", "技能机制未实现：%s" % skill.effect, str(skill.id))
			hud.set_hud("技能机制未实现：%s" % skill.effect)


## 伴尔共沦：控制已选中的敌人（成功率 115% - WILL；加冕补血/易伤在动作里）
func _cast_control(actor: UnitState, skill: CharacterSkill, target_ids: Array) -> void:
	var targets: Array = []
	for unit_id: int in target_ids:
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit != null and not unit.is_gone():
			targets.append(unit)
	if targets.is_empty():
		Reject.warn("技能", "没有可控制的目标", str(skill.id))
		hud.set_hud("没有可控制的目标")
		host._clear_selection()
		return
	var servant: HediffDefinition = hediff_registry.get_definition("control_servant") if hediff_registry != null else null
	var crown: HediffDefinition = hediff_registry.get_definition("control_crown") if hediff_registry != null else null
	var action: ControlAction = ControlAction.new(actor, targets, balance, session.rng, servant, crown, session.event_sink())
	await _apply_character_skill(actor, skill, action)


## 地形战术：方向确定的瞬间射出冰块
func _cast_terrain(actor: UnitState, skill: CharacterSkill, direction: Vector2i) -> void:
	var unit_dir: Vector2i = Vector2i.ZERO
	if direction.x != 0:
		unit_dir = Vector2i(signi(direction.x), 0)
	elif direction.y != 0:
		unit_dir = Vector2i(0, signi(direction.y))
	# 小人先转向发射方向，再让蓝色块从枪口方向飞出去。
	if host.unit_views != null:
		host.unit_views.face_toward_cell(actor.unit_id,
			scenario.grid.get_cell_of(actor.unit_id) + unit_dir)
	var action: TerrainTacticAction = TerrainTacticAction.new(
		actor, unit_dir, scenario.grid, session.units, session.rng, session.event_sink())
	await _apply_character_skill(actor, skill, action, Vector2i(-1, -1), unit_dir)


## 居高临下：立刻进入飞行（三次开火后落地）
func _cast_high_ground(actor: UnitState, skill: CharacterSkill) -> void:
	var takeoff: HediffDefinition = null
	if hediff_registry != null:
		takeoff = hediff_registry.get_definition("alyosha_takeoff")
	if takeoff == null:
		Reject.warn("技能", "缺少起飞 Hediff 定义 alyosha_takeoff", str(skill.id))
	var action: HighGroundAction = HighGroundAction.new(
		actor, session.event_sink(), 3, null, takeoff)
	await _apply_character_skill(actor, skill, action)


## 枭首：点相邻尸体格，销毁尸体换 1 层头颅 + 枭首光环（敌人 DMGPLUS-1）
func _cast_headhunt(actor: UnitState, skill: CharacterSkill, cell: Vector2i) -> void:
	if session == null or session.corpses == null or not session.corpses.has(cell):
		Reject.warn("技能", "该格没有敌人尸体", str(skill.id))
		hud.set_hud("该格没有敌人尸体")
		host._clear_selection()
		return
	var aura: HediffDefinition = hediff_registry.get_definition("visage_aura") if hediff_registry != null else null
	var debuff: HediffDefinition = hediff_registry.get_definition("visage_aura_debuff") if hediff_registry != null else null
	var head: HediffDefinition = hediff_registry.get_definition("visage_head") if hediff_registry != null else null
	var action: HeadhuntAction = HeadhuntAction.new(
		actor, cell, session.corpses, session.units, aura, debuff, head, session.event_sink())
	await _apply_character_skill(actor, skill, action, cell)


## 颅具链枷：消耗全部头颅，段数 = 1 + 头颅层数，每段 6 点不可闪避伤害
func _cast_flail(actor: UnitState, target: UnitState, skill: CharacterSkill) -> void:
	var action: FlailAction = FlailAction.new(
		actor, target, session.units, balance, session.event_sink())
	await _apply_character_skill(actor, skill, action, scenario.grid.get_cell_of(target.unit_id))


## 与海为敌：被控敌人自杀（留尸、不算击杀）、刷新伴尔共沦、清加冕易伤
func _cast_sea_suicide(actor: UnitState, skill: CharacterSkill) -> void:
	if actor.controlled_ids().is_empty():
		Reject.warn("技能", "没有处于控制中的敌人", str(skill.id))
		hud.set_hud("没有处于控制中的敌人")
		return
	var crown_id: String = "control_crown"
	var action: SeaSuicideAction = SeaSuicideAction.new(
		actor, &"vodyanitsa_charm", crown_id, session.event_sink())
	action.units = session.units
	await _apply_character_skill(actor, skill, action)


## 分裂人：第二段命中由 STRIKE × (1 - 总闪避) 现算（第一段恒定命中）
func _cast_splitter(actor: UnitState, target: UnitState, skill: CharacterSkill) -> void:
	var evasion: float = CombatEvasion.total_evasion(
		target.attributes.get_final(AttributeSet.DEF), 0.0, 0.0,
		balance.defense_softness, balance.evasion_min, balance.evasion_max)
	var chance: float = CombatHitChance.melee_hit_chance(
		actor.attributes.get_final(AttributeSet.STRIKE), 1.0 - evasion)
	var second_hit: bool = session.rng.roll_chance(chance)
	var action: SplitterAction = SplitterAction.new(
		actor, target, balance, session.event_sink(), null, second_hit)
	await _apply_character_skill(actor, skill, action, scenario.grid.get_cell_of(target.unit_id))


## 提交角色技能动作 + 推进 + 冷却 + 反馈
func _apply_character_skill(actor: UnitState, skill: CharacterSkill, action: BattleAction,
		effect_cell: Vector2i = Vector2i(-1, -1), effect_direction: Vector2i = Vector2i.ZERO) -> void:
	if action == null:
		Reject.warn("技能", "动作构造失败", str(skill.id))
		return
	var cell: Vector2i = effect_cell
	if cell.x < 0:
		cell = grid.get_cell_of(actor.unit_id)
	host.play_skill_effect(str(skill.id), cell, effect_direction)
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("施放：%s" % skill.display_name)
	await host._advance_until_player_turn()
	if skill.cd > 0:
		actor.set_skill_cd(skill.id, skill.cd)
	# 技能刚用完就刷新，按钮/面板立即变灰，不等下一回合。
	hud.refresh_skill_bar(actor)
	hud.refresh_info_panel()
	hud.refresh_top_bar(session.current_unit())
	if on_shot_fired.is_valid() and action is SplitterAction:
		on_shot_fired.call(actor.unit_id, "main")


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


## 技能栏的「开火」需要先选定目标（左键点敌人）。
func try_attack_selected(weapon: WeaponState, cost: ApEconomy.Cost = null) -> void:
	if selection.mode != SelectionState.Mode.ATTACK_TARGET or selection.target_unit_id < 0:
		hud.set_hud("先用左键点一个敌人选定目标")
		return
	var enemy: UnitState = scenario.unit_by_id(selection.target_unit_id)
	if enemy == null:
		hud.set_hud("目标已不在了")
		return
	try_attack(enemy, weapon, cost)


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


## 该单位手上的近战武器（主/副里找），没有则 null。
func melee_weapon_of(unit: UnitState) -> WeaponState:
	for weapon: WeaponState in [
			scenario.main_weapon_of(unit.unit_id), scenario.side_weapon_of(unit.unit_id)]:
		if weapon != null and weapon.definition != null and weapon.definition.is_melee():
			return weapon
	return null


## 射击靶子（可破坏道具）：靶场教学用。AP 规则与主武器一致（消耗全部剩余 AP、结束回合）；
## 不写伤害公式，交给 TargetShotAction + TargetState（AGENTS §3.2 / §8.3）。
## 换弹（R 键）：消耗 1 AP、不结束回合（ReloadAction 自己的规则）
func try_reload() -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		Reject.warn("换弹", "当前不是我方回合", "")
		return
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	if weapon == null:
		Reject.warn("换弹", "没有主武器", "u%d" % actor.unit_id)
		hud.set_hud("没有主武器，不能换弹")
		return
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


## 第一次左键：只瞄准靶心（显示准星和瞄准线），不扣 AP、不销毁靶子。
## 第二次点同一个靶子：才真正开火。
func _interact_target(cell: Vector2i, secondary: bool = false) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER 			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("靶场", "没有选中我方单位", str(cell))
		hud.set_hud("先点选阿廖莎，再瞄准靶子")
		return
	if _aimed_target_cell == cell:
		_clear_target_aim()
		try_target_shot(cell, secondary)
		return
	_aimed_target_cell = cell
	host._sync_view()
	board.set_aim_line(grid.get_cell_of(actor.unit_id), cell)
	if hud.fx != null:
		hud.fx.show_player_aim(BoardInteraction.cell_center(cell))
	hud.set_hud("已瞄准靶心，再点一次开火")


## 点按主/副武器开火按钮且当前没有选中敌人：进入靶子目标选择。
## 必须「先点选阿廖莎，再点开火按钮」；否则明确拒绝，不静默。
## 悬停敌人时：显示当前武器命中率（绿色数字，不必点下去）。
func _update_hover_hit_chance(cell: Vector2i) -> void:
	if board == null or board.board_view == null:
		return
	if _armed_slot.is_empty() or session == null or scenario == null or grid == null:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var actor: UnitState = session.current_unit()
	if actor == null or grid.get_occupant(cell) < 0:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var enemy: UnitState = scenario.unit_by_id(grid.get_occupant(cell))
	if enemy == null or enemy.side == UnitState.Side.PLAYER:
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
		return
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if _armed_slot == "secondary" else scenario.main_weapon_of(actor.unit_id)
	if weapon == null:
		board.board_view.set_hit_chance(cell, -1)
		return
	var preview: AttackPreview = AttackPreview.compute(actor, enemy, weapon, grid, balance)
	# 非法/超程也给数字：玩家需要知道“这一枪有多难”，而不是数字凭空消失
	board.board_view.set_hit_chance(cell, int(round(preview.hit_chance * 100.0)))


## 按当前开火槽位切换小人手里的武器贴图（HUD 弹药条与立绘要同时变）。
func _switch_weapon_visual(actor: UnitState, slot: String) -> void:
	if actor == null:
		return
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if slot == "secondary" else scenario.main_weapon_of(actor.unit_id)
	if weapon == null or weapon.definition == null:
		return
	if not weapon.definition.sprite.is_empty():
		actor.set_pawn_weapon(weapon.definition.sprite)
		if host.unit_views != null:
			host.unit_views.refresh_weapon(actor.unit_id)


func _show_weapon_range(actor: UnitState, weapon: WeaponState) -> void:
	if board == null or board.board_view == null or weapon == null or weapon.definition == null:
		return
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var max_range: int = maxi(0, weapon.definition.max_range)
	var cells: Array[Vector2i] = []
	for dy: int in range(-max_range, max_range + 1):
		for dx: int in range(-max_range, max_range + 1):
			if maxi(absi(dx), absi(dy)) > max_range:
				continue
			var cell: Vector2i = from_cell + Vector2i(dx, dy)
			if cell == from_cell or not grid.is_inside(cell):
				continue
			# 射程不能穿墙：目标格本身不可走（墙/全身掩体）直接排除；
			# 中间线任一格不可走或挡视线也排除。
			if not grid.is_terrain_walkable(cell):
				continue
			if CombatLineOfSight.has_clear_los(from_cell, cell,
					func(c: Vector2i) -> bool:
						return grid.is_los_blocking(c) or not grid.is_terrain_walkable(c)):
				cells.append(cell)
	board.board_view.set_weapon_range(cells)


func _clear_weapon_range() -> void:
	if board != null and board.board_view != null:
		board.board_view.clear_weapon_range()
		board.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)


func _arm_for_targets(actor: UnitState, slot: String) -> void:
	if selection.selected_unit_id != actor.unit_id or _clicked_unit_id != actor.unit_id:
		Reject.warn("靶场", "还未点选当前单位", "selected=%d clicked=%d actor=%d" % [
			selection.selected_unit_id, _clicked_unit_id, actor.unit_id])
		hud.set_hud("先点选阿廖莎，再点%s武器开火" % ("副" if slot == "secondary" else "主"))
		return
	_armed_slot = slot
	_clear_target_aim()
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if slot == "secondary" else scenario.main_weapon_of(actor.unit_id)
	_show_weapon_range(actor, weapon)
	hud.set_hud("已进入目标选择：点击靶子开火")
	if on_aim_armed.is_valid():
		on_aim_armed.call(actor.unit_id, slot)


func _clear_target_aim() -> void:
	if _aimed_target_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	_aimed_target_cell = BoardInteraction.OUT_OF_BOUNDS
	if board != null:
		board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)
	if hud != null and hud.fx != null:
		hud.fx.clear_enemy_aim()


## 靶子开火前的准星 + 瞄准线（与 3v3 单位开火同一套表现，timing 同样受 pacing 控制）。
func _present_target_shot(cell: Vector2i, secondary: bool = false) -> void:
	if not host.pacing_enabled or host.player_shot_seconds <= 0.0 or hud.fx == null:
		return
	var actor: UnitState = session.current_unit()
	if actor == null:
		return
	if not hud.fx.show_player_aim(BoardInteraction.cell_center(cell)):
		return
	board.set_aim_line(grid.get_cell_of(actor.unit_id), cell)
	var delay: float = clampf(host.player_shot_line_delay, 0.0, host.player_shot_seconds)
	if delay > 0.0:
		await host.get_tree().create_timer(delay).timeout
	var remain: float = host.player_shot_seconds - delay
	if remain > 0.0:
		await host.get_tree().create_timer(remain).timeout
	# 靶场也要有弹道：此前只画准星/瞄准线，子弹从不飞出（用户 2026-12-03 报）。
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if secondary else scenario.main_weapon_of(actor.unit_id)
	if weapon != null and weapon.definition != null and not weapon.definition.projectile.is_empty():
		var from_pos: Vector2 = host._muzzle_pos_of(actor.unit_id)
		if from_pos == Vector2.ZERO:
			from_pos = BoardInteraction.cell_center(grid.get_cell_of(actor.unit_id))
		hud.fx.spawn_projectile(from_pos, BoardInteraction.cell_center(cell),
			weapon.definition.projectile)
	hud.fx.clear_enemy_aim()
	board.set_aim_line(BoardInteraction.OUT_OF_BOUNDS, BoardInteraction.OUT_OF_BOUNDS)


func try_target_shot(cell: Vector2i, secondary: bool = false) -> void:
	_armed_slot = ""
	_clear_target_aim()
	_clear_weapon_range()
	if host.unit_views != null and session != null:
		var shooter: UnitState = session.current_unit()
		if shooter != null:
			host.unit_views.face_toward_cell(shooter.unit_id, cell)
	await _present_target_shot(cell, secondary)
	# 计划 + 执行 + 反馈都在模块里；意图层只做 dispatcher（AGENTS §8.6）
	var intent: TargetShotIntent = TargetShotIntent.new()
	await intent.execute({
		"session": session, "scenario": scenario, "selection": selection, "hud": hud,
		"player_source": player_source, "events": session.event_sink(),
		"clear_selection": Callable(host, "_clear_selection"),
		"advance": Callable(host, "_advance_until_player_turn"),
		"on_shot_fired": on_shot_fired,
		"secondary": secondary,
	}, cell)


func try_attack(enemy: UnitState, weapon: WeaponState, cost: ApEconomy.Cost = null) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("攻击", "发起条件不满足", "actor=%s selected=%d" % [
			str(actor.unit_id) if actor != null else "-", selection.selected_unit_id])
		host._clear_selection()
		return
	# **连击那一枪是 0 AP**：预览必须按 free_action 算，否则 AP 0 时会被判「AP 不足」，
	# 连击就永远发不出去（用户 2026-11-24 报：AP 0 有连击，点主武器开火提示 AP 不足）。
	var is_combo: bool = cost == null and actor.has_combo_shot()
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.free_action() if is_combo else ApEconomy.all_remaining()
	# 开火前先转向目标（表现层，通用；斜向按主轴取邻近朝向）
	if host.unit_views != null:
		host.unit_views.face_toward_cell(actor.unit_id, grid.get_cell_of(enemy.unit_id))
	var preview: AttackPreview = AttackPreview.compute(actor, enemy, weapon, grid, balance, effective_cost)
	if not preview.legal:
		hud.set_hud("不能开火：%s（%s，当前 %d 格）" % [
			AttackPreview.reason_text(preview.reject_reason), preview.weapon_text(), preview.grid_distance])
		print("[Innertest] 开火被拒：%s" % preview.reject_reason)
		host._clear_selection()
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
			session.rng, session.event_sink(), Callable(session, "broadcast_damage_will"), cost)
	if attack == null:
		Reject.warn("攻击", "行动构造失败（AttackCommit 返回 null）")
		host._clear_selection()
		return
	var hp_before: int = enemy.get_hp()
	player_source.push_action(attack)
	host._clear_selection()
	var used_slot: String = "secondary" if weapon == scenario.side_weapon_of(actor.unit_id) else "main"
	if on_shot_fired.is_valid():
		on_shot_fired.call(actor.unit_id, used_slot)
	await host._advance_until_player_turn()
	# 必须把结果说给玩家听：否则「打空了」和「指令没执行」看起来一模一样
	var dealt: int = hp_before - enemy.get_hp()
	hud.refresh_top_bar(session.current_unit(), used_slot)
	hud.refresh_info_panel()
	if dealt > 0:
		hud.set_hud("命中 u%d：造成 %d 伤害，剩 %d/%d HP" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
		print("[Innertest] 开火命中 u%d：%d 伤害，剩 %d/%d" % [
			enemy.unit_id, dealt, enemy.get_hp(), enemy.get_max_hp()])
	else:
		if hud.fx != null:
			hud.fx.spawn_miss(host._world_pos_of(enemy.unit_id))
		hud.set_hud("打空：%s 未造成伤害（%s）" % [weapon.definition.display_name,
			"连击机会已用掉" if is_combo else "AP 已用光"])
		print("[Innertest] 打空：u%d 未受伤" % enemy.unit_id)


func try_move(cell: Vector2i) -> void:
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or selection.selected_unit_id != actor.unit_id:
		Reject.warn("移动", "发起条件不满足", "actor=%s selected=%d" % [
			str(actor.unit_id) if actor != null else "-", selection.selected_unit_id])
		host._clear_selection()
		return
	var from_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var path: Array[Vector2i] = pathfinder.find_path(from_cell, cell, actor.is_flying())
	var action: MoveAction = MoveCommit.build(actor, path, grid, pathfinder)
	if action == null:
		Reject.warn("移动", "行动构造失败（MoveCommit 返回 null）")
		host._clear_selection()
		return
	# 记录「上一步移动」，供悔棋使用（AP 取移动前的值）
	var ap_before: int = actor.get_ap()
	undo.record_move(actor.unit_id, from_cell, cell, ap_before)
	player_source.push_action(action)
	host._clear_selection()
	var distance: int = maxi(0, path.size() - 1)
	var move_cost: ApEconomy.Cost = ApEconomy.move_cost(distance, int(actor.attributes.get_final(AttributeSet.SPEED)))
	await host._advance_until_player_turn()
	if on_moved.is_valid() and action.status != BattleAction.Status.ABORTED:
		# 用「移动前的代价」上报，而不是 AP 差值（回合可能在移动后刷新 AP，差分会算成 0）
		var spent: int = ApEconomy.FULL_AP if move_cost.consumes_all else move_cost.ap
		on_moved.call(actor.unit_id, spent)