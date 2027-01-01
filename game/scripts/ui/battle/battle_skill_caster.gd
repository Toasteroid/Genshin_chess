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
			var action: HediffSelfAction = HediffSelfAction.new(
				actor, definition, session.event_sink(), AiSkillActions.skill_cost(actor, skill))
			await apply_character_skill(actor, skill, action)
		"defense_buff":
			cast_defense_buff(actor, skill)
		"self_shield":
			cast_self_shield(actor, skill)
		"burning":
			var burn_reach: int = maxi(1, int(skill.range_tiles.to_int()))
			selection.begin_skill_direction(actor.unit_id, skill.id, burn_reach)
			hud.set_hud("选择方向：点正上/正下/正左/正右 1~%d 格（纵火狂正前方 %d 格，不分敌我），右键/Esc 取消" % [burn_reach, burn_reach])
			host._sync_view()
		"area_strike":
			selection.begin_skill_target(actor.unit_id, skill.id, -1, 1)
			hud.set_hud("选择燃烧羽翼中心：点一名绿色虚线内的敌人（以其所在格为中心，5×5 去四角），右键/Esc 取消")
			host._sync_view()
		"rocket_burst":
			var rocket_reach: int = maxi(1, int(skill.range_tiles.to_int()))
			selection.begin_skill_target(actor.unit_id, skill.id, rocket_reach, 1, false, false, false, false, false, true)
			hud.set_hud("选择 %d 格内、有视线的敌人（明媚的春光，每场 1 次），右键/Esc 取消" % rocket_reach)
			host._sync_view()
		"shield_bash":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, false, false, false, true, false)
			hud.set_hud("选择正交相邻的敌人（盾击），右键/Esc 取消")
			host._sync_view()
		"splitter":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1)
			hud.set_hud("选择分裂人的目标（近战 1 格），右键/Esc 取消")
			host._sync_view()
		"control":
			if selection.mode == SelectionState.Mode.SKILL_TARGET and selection.pending_skill_id == skill.id:
				if selection.pending_targets.is_empty():
					Reject.warn("技能:%s" % str(skill.id), "无效技能：未选择目标")
					hud.set_hud("无效技能：未选择目标")
					host._sync_view()
					return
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
		"net":
			cast_net(actor, skill)
		"ap_refill":
			cast_ap_refill(actor, skill)
		"blink":
			cast_blink(actor, skill)
		"rob":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1)
			hud.set_hud("选择相邻的敌人（劫越），右键/Esc 取消")
			host._sync_view()
		"vanishing":
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1)
			hud.set_hud("选择相邻的敌人（来去无踪），右键/Esc 取消")
			host._sync_view()
		"target_destroy":
			if _adjacent_target_cells(actor).is_empty():
				Reject.warn("技能", "身旁 8 格内没有高价值物品", str(skill.id))
				hud.set_hud("%s不可用：身旁 8 格内没有高价值物品" % skill.display_name)
				host._clear_selection()
				return
			selection.begin_skill_target(actor.unit_id, skill.id, 1, 1, false, false, false, false, false, false, true)
			hud.set_hud("选择身旁 8 格内 1 个高价值物品（%s），右键/Esc 取消" % skill.display_name)
			host._sync_view()
		"target_sweep":
			cast_target_sweep(actor, skill)
		"cover_break":
			cast_cover_break(actor, skill)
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
	# 心控的数值与附带 Hediff 全部来自技能 JSON（同一份 ControlAction 服务伴尔共沦 / 心灵的终结）：
	#   servant_hediff / crown_hediff（伴尔共沦才有）+ chance_base / will_penalty / duration_turns / heal_to_full
	var servant: HediffDefinition = _skill_hediff(skill, "servant_hediff")
	var crown: HediffDefinition = _skill_hediff(skill, "crown_hediff")
	var action: ControlAction = ControlAction.new(
		actor, targets, balance, session.rng, servant, crown, session.event_sink(), null, skill.raw,
		scenario.units if scenario != null else [])
	await apply_character_skill(actor, skill, action)


