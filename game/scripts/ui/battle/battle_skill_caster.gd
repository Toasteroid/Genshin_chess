class_name BattleSkillCaster
extends RefCounted
## 表现层：角色技能的“施放编排”。只发意图和推进，不算公式。
## 从 BattleIntents 拆出，保持唯一职责：技能选择完成后构造 Action 并交给宿主推进。

const SkillGeometryClass = preload("res://scripts/core/skill_geometry.gd")
const SlamChargeActionClass = preload("res://scripts/core/slam_charge_action.gd")
const SlamStrikeActionClass = preload("res://scripts/core/slam_strike_action.gd")
const WhirlwindActionClass = preload("res://scripts/core/whirlwind_action.gd")
const CrowbarActionClass = preload("res://scripts/core/crowbar_action.gd")
const MiddleFingerActionClass = preload("res://scripts/core/middle_finger_action.gd")

var host: Node2D = null
var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var balance: CombatBalance = null
var selection: SelectionState = null
var player_source: PlayerActionSource = null
var hud: BattleHud = null
var hediff_registry: HediffRegistry = null
var on_shot_fired: Callable = Callable()


func setup(p_host: Node2D, p_session: BattleSession, p_scenario: BattleScenario,
		p_grid: GridState, p_balance: CombatBalance, p_selection: SelectionState,
		p_player_source: PlayerActionSource, p_hud: BattleHud,
		p_hediff_registry: HediffRegistry) -> void:
	host = p_host
	session = p_session
	scenario = p_scenario
	grid = p_grid
	balance = p_balance
	selection = p_selection
	player_source = p_player_source
	hud = p_hud
	hediff_registry = p_hediff_registry


## 角色技能分发：自身类立即施放；需要选目标的进入 SKILL_TARGET 模式
func cast_character_skill(actor: UnitState, skill: CharacterSkill) -> void:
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
			apply_character_skill(actor, skill, action)
		"splitter":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1)
			hud.set_hud("选择分裂人的目标（近战 1 格），右键/Esc 取消")
			host._sync_view()
		"control":
			if selection.mode == SelectionState.Mode.SKILL_TARGET 					and selection.pending_skill_id == skill.id and not selection.pending_targets.is_empty():
				cast_control(actor, skill, selection.pending_targets.duplicate())
			else:
				selection.begin_skill_target(actor.unit_id, skill.id, -1, skill.max_targets)
				hud.set_hud("选择 1~%d 名敌人（点敌人加入/取消），再次点技能确认；右键/Esc 取消" % skill.max_targets)
				host._sync_view()
		"sea_suicide":
			cast_sea_suicide(actor, skill)
		"terrain_tactic":
			selection.begin_skill_direction(actor.unit_id, skill.id, skill.direction_range)
			hud.set_hud("选择方向：点正上/正下/正左/正右 1~%d 格（冰墙飞行 6 格），右键/Esc 取消" % skill.direction_range)
			host._sync_view()
		"high_ground":
			cast_high_ground(actor, skill)
		"slam":
			cast_slam(actor, skill)
		"whirlwind":
			selection.begin_skill_endpoint(actor.unit_id, skill.id, int(ceil(skill.max_distance)))
			hud.set_hud("选择大风车终点：直线 ≤%d 格、可站立的空格（右键/Esc 取消）" % int(ceil(skill.max_distance)))
			host._sync_view()
		"crowbar":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, false, false, false, true, false)
			hud.set_hud("选择正交相邻 4 格内的敌人（撬棍打击），右键/Esc 取消")
			host._sync_view()
		"middle_finger":
			cast_middle_finger_selection(actor, skill)
		"headhunt":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, true)
			hud.set_hud("选择相邻的敌人尸体（红叉）枭首，右键/Esc 取消")
			host._sync_view()
		"flail":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, false)
			hud.set_hud("选择周围 8 格（相邻格）内的敌人甩出颅具链枷，右键/Esc 取消")
			host._sync_view()
		"carry":
			cast_carry(actor, skill)
		_:
			Reject.warn("技能", "技能机制未实现：%s" % skill.effect, str(skill.id))
			hud.set_hud("技能机制未实现：%s" % skill.effect)