## 技能 JSON 里点名的 Hediff（缺省 / 找不到都返回 null，不静默猜）。
func _skill_hediff(skill: CharacterSkill, key: String) -> HediffDefinition:
	var hediff_id: String = str(skill.raw.get(key, ""))
	if hediff_id.is_empty() or hediff_registry == null:
		return null
	return hediff_registry.get_definition(hediff_id)


## 地形战术：方向确定的瞬间射出冰块
func cast_terrain(actor: UnitState, skill: CharacterSkill, direction: Vector2i) -> void:
	var unit_dir: Vector2i = cardinal_direction(direction)
	# 小人先转向发射方向，再让蓝色块从枪口方向飞出去。
	if host.unit_views != null:
		host.unit_views.face_toward_cell(actor.unit_id,
			scenario.grid.get_cell_of(actor.unit_id) + unit_dir)
	var action: TerrainTacticAction = TerrainTacticAction.new(
		actor, unit_dir, scenario.grid, session.units, session.rng, session.event_sink(),
		null, skill.max_tiles)
	await apply_character_skill(actor, skill, action, Vector2i(-1, -1), unit_dir)


## 方向型技能统一入口：按 effect 分发（地形战术 / 纵火狂），不再在意图层写死某一个技能。
func cast_direction_skill(actor: UnitState, skill: CharacterSkill, direction: Vector2i) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者或技能", str(skill.id if skill != null else &""))
		return
	match skill.effect:
		"terrain_tactic":
			cast_terrain(actor, skill, direction)
		"burning":
			cast_burning(actor, skill, direction)
		_:
			Reject.warn("技能", "方向技能机制未实现：%s" % skill.effect, str(skill.id))
			hud.set_hud("技能机制未实现：%s" % skill.effect)
			host._clear_selection()


## 正交四方向归一化（远处格也映射成同一方向单位向量）。
static func cardinal_direction(direction: Vector2i) -> Vector2i:
	if direction.x != 0:
		return Vector2i(signi(direction.x), 0)
	if direction.y != 0:
		return Vector2i(0, signi(direction.y))
	return Vector2i.ZERO


## 纵火狂（受控/我方操作）：喷火枪一次远程射击，正前方 3 格不分敌我；命中率、燃烧全部走现有 Action。
func cast_burning(actor: UnitState, skill: CharacterSkill, direction: Vector2i) -> void:
	if actor == null or skill == null or scenario == null or grid == null:
		Reject.warn("技能", "没有施法者或棋盘", str(skill.id if skill != null else &""))
		return
	var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff) if hediff_registry != null else null
	if definition == null:
		Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
		hud.set_hud("技能数据有误：%s" % skill.hediff)
		host._clear_selection()
		return
	var unit_dir: Vector2i = cardinal_direction(direction)
	if unit_dir == Vector2i.ZERO:
		Reject.warn("技能", "没有有效方向", str(skill.id))
		hud.set_hud("请选择正上/正下/正左/正右方向")
		host._clear_selection()
		return
	if host.unit_views != null:
		host.unit_views.face_toward_cell(actor.unit_id, grid.get_cell_of(actor.unit_id) + unit_dir)
	var action: IgniteAction = IgniteAction.new(
		actor, grid, scenario.units, unit_dir, definition, AiSkillActions.skill_cost(actor, skill),
		session.rng, session.event_sink(), skill.id, skill.cd, balance)
	await apply_character_skill(actor, skill, action, grid.get_cell_of(actor.unit_id), unit_dir)


## 防御强化·I（受控队长/我方操作）：自身 + 直线距离最近的 1 名同阵营单位（与 AI 共用 nearest_ally 规则）。
func cast_defense_buff(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or skill == null or scenario == null or grid == null:
		Reject.warn("技能", "没有施法者或棋盘", str(skill.id if skill != null else &""))
		return
	var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff) if hediff_registry != null else null
	if definition == null:
		Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
		hud.set_hud("技能数据有误：%s" % skill.hediff)
		return
	var targets: Array[UnitState] = [actor]
	var nearest: UnitState = AiSkillPicker.nearest_ally(actor, scenario.units, grid)
	if nearest != null and nearest != actor:
		targets.append(nearest)
	var action: DefenseBuffAction = DefenseBuffAction.new(
		actor, targets, definition, AiSkillActions.skill_cost(actor, skill),
		session.event_sink(), skill.id, skill.cd)
	await apply_character_skill(actor, skill, action)