## 伴尔共沦：控制已选中的敌人（成功率 115% - WILL；加冕补血/易伤在动作里）
func cast_control(actor: UnitState, skill: CharacterSkill, target_ids: Array) -> void:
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
	await apply_character_skill(actor, skill, action)


## 地形战术：方向确定的瞬间射出冰块
func cast_terrain(actor: UnitState, skill: CharacterSkill, direction: Vector2i) -> void:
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
		actor, unit_dir, scenario.grid, session.units, session.rng, session.event_sink(),
		null, skill.max_tiles)
	await apply_character_skill(actor, skill, action, Vector2i(-1, -1), unit_dir)


## 翔坠：立刻进入飞行蓄力；下个自己回合开始时由玩家在绿色虚线落点里选择落点（SlamStrikeAction）
func cast_slam(actor: UnitState, skill: CharacterSkill) -> void:
	var action: BattleAction = SlamChargeActionClass.new(
		actor, skill.radius, skill.damage, str(skill.id), session.event_sink())
	await apply_character_skill(actor, skill, action)


## 翔坠二段：玩家点击落点后移动到该格 + 对相邻 8 格所有单位/靶标各打一次必中 14 近战伤害。
## 落地后不消耗 AP、不结束回合（本回合继续可操作）；无效落点拒绝但保留选择（不静默、不可取消）。
func cast_slam_land(actor: UnitState, cell: Vector2i) -> void:
	if actor == null or not actor.has_delayed_strike():
		Reject.warn("翔坠", "没有待落地的翔坠", str(cell))
		hud.set_hud("现在没有待落地的翔坠")
		return
	if grid == null:
		Reject.warn("翔坠", "没有棋盘", str(cell))
		return
	var pending: Dictionary = actor.delayed_strike()
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	var radius: float = float(pending.get("radius", 0.0))
	if origin.x < 0 or not SlamStrikeActionClass.landing_cells(origin, radius, grid, session.targets).has(cell):
		Reject.warn("翔坠", "该格不能作为落点", "u%d -> %s" % [actor.unit_id, str(cell)])
		hud.set_hud("该格不能作为翔坠落点：请点击绿色虚线格（半径 %.2f 内可站立的空格）" % radius)
		host._sync_view()
		return
	var action: BattleAction = SlamStrikeActionClass.new(
		actor, cell, session.units, session.targets, grid, balance, session.event_sink())
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("翔坠落地！")
	await host._advance_until_player_turn()
	var shown: UnitState = session.current_unit()
	host._refresh_skill_bar(shown if shown != null else actor)
	hud.refresh_info_panel()
	hud.refresh_top_bar(shown if shown != null else actor)


## 大风车：选终点格；合法性由动作/几何层统一判定（几何与高亮同源）
func cast_whirlwind(actor: UnitState, skill: CharacterSkill, end_cell: Vector2i) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者", str(skill.id if skill != null else &""))
		return
	var start_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var legal: bool = SkillGeometryClass.endpoint_cells(start_cell, skill.max_distance, grid).has(end_cell)
	if not legal:
		Reject.warn("技能", "该格不能作为大风车终点", "u%d -> %s" % [actor.unit_id, str(end_cell)])
		hud.set_hud("该格不能作为终点：需要直线 ≤%d 格、可站立且无人占据的空格" % int(ceil(skill.max_distance)))
		host._sync_view()
		return
	var action: BattleAction = WhirlwindActionClass.new(
		actor, end_cell, grid, session.units, session.targets, balance, session.event_sink(),
		null, str(skill.id), skill.radius, skill.max_distance, skill.damage)
	await apply_character_skill(actor, skill, action, end_cell, end_cell - start_cell)