## 龟裂皮肤（受控异变者/我方操作）：立刻获得技能数据里的 SHIELD（受技能盾上限 10 限制）。
func cast_self_shield(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者", str(skill.id if skill != null else &""))
		return
	if skill.shield <= 0.0:
		Reject.warn("技能", "护盾数值无效", str(skill.id))
		hud.set_hud("技能数据有误：护盾数值为 0")
		return
	var action: SelfShieldAction = SelfShieldAction.new(
		actor, skill.shield, AiSkillActions.skill_cost(actor, skill),
		session.event_sink(), skill.id, skill.cd)
	await apply_character_skill(actor, skill, action)


## 钢铁般的至冬人（受控塔卫/我方操作）：目标已选；正交相邻、击退 6 格、迷茫，全部由 Action 再校验。
func cast_shield_bash(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null or scenario == null or grid == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff) if hediff_registry != null else null
	if definition == null:
		Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
		hud.set_hud("技能数据有误：%s" % skill.hediff)
		host._clear_selection()
		return
	var action: ShieldBashAction = ShieldBashAction.new(
		actor, target, grid, definition, scenario.units, AiSkillActions.skill_cost(actor, skill),
		session.event_sink(), skill.id, skill.cd)
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 明媚的春光（受控异变者/我方操作）：目标已选；射程/视线/每场次数由 RocketBurstAction 再校验。
func cast_rocket_burst(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null or scenario == null or grid == null or balance == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var action: RocketBurstAction = RocketBurstAction.new(
		actor, target, grid, maxi(1, int(skill.range_tiles.to_int())), maxi(1, skill.shots),
		float(skill.damage), balance, session.rng, session.event_sink(),
		AiSkillActions.skill_cost(actor, skill), skill.id, skill.cd)
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 延迟区域轰炸（受控炮手/我方操作）：目标已选；以目标所在格为中心登记预告区（形状来自技能数据：
## radius + skip_corners），下个自己回合开始前落弹。
func cast_area_strike(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null or scenario == null or grid == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var center: Vector2i = grid.get_cell_of(target.unit_id)
	var action: AreaStrikeCastAction = AreaStrikeCastAction.new(
		actor, [center], grid, scenario.units, session.event_sink(),
		AiSkillActions.skill_cost(actor, skill), str(skill.id), skill.damage,
		maxi(1, int(round(skill.radius))), skill.cd, skill.skip_corners)
	action.skill_id = skill.id
	await apply_character_skill(actor, skill, action, center)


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


## 掷网（车尔尼）：进入目标选择（射程 = 主武器射程；单手剑=1 格，换远程则随武器）
func cast_net(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者", str(skill.id if skill != null else &""))
		return
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id) if scenario != null else null
	if weapon == null or weapon.definition == null:
		Reject.warn("技能", "掷网需要主武器射程", str(skill.id))
		hud.set_hud("掷网需要主武器射程")
		return
	var range_tiles: int = maxi(1, int(ceil(float(weapon.definition.max_range))))
	selection.begin_skill_target(actor.unit_id, skill.id, range_tiles, 1)
	hud.set_hud("选择主武器射程（%d 格）内的一名敌人（掷网），右键/Esc 取消" % range_tiles)
	host._sync_view()


## 掷网：目标已选，构造动作（必定命中 → 挂【被困网中】；成功才扣每场次数）
func cast_net_target(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff) if hediff_registry != null else null
	if definition == null:
		Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
		hud.set_hud("技能数据有误：%s" % skill.hediff)
		host._clear_selection()
		return
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id) if scenario != null else null
	var range_tiles: float = float(weapon.definition.max_range) if weapon != null and weapon.definition != null else 1.0
	var action: NetThrowAction = NetThrowAction.new(
		actor, target, grid, range_tiles, definition, session.event_sink(),
		AiSkillActions.skill_cost(actor, skill), skill.id)
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 大喘气（车尔尼）：AP 恰为 1 时回到 2；0 AP
func cast_ap_refill(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者", str(skill.id if skill != null else &""))
		return
	var action: ApRefillAction = ApRefillAction.new(
		actor, skill.require_ap if skill.require_ap >= 0 else 1, 2, session.event_sink(), skill.id)
	await apply_character_skill(actor, skill, action)


## 翔闪（西蒙）：起飞（持续无限）+ 挂【翔闪】Hediff；0 AP
func cast_blink(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or skill == null:
		Reject.warn("技能", "没有施法者", str(skill.id if skill != null else &""))
		return
	var definition: HediffDefinition = hediff_registry.get_definition(skill.hediff) if hediff_registry != null else null
	if definition == null:
		Reject.warn("技能", "Hediff 不存在：%s" % skill.hediff, str(skill.id))
		hud.set_hud("技能数据有误：%s" % skill.hediff)
		return
	var action: BlinkTakeoffAction = BlinkTakeoffAction.new(actor, definition, session.event_sink(), skill.id)
	await apply_character_skill(actor, skill, action)


## 劫越（萨拉）：目标已选，构造动作（近战命中率成败；成功偷走未持有武器并禁用）
func cast_rob(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var action: RobAction = RobAction.new(
		actor, target, scenario, grid, balance, session.rng, session.event_sink(),
		AiSkillActions.skill_cost(actor, skill), skill.id)
	action.loot_callback = Callable(session, "record_loot")
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id))


## 来去无踪（萨拉）：目标已选，构造动作（4 点必中固定伤害 + 远离目标跳到最远合法格）
func cast_vanishing(actor: UnitState, skill: CharacterSkill, target: UnitState) -> void:
	if actor == null or target == null:
		Reject.warn("技能", "目标失效", str(skill.id if skill != null else &""))
		host._clear_selection()
		return
	var action: VanishingAction = VanishingAction.new(
		actor, target, grid, balance, session.event_sink(),
		ApEconomy.fixed_cost(skill.ap_cost, skill.ends_turn), skill.id,
		float(skill.damage if skill.damage > 0 else 4), maxi(1, skill.step_distance if skill.step_distance > 0 else 4))
	await apply_character_skill(actor, skill, action, grid.get_cell_of(target.unit_id), grid.get_cell_of(target.unit_id) - grid.get_cell_of(actor.unit_id))


## 身旁 8 格内所有可破坏道具格（固定顺序，确定性）——狂野打击/范围扫击/破坏打击共用
const ADJACENT_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]


func _adjacent_target_cells(actor: UnitState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if actor == null or grid == null or scenario == null or scenario.targets == null:
		return out
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	if origin.x < 0:
		return out
	for offset: Vector2i in ADJACENT_OFFSETS:
		var cell: Vector2i = origin + offset
		if grid.is_inside(cell) and scenario.targets.has(cell):
			out.append(cell)
	return out


## 狂野打击（目标已由 SKILL_TARGET 选中）：无视 HP 摧毁 1 个相邻高价值物品
func cast_target_destroy(actor: UnitState, skill: CharacterSkill, cell: Vector2i) -> void:
	if actor == null or scenario == null or scenario.targets == null:
		Reject.warn("技能", "缺少目标状态", str(skill.id if skill != null else &""))
		return
	var action: TargetDestroyAction = TargetDestroyAction.new(
		actor, cell, grid, scenario.targets, session.event_sink(),
		AiSkillActions.skill_cost(actor, skill), str(skill.id))
	var reason: String = action.reject_reason()
	if not reason.is_empty():
		Reject.warn("技能", "%s目标非法：%s" % [skill.display_name, reason], str(skill.id))
		hud.set_hud("%s目标非法：%s" % [skill.display_name, reason])
		host._clear_selection()
		return
	await apply_character_skill(actor, skill, action, cell)


## 范围扫击：对身旁 8 格内所有高价值物品造成固定伤害（默认 5）；无目标拒绝并留痕
func cast_target_sweep(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or scenario == null or scenario.targets == null:
		Reject.warn("技能", "缺少目标状态", str(skill.id if skill != null else &""))
		return
	if _adjacent_target_cells(actor).is_empty():
		Reject.warn("技能", "身旁 8 格内没有高价值物品", str(skill.id))
		hud.set_hud("%s不可用：身旁 8 格内没有高价值物品" % skill.display_name)
		host._clear_selection()
		return
	var action: TargetAreaDamageAction = TargetAreaDamageAction.new(
		actor, grid, scenario.targets, session.event_sink(), AiSkillActions.skill_cost(actor, skill),
		str(skill.id), maxi(1, skill.damage if skill.damage > 0 else 5), 1, false)
	await apply_character_skill(actor, skill, action)


## 破坏打击：打碎身旁 8 格内所有全身掩体 + 对高价值物品造成固定伤害（默认 1）；无事可做时拒绝
func cast_cover_break(actor: UnitState, skill: CharacterSkill) -> void:
	if actor == null or scenario == null:
		Reject.warn("技能", "缺少目标状态", str(skill.id if skill != null else &""))
		return
	if not _has_adjacent_cover(actor) and _adjacent_target_cells(actor).is_empty():
		Reject.warn("技能", "身旁 8 格内没有可破坏的全身掩体或高价值物品", str(skill.id))
		hud.set_hud("%s不可用：身旁没有可破坏的全身掩体" % skill.display_name)
		host._clear_selection()
		return
	var action: CoverBreakAction = CoverBreakAction.new(
		actor, grid, scenario.targets, session.event_sink(), AiSkillActions.skill_cost(actor, skill),
		str(skill.id), maxi(1, skill.damage if skill.damage > 0 else 1))
	await apply_character_skill(actor, skill, action)


func _has_adjacent_cover(actor: UnitState) -> bool:
	if actor == null or grid == null:
		return false
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	if origin.x < 0:
		return false
	for offset: Vector2i in ADJACENT_OFFSETS:
		var cell: Vector2i = origin + offset
		if grid.is_inside(cell) and not grid.is_door(cell) \
				and grid.get_cell_kind(cell) == CellKind.Type.IMPASSABLE_COVER:
			return true
	return false


## 提交角色技能动作 + 推进 + 冷却 + 反馈
func apply_character_skill(actor: UnitState, skill: CharacterSkill, action: BattleAction,
		effect_cell: Vector2i = Vector2i(-1, -1), effect_direction: Vector2i = Vector2i.ZERO) -> void:
	if action == null:
		Reject.warn("技能", "动作构造失败", str(skill.id))
		return
	var cell: Vector2i = effect_cell
	if cell.x < 0:
		cell = grid.get_cell_of(actor.unit_id)
	var ap_before: int = actor.get_ap()
	host.play_skill_effect(str(skill.id), cell, effect_direction, actor.unit_id)
	# 来源标记：session.submit 看到它会发一条 SKILL_USED（飘字层 →「技能：【…】」）
	action.skill_id = skill.id
	player_source.push_action(action)
	host._clear_selection()
	hud.set_hud("施放：%s" % skill.display_name)
	await host._advance_until_player_turn()
	# 技能数据 end_turn=true：若动作已经花了 AP 但仍有余 AP（如 AP1 的防御强化/纵火狂），
	# 由玩家来源正式请求结束该单位回合，再由唯一推进入口切到下一个我方单位。
	# 动作被拒（未花 AP）时不结束回合；AP 已归零时单位回合动作自己会结束，不重复请求。
	if skill.ends_turn and actor.get_ap() < ap_before and actor.get_ap() > 0 \
			and session.current_unit() != null and session.current_unit().unit_id == actor.unit_id \
			and host.input_unit_id == actor.unit_id:
		player_source.request_end_turn(actor.unit_id)
		host._clear_selection()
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