## 撬棍打击：点选正交相邻 4 格内的敌人
func cast_crowbar(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var action: BattleAction = CrowbarActionClass.new(
		actor, target, grid, balance, session.units, session.event_sink(), null, str(skill.id), skill.damage)
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 竖中指：进入目标选择（范围 = 副武器射程；敌我均可，不含自己）
func cast_middle_finger_selection(actor: UnitState, skill: CharacterSkill) -> void:
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) if scenario != null else null
	if weapon == null or weapon.definition == null:
		Reject.warn("技能", "没有副武器，无法计算竖中指射程", str(skill.id))
		hud.set_hud("没有副武器：竖中指需要副武器射程")
		return
	var range_tiles: int = int(weapon.definition.max_range)
	selection.begin_skill_target(actor.unit_id, skill.id, range_tiles, 1, false, false, true, false, true)
	hud.set_hud("选择副武器射程（%d 格）内的一名单位（敌我均可，不含自己），右键/Esc 取消" % range_tiles)
	host._sync_view()


## 竖中指：目标已选，构造动作
func cast_middle_finger(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) if scenario != null else null
	if weapon == null or weapon.definition == null:
		Reject.warn("技能", "没有副武器，无法计算竖中指射程", str(skill.id))
		hud.set_hud("没有副武器：竖中指需要副武器射程")
		host._clear_selection()
		return
	var action: BattleAction = MiddleFingerActionClass.new(
		actor, target, grid, int(weapon.definition.max_range), session.rng, session.event_sink(), null, str(skill.id))
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 居高临下：立刻进入飞行（三次开火后落地）
func cast_high_ground(actor: UnitState, skill: CharacterSkill) -> void:
	var takeoff: HediffDefinition = null
	if hediff_registry != null:
		takeoff = hediff_registry.get_definition("alyosha_takeoff")
	if takeoff == null:
		Reject.warn("技能", "缺少起飞 Hediff 定义 alyosha_takeoff", str(skill.id))
	var action: HighGroundAction = HighGroundAction.new(
		actor, session.event_sink(), skill.shots, null, takeoff)
	await apply_character_skill(actor, skill, action)


## 枭首：点相邻尸体格，销毁尸体换 1 层头颅 + 枭首光环（敌人 DMGPLUS-1）
func cast_headhunt(actor: UnitState, skill: CharacterSkill, cell: Vector2i) -> void:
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
	await apply_character_skill(actor, skill, action, cell)


## 颅具链枷：消耗全部头颅，段数 = 1 + 头颅层数，每段 6 点不可闪避伤害
func cast_flail(actor: UnitState, target: UnitState, skill: CharacterSkill) -> void:
	var action: FlailAction = FlailAction.new(
		actor, target, session.units, balance, session.event_sink())
	await apply_character_skill(actor, skill, action, scenario.grid.get_cell_of(target.unit_id))


## 与海为敌：被控敌人自杀（留尸、不算击杀）、刷新伴尔共沦、清加冕易伤
func cast_sea_suicide(actor: UnitState, skill: CharacterSkill) -> void:
	if actor.controlled_ids().is_empty():
		Reject.warn("技能", "没有处于控制中的敌人", str(skill.id))
		hud.set_hud("没有处于控制中的敌人")
		return
	var crown_id: String = "control_crown"
	var action: SeaSuicideAction = SeaSuicideAction.new(
		actor, &"vodyanitsa_charm", crown_id, session.event_sink())
	action.units = session.units
	await apply_character_skill(actor, skill, action)


## 分裂人：第二段命中公式属于 systems/combat，UI 不再计算；动作层持有 RNG。
func cast_splitter(actor: UnitState, target: UnitState, skill: CharacterSkill) -> void:
	var action: SplitterAction = SplitterAction.new(
		actor, target, balance, session.event_sink(), null, true, session.rng,
		skill.segments, skill.per_segment)
	await apply_character_skill(actor, skill, action, scenario.grid.get_cell_of(target.unit_id))


## 抱起 / 放下（唯一入口）：
##   · 手里空着 -> 进入选目标模式（绿框高亮正交 range 格内的倒地幸存者）；
##   · 手里抱着人 -> 再点一次就是放下（0 AP 的开关，不额外占按钮）。
func cast_carry(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or scenario == null:
		Reject.warn("抱起", "没有抱人者或场景", str(skill.id))
		return
	if actor.is_carrying():
		var carried: UnitState = scenario.unit_by_id(actor.carrying_id())
		if carried == null:
			Reject.warn("抱起", "抱着的人不在场上了（u%d）" % actor.carrying_id(), str(skill.id))
			hud.set_hud("抱着的人不在场上了")
			return
		var drop: CarryAction = CarryAction.new(actor, carried, grid, session.event_sink())
		drop.picking_up = false
		drop.radius = CarryAction.range_from_skill(skill)
		await apply_character_skill(actor, skill, drop)
		if host != null and host.has_method("sync_carry_views"):
			host.sync_carry_views()
		return
	var radius: int = CarryAction.range_from_skill(skill)
	selection.begin_skill_target(actor.unit_id, skill.id, radius, 1, false, true)
	hud.set_hud("选择正上/下/左/右 %d 格内倒地的幸存者抱起（右键/Esc 取消）" % radius)
	host._sync_view()


## 抱起目标（点中幸存者后由意图层转进来）：校验 + 提交，拒绝时给玩家看得见的原因。
func cast_carry_target(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("抱起", "没有抱人者或目标", str(skill.id))
		host._clear_selection()
		return
	var radius: int = CarryAction.range_from_skill(skill)
	var check: Dictionary = CarryAction.can_pick_up(actor, target, grid, radius)
	if not bool(check["ok"]):
		# 禁止静默失败（AGENTS §11）：控制台 + HUD 双通道，测试能断言
		Reject.warn("抱起", str(check["reason"]), "u%d -> u%d" % [actor.unit_id, target.unit_id])
		hud.set_hud("抱不起来：%s" % str(check["reason"]))
		host._clear_selection()
		return
	var action: CarryAction = CarryAction.new(actor, target, grid, session.event_sink())
	action.radius = radius
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))
	if host != null and host.has_method("sync_carry_views"):
		host.sync_carry_views()


## 提交角色技能动作 + 推进 + 冷却 + 反馈
func apply_character_skill(actor: UnitState, skill: CharacterSkill, action: BattleAction,
		effect_cell: Vector2i = Vector2i(-1, -1), effect_direction: Vector2i = Vector2i.ZERO) -> void:
	if action == null:
		Reject.warn("技能", "动作构造失败", str(skill.id))
		return
	var cell: Vector2i = effect_cell
	if cell.x < 0:
		cell = grid.get_cell_of(actor.unit_id)
	host.play_skill_effect(str(skill.id), cell, effect_direction, actor.unit_id)
	# 来源标记：session.submit 看到它会发一条 SKILL_USED（飘字层 →「技能：【…】」）
	action.skill_id = skill.id
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("施放：%s" % skill.display_name)
	await host._advance_until_player_turn()
	if skill.cd > 0:
		actor.set_skill_cd(skill.id, skill.cd)
	# 技能刚用完就刷新，按钮/面板立即变灰，不等下一回合。
	# 必须走场景的包装：裸调会给 door_adjacent 一个 false 默认值，
	# 于是**放完技能后开门按钮就消失**（真机 2026-12-05 事故，与刷波次那次同源）。
	# 推进之后「当前单位」可能已经换人（技能结束回合）：刷新必须跟着**当前单位**，
	# 否则会把技能栏改回上一个人（用户 2026-12-06 报障）。
	var shown: UnitState = session.current_unit()
	host._refresh_skill_bar(shown if shown != null else actor)
	hud.refresh_info_panel()
	hud.refresh_top_bar(session.current_unit())
	if on_shot_fired.is_valid() and action is SplitterAction:
		on_shot_fired.call(actor.unit_id, "main")
