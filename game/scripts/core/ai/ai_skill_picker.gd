class_name AiSkillPicker
extends RefCounted
## 逻辑层：AI 的「先放技能」判定（从 v1 AiBrain 迁出，行为不变）。
##
## 覆盖：治疗（绷带）/ 敌方主动技能（精确瞄准、防御强化、纵火狂）。
## 角色伤害技能（分裂人/颅具链枷/枭首/心控/地形战术）目前**没有** AI 执行链，
## 这里会 push_warning 说明「技能可用但 AI 不会放」，绝不静默吞掉。
##
## 纯判定：不改状态、不建 Action，只产出 AiDecision。

const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")
const CombatTargetingClass = preload("res://scripts/systems/combat/targeting.gd")

## 「技能可用但 AI 不会放」只警告一次（按 技能id+单位 去重），避免刷屏。
static var _warned: Dictionary = {}


static func pick(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	allies: Array,
	grid: GridState,
	skills: Array,
	weights: AiWeights,
	scenario: BattleScenario = null
) -> AiDecision:
	var heal: AiDecision = _decide_heal(actor, allies, grid, weights)
	if heal != null:
		return heal
	var enemy_skill: AiDecision = _decide_enemy_skill(
		actor, actor_cell, weapon, targets, allies, grid, skills, weights, scenario)
	if enemy_skill != null:
		return enemy_skill
	_warn_unhandled(actor, skills)
	return null


## AI 目前会执行的技能形态（其余一律警告）。
static func _handled(actor: UnitState, skill: CharacterSkill) -> bool:
	if skill == null:
		return true
	if skill.targets == "self" and not skill.hediff.is_empty():
		return true
	if skill.targets == "self_and_nearest":
		return true
	if skill.effect == "burning":
		return true
	if skill.effect == "area_strike" or skill.effect == "shield_bash" \
			or skill.effect == "rocket_burst" or skill.effect == "self_shield" \
			or skill.effect == "control" or skill.effect == "storm" or skill.effect == "melee_burst" or skill.effect == "summon" 			or skill.effect == "ally_buff":
		return true
	return false


## 可用、但当前 AI 不会执行的技能：留下证据（AGENTS §11 禁止静默失败）。
static func _warn_unhandled(actor: UnitState, skills: Array) -> void:
	if actor == null:
		return
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if skill == null or not _skill_ready(actor, skill):
			continue
		if _handled(actor, skill):
			continue
		var key: String = "%d:%s" % [actor.unit_id, str(skill.id)]
		if _warned.has(key):
			continue
		_warned[key] = true
		push_warning("[AI] u%d 的技能 %s（effect=%s）可用但没有 AI 执行链，本回合不会施放"
			% [actor.unit_id, str(skill.id), skill.effect])


# ---------------------------------------------------------------- 敌方主动技能

static func _decide_enemy_skill(
	actor: UnitState,
	actor_cell: Vector2i,
	weapon: WeaponState,
	targets: Array,
	allies: Array,
	grid: GridState,
	skills: Array,
	weights: AiWeights = null,
	scenario: BattleScenario = null
) -> AiDecision:
	if actor == null or not actor.is_active() or skills.is_empty():
		return null
	# 释放战犬（vol5 战犬训练员，模块清单 §3.6）：入场第一手必定施放（uses_per_battle 1，_skill_ready 已看次数）→ 排最前
	for raw: Variant in skills:
		var summon_skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, summon_skill) or summon_skill.effect != "summon":
			continue
		var summon_decision: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_SUMMON, "enemy_summon")
		summon_decision.skill_id = summon_skill.id
		summon_decision.skill_label = summon_skill.display_name
		return summon_decision
	# 心灵的终结（控制 1 名我方单位，持续 1 回合）：文档「就绪时优先使用」，所以排在最前。
	# 目标：射程内、活跃、未被控、非控制免疫（意志如钢会让技能无效化，别把 CD 浪费在它身上）；
	# 优先持远程主武器的我方单位（文档），其次最近。
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "control":
			continue
		# AI 只自动施放**有限时长**的心控（心灵的终结：duration_turns 1）。
		# 永久心控（伴尔共沦 duration_turns 0）是玩家专属的招牌技能：AI 代打（ai_controls_player / 测试）
		# 时自动放它会改写既有流程基线（test_ui_battle_bandage 等 8 个套件因此变红）。
		if int(skill.raw.get("duration_turns", 0)) <= 0:
			continue
		var charm_target: UnitState = _best_control_target(
			actor, actor_cell, targets, grid, skill, scenario)
		if charm_target == null:
			continue
		var charm: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_CONTROL, "enemy_control")
		charm.skill_id = skill.id
		charm.skill_label = skill.display_name
		charm.skill_target_ids = [charm_target.unit_id]
		return charm
	# 全屏强制位移（暴风）：场上所有单位向下失衡移动，不需要选目标，CD 好了就放。
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "storm":
			continue
		var storm: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_STORM, "enemy_storm")
		storm.skill_id = skill.id
		storm.skill_label = skill.display_name
		return storm
	# 【权能法度】：近战 3 连击。相邻（切比雪夫 1 格）有敌人时才放；真正的合法性仍由 AttackResolver 判。
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "melee_burst":
			continue
		var burst_target: UnitState = _best_melee_target(actor_cell, targets, grid)
		if burst_target == null:
			continue
		var burst: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_MELEE_BURST, "enemy_melee_burst")
		burst.skill_id = skill.id
		burst.skill_label = skill.display_name
		burst.skill_target_ids = [burst_target.unit_id]
		return burst
	# 【教条】/【信息支援】等「N 名友方」增益：凑得到人（含自己）就放。
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "ally_buff":
			continue
		var is_ally_buff: bool = skill.targets == "allies"
		# 对敌 buff（政委【冷峻无情的至冬人】=恐惧）：只在近身接敌时使用（数据 ai_near_range，0 = 不限）。
		# 用户 2026-12-30 bug 6 + spec：政委「只有在离我方单位近的时候」才放恐惧。
		if not is_ally_buff:
			var near_range: int = int(skill.raw.get("ai_near_range", 0))
			if near_range > 0:
				var nearest_hostile: int = 1 << 30
				for raw_t: Variant in targets:
					var hostile: UnitState = raw_t as UnitState
					if hostile == null or not hostile.is_active():
						continue
					var hc: Vector2i = grid.get_cell_of(hostile.unit_id)
					if hc.x < 0:
						continue
					nearest_hostile = mini(nearest_hostile, BoardMetrics.chebyshev(actor_cell, hc))
				if nearest_hostile > near_range:
					continue
		var pool: Array = allies if is_ally_buff else targets
		var blessed: Array[int] = _pick_buff_targets(actor, pool, grid, skill.hediff,
			maxi(1, skill.max_targets), is_ally_buff)
		if blessed.is_empty():
			continue
		var bless: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_ALLY_BUFF, "enemy_ally_buff")
		bless.skill_id = skill.id
		bless.skill_label = skill.display_name
		bless.skill_target_ids = blessed
		return bless
	# 精确瞄准 / 自身增益 / 藏匿（0~2 AP，看技能数据）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill):
			continue
		if skill.targets == "self" and not skill.hediff.is_empty():
			if actor.has_hediff(skill.hediff) or weapon == null:
				continue
			# 藏匿类（结束回合的隐身）：若我方仍在显形圈内，藏了也会立刻被显形 —— 先逃跑。
			if skill.ends_turn and _would_reveal_immediately(actor, actor_cell, targets, grid, skill, scenario):
				continue
			var aim: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AIM, "enemy_aim")
			aim.skill_id = skill.id
			aim.skill_label = skill.display_name
			return aim
	# 防御强化（自身 + 最近友军）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill):
			continue
		if skill.targets != "self_and_nearest":
			continue
		if not skill.hediff.is_empty() and actor.has_hediff(skill.hediff):
			continue
		var nearest: UnitState = nearest_ally(actor, allies, grid)
		var defense: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_DEFENSE, "enemy_defense")
		defense.skill_id = skill.id
		defense.skill_label = skill.display_name
		defense.skill_target_ids = [actor.unit_id]
		if nearest != null:
			defense.skill_target_ids.append(nearest.unit_id)
		return defense
	# 纵火狂（正前方 3 格，含敌我）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "burning":
			continue
		var direction: Vector2i = _line_direction_to_nearest(actor_cell, targets, grid)
		if direction == Vector2i.ZERO:
			continue
		if not _has_unit_in_line(actor, actor_cell, direction, grid, targets, allies):
			continue
		var burn: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_BURN, "enemy_burn")
		burn.skill_id = skill.id
		burn.skill_label = skill.display_name
		burn.direction = direction
		return burn
	# 龟裂皮肤（自身护盾，AP0 CD1）：护盾低于上限就放
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "self_shield":
			continue
		var cap: float = actor.skill_shield_cap()
		if cap > 0.0 and actor.get_shield() >= cap:
			continue
		var shield_decision: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_SHIELD, "enemy_shield")
		shield_decision.skill_id = skill.id
		shield_decision.skill_label = skill.display_name
		return shield_decision
	# 延迟区域轰炸（燃烧羽翼单落点 / 火力支援 3 个 3×3 落点）：
	# 先确保站位（有 2 AP 时若站位不好先移动，移动后 1 AP 再放仍能结束回合）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "area_strike":
			continue
		# 站位门只在「移动后仍能施放」（AP 可变：燃烧羽翼 [2,1]）时成立；
		# 固定 2 AP 的技能（火力支援）若因站位放弃施放，移动后就再也放不出来 —— 那是停滞而不是走位。
		if skill.ap_variable and actor.get_ap() >= 2 \
				and not _artillery_position_ok(actor, actor_cell, targets, allies, grid, weights):
			continue
		var area_centers: Array[int] = _pick_area_centers(targets, grid,
			maxi(1, int(round(skill.radius))), skill.skip_corners, maxi(1, skill.max_targets))
		if area_centers.is_empty():
			continue
		var area: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AREA, "enemy_area")
		area.skill_id = skill.id
		area.skill_label = skill.display_name
		if area_centers.size() <= 1:
			var center: Vector2i = grid.get_cell_of(area_centers[0])
			if center.x < 0:
				continue
			area.dest_cell = center
		else:
			area.skill_target_ids = area_centers
		return area
	# 钢铁般的至冬人（正交相邻盾击）：没贴到人就不放，先去移动（移动后 1 AP 可盾击结束回合）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "shield_bash":
			continue
		var bash_target: UnitState = _best_bash_target(actor, actor_cell, targets, grid, scenario)
		if bash_target == null:
			continue
		var bash: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_BASH, "enemy_bash")
		bash.skill_id = skill.id
		bash.skill_label = skill.display_name
		bash.target_unit_id = bash_target.unit_id
		return bash
	# 明媚的春光（喀秋莎）：自己回合内射程 16 有可见目标就立刻开火（每场 1 次，结束回合）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "rocket_burst":
			continue
		var rocket_target: UnitState = _best_rocket_target(
			actor, actor_cell, targets, grid, maxi(1, skill.range_tiles.to_int()))
		if rocket_target == null:
			continue
		var rocket: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_ROCKET, "enemy_rocket")
		rocket.skill_id = skill.id
		rocket.skill_label = skill.display_name
		rocket.target_unit_id = rocket_target.unit_id
		return rocket
	return null


## 心控目标：射程内（range 为空 / 非数字 = 不限距离）、活跃、未被控、非控制免疫；
## 优先持远程主武器者，其次最近（同分按 unit_id，确定性）。
## 「N 名友方」的挑选（§3.13 唯一实现）：施放者自己 + 同阵营活跃单位里，排除已带同一 Hediff 的；
## 按 距施放者距离 → unit_id 升序，取前 max_targets 个。返回 unit_id 数组。
static func _pick_buff_targets(actor: UnitState, source: Array, grid: GridState,
		hediff_id: String, max_n: int, include_self: bool) -> Array[int]:
	if actor == null or hediff_id.is_empty():
		return []
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	var pool: Array = []
	if include_self:
		pool.append(actor)
	for raw: Variant in source:
		var candidate: UnitState = raw as UnitState
		if candidate == null or candidate.unit_id == actor.unit_id:
			continue
		if include_self and candidate.side != actor.side:
			continue
		pool.append(candidate)
	var scored: Array = []
	for raw2: Variant in pool:
		var unit: UnitState = raw2 as UnitState
		if unit == null or not unit.is_active() or not unit.can_be_targeted():
			continue
		if unit.has_hediff(hediff_id):
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		var dist: int = 0 if unit.unit_id == actor.unit_id else maxi(absi(cell.x - origin.x), absi(cell.y - origin.y))
		scored.append({"unit_id": unit.unit_id, "dist": dist})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["dist"]) != int(b["dist"]):
			return int(a["dist"]) < int(b["dist"])
		return int(a["unit_id"]) < int(b["unit_id"]))
	var out: Array[int] = []
	for entry: Dictionary in scored:
		if out.size() >= maxi(1, max_n):
			break
		out.append(int(entry["unit_id"]))
	return out


## 相邻（切比雪夫 1 格）里最近的一个目标；同距按 unit_id 升序（确定性）。
static func _best_melee_target(actor_cell: Vector2i, targets: Array, grid: GridState) -> UnitState:
	var best: UnitState = null
	var best_dist: int = 999
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active() or not target.can_be_targeted():
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		if cell.x < 0:
			continue
		var dist: int = maxi(absi(cell.x - actor_cell.x), absi(cell.y - actor_cell.y))
		if dist != 1:
			continue
		if dist < best_dist or (dist == best_dist and (best == null or target.unit_id < best.unit_id)):
			best = target
			best_dist = dist
	return best


static func _best_control_target(actor: UnitState, actor_cell: Vector2i, targets: Array,
		grid: GridState, skill: CharacterSkill, scenario: BattleScenario = null) -> UnitState:
	var range_text: String = str(skill.range_tiles)
	var max_range: int = int(range_text) if range_text.is_valid_int() else -1
	var best: UnitState = null
	var best_score: float = INF
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active() or target.is_controlled():
			continue
		if target.has_passive("control_immune"):
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		var distance: int = maxi(absi(cell.x - actor_cell.x), absi(cell.y - actor_cell.y))
		if max_range >= 0 and distance > max_range:
			continue
		var score: float = float(distance) + (0.0 if _has_ranged_main_weapon(target, scenario) else 1000.0)
		if score < best_score:
			best_score = score
			best = target
	return best


static func _has_ranged_main_weapon(target: UnitState, scenario: BattleScenario) -> bool:
	if scenario == null:
		return false
	var weapon: WeaponState = scenario.main_weapon_of(target.unit_id)
	if weapon == null or weapon.definition == null:
		return false
	return not weapon.definition.is_melee()


## 藏匿后是否立刻又会被我方显形圈覆盖（RevealRule 半径来自 Hediff 数据；缺省 1）。
static func _would_reveal_immediately(actor: UnitState, actor_cell: Vector2i, targets: Array,
		grid: GridState, skill: CharacterSkill, scenario: BattleScenario) -> bool:
	var radius: int = 1
	if scenario != null and scenario.hediff_lookup.is_valid():
		var definition: HediffDefinition = scenario.hediff_lookup.call(skill.hediff) as HediffDefinition
		if definition != null and definition.reveal_enemy_within > 0:
			radius = definition.reveal_enemy_within
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
		if target_cell.x < 0:
			continue
		if BoardMetrics.chebyshev(actor_cell, target_cell) <= radius:
			return true
	return false


## 炮手站位是否足够好（离我方够远 + 离友军不太远）。AP=2 且不满足时先移动再施放。
static func _artillery_position_ok(actor: UnitState, actor_cell: Vector2i, targets: Array,
		allies: Array, grid: GridState, weights: AiWeights) -> bool:
	if weights == null:
		return true
	if weights.flee_distance > 0:
		var nearest_enemy: int = 1 << 30
		for raw: Variant in targets:
			var target: UnitState = raw as UnitState
			if target == null or not target.is_active():
				continue
			var cell: Vector2i = grid.get_cell_of(target.unit_id)
			if cell.x < 0:
				continue
			nearest_enemy = mini(nearest_enemy, BoardMetrics.euclidean_tiles(actor_cell, cell))
		if nearest_enemy < weights.flee_distance:
			return false
	if weights.ally_spacing_radius > 0:
		var any_ally: bool = false
		var nearest_ally: int = 1 << 30
		for raw: Variant in allies:
			var ally: UnitState = raw as UnitState
			if ally == null or ally.unit_id == actor.unit_id or not ally.is_active():
				continue
			var cell: Vector2i = grid.get_cell_of(ally.unit_id)
			if cell.x < 0:
				continue
			any_ally = true
			nearest_ally = mini(nearest_ally, BoardMetrics.chebyshev(actor_cell, cell))
		if any_ally and nearest_ally > weights.ally_spacing_radius:
			return false
	return true


## 落弹中心（唯一实现；单落点 = 取 1 个，多落点 = 贪心取 N 个）：
## 每轮在「未被覆盖的活跃敌对单位」所在格里挑 覆盖最多 → 剩余 HP 总和最低 → 行优先（y→x）
## —— 与原燃烧羽翼 _best_area_center 同一条规则，只是可以重复 N 次；选中的区会把它覆盖的单位记下，
## 下一轮不再计分（所以 3 个中心各自打在 3 个不同的人身上）。
## 返回单位 id 数组（落弹中心 = 该单位所在格）；空 = 没有可打的中心。
static func _pick_area_centers(targets: Array, grid: GridState, radius: int, skip_corners: bool,
		max_n: int) -> Array[int]:
	# 用户 2026-12-30 第 2 轮 bug 6（工程兵【火力支援】）：技能口径是「以 3 名我方作战人员为中心，
	# 各自标定 3×3 轰炸区」—— 每个被选中的目标各有一个落弹区，即使两个 3×3 区互相重叠也不合并/不吞掉。
	# 旧代码每选一个中心就把「落在它 3×3 内的其它目标」标成 covered 跳过 → 我方两三个人挨着站时
	# 只登记 1 个轰炸区（用户实测：应出现 2 个只出现了 1 个）。
	# 现在：最多取 max_n 个**不同目标**（不按覆盖去重），按「该 3×3 内目标数 → 血量总和 → 确定性坐标」挑。
	var out: Array[int] = []
	if grid == null or max_n <= 0:
		return out
	var used_centers: Dictionary = {}
	for _pick: int in range(max_n):
		var best_id: int = -1
		var best_cell: Vector2i = Vector2i(-1, -1)
		var best_count: int = 0
		var best_hp: int = 1 << 30
		for raw: Variant in targets:
			var target: UnitState = raw as UnitState
			if target == null or not target.is_active():
				continue
			var center: Vector2i = grid.get_cell_of(target.unit_id)
			if center.x < 0 or used_centers.has(center):
				continue
			var area: Dictionary = {}
			for cell: Variant in AreaStrikeFormulaClass.cells_for(center, radius, skip_corners):
				if cell is Vector2i:
					area[cell] = true
			var count: int = 0
			var hp_sum: int = 0
			for raw2: Variant in targets:
				var unit: UnitState = raw2 as UnitState
				if unit == null or not unit.is_active():
					continue
				var unit_cell: Vector2i = grid.get_cell_of(unit.unit_id)
				if unit_cell.x < 0 or not area.has(unit_cell):
					continue
				count += 1
				hp_sum += unit.get_hp()
			if count <= 0:
				continue
			var better: bool = false
			if count > best_count:
				better = true
			elif count == best_count:
				if hp_sum < best_hp:
					better = true
				elif hp_sum == best_hp and (best_cell.x < 0 or center.y < best_cell.y
						or (center.y == best_cell.y and center.x < best_cell.x)):
					better = true
			if better:
				best_id = target.unit_id
				best_cell = center
				best_count = count
				best_hp = hp_sum
		if best_id < 0:
			break
		out.append(best_id)
		used_centers[best_cell] = true
	return out


## 盾击目标：正交相邻 4 格；优先远程单位（main weapon 非近战），其次高价值（最大 HP/残血），同分 unit_id 升序。
static func _best_bash_target(actor: UnitState, actor_cell: Vector2i, targets: Array,
		grid: GridState, scenario: BattleScenario) -> UnitState:
	var best: UnitState = null
	var best_score: float = -1.0e30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active() or target.side == actor.side or not target.can_be_targeted():
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		if cell.x < 0 or absi(cell.x - actor_cell.x) + absi(cell.y - actor_cell.y) != 1:
			continue
		var score: float = 0.0
		if _target_is_ranged(target, scenario):
			score += 1000.0
		score += float(target.get_max_hp()) * 10.0 + float(target.get_max_hp() - target.get_hp())
		if score > best_score or (is_equal_approx(score, best_score) and best != null and target.unit_id < best.unit_id):
			best = target
			best_score = score
	return best


static func _target_is_ranged(target: UnitState, scenario: BattleScenario) -> bool:
	if scenario == null:
		return false
	var weapon: WeaponState = scenario.main_weapon_of(target.unit_id)
	if weapon == null or weapon.definition == null:
		return false
	return not weapon.definition.is_melee()


## 喀秋莎目标：射程内、有视线、可被攻击的最近我方单位（同距 unit_id 升序）。
static func _best_rocket_target(actor: UnitState, actor_cell: Vector2i, targets: Array,
		grid: GridState, range_tiles: int) -> UnitState:
	var best: UnitState = null
	var best_distance: int = 1 << 30
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active() or target.side == actor.side or not target.can_be_targeted():
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		if cell.x < 0:
			continue
		var distance: int = BoardMetrics.euclidean_tiles(actor_cell, cell)
		if distance > range_tiles:
			continue
		if not CombatTargetingClass.can_be_targeted(actor_cell, cell, cell_kind_of):
			continue
		if distance < best_distance or (distance == best_distance and best != null and target.unit_id < best.unit_id):
			best = target
			best_distance = distance
	return best


static func _skill_ready(actor: UnitState, skill: CharacterSkill) -> bool:
	if skill == null or skill.is_passive():
		return false
	if actor.get_skill_cd(skill.id) > 0:
		return false
	var uses: int = actor.skill_uses_left(skill.id)
	if uses == 0:
		return false
	return actor.get_ap() >= skill.ap_cost


static func nearest_ally(actor: UnitState, allies: Array, grid: GridState) -> UnitState:
	var best: UnitState = null
	var best_distance: int = 1 << 30
	var origin: Vector2i = grid.get_cell_of(actor.unit_id)
	for raw: Variant in allies:
		var ally: UnitState = raw as UnitState
		if ally == null or ally.unit_id == actor.unit_id or not ally.is_active():
			continue
		if ally.side != actor.side:
			continue
		var cell: Vector2i = grid.get_cell_of(ally.unit_id)
		if cell.x < 0:
			continue
		var distance: int = absi(cell.x - origin.x) + absi(cell.y - origin.y)
		if distance < best_distance:
			best = ally
			best_distance = distance
	return best


static func _line_direction_to_nearest(actor_cell: Vector2i, targets: Array, grid: GridState) -> Vector2i:
	var best: UnitState = null
	var best_distance: int = 1 << 30
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active():
			continue
		var cell: Vector2i = grid.get_cell_of(target.unit_id)
		if cell.x < 0:
			continue
		var distance: int = absi(cell.x - actor_cell.x) + absi(cell.y - actor_cell.y)
		if distance < best_distance:
			best = target
			best_distance = distance
	if best == null:
		return Vector2i.ZERO
	var cell: Vector2i = grid.get_cell_of(best.unit_id)
	var dx: int = cell.x - actor_cell.x
	var dy: int = cell.y - actor_cell.y
	if absi(dx) >= absi(dy):
		return Vector2i(signi(dx), 0)
	return Vector2i(0, signi(dy))


static func _has_unit_in_line(
	actor: UnitState,
	origin: Vector2i,
	direction: Vector2i,
	grid: GridState,
	targets: Array,
	allies: Array
) -> bool:
	for distance: int in range(1, 4):
		var cell: Vector2i = origin + direction * distance
		for raw: Variant in targets + allies:
			var unit: UnitState = raw as UnitState
			if unit == null or not unit.is_active():
				continue
			if grid.get_cell_of(unit.unit_id) == cell:
				return true
	return false


# ---------------------------------------------------------------- 治疗

## 找一个「当前还能用」的治疗类授予技能（按 kind=heal 找，**不按技能名写死**）。
## 返回 {id, grant}；没有返回空字典。
static func heal_skill_of(unit: UnitState) -> Dictionary:
	if unit == null:
		return {}
	var grants: Dictionary = unit.skill_grants()
	for raw: Variant in grants.keys():
		var id: StringName = StringName(str(raw))
		var grant: Dictionary = grants[raw] as Dictionary
		if str(grant.get("kind", "")) != "heal":
			continue
		if unit.skill_uses_left(id) == 0:
			continue
		return {"id": id, "grant": grant}
	return {}


static func _decide_heal(
	actor: UnitState,
	allies: Array,
	grid: GridState,
	weights: AiWeights
) -> AiDecision:
	if actor == null or not actor.is_active():
		return null
	var skill: Dictionary = heal_skill_of(actor)
	if skill.is_empty():
		return null
	var skill_id: StringName = skill["id"]
	var grant: Dictionary = skill["grant"]
	if actor.get_ap() < int(grant.get("ap_cost", 1)):
		return null
	if _hp_ratio(actor) < weights.heal_self_below:
		return _make_heal(actor, "heal_self", skill_id)
	var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var best: UnitState = null
	var best_ratio: float = 1.0
	for raw: Variant in allies:
		var ally: UnitState = raw as UnitState
		if ally == null or ally.unit_id == actor.unit_id:
			continue
		if ally.side != actor.side or not ally.is_active():
			continue
		if ally.get_hp() >= ally.get_max_hp():
			continue
		var ratio: float = _hp_ratio(ally)
		if ratio >= weights.heal_ally_below:
			continue
		if ally.skill_uses_left(skill_id) > 0:
			continue
		var ally_cell: Vector2i = grid.get_cell_of(ally.unit_id)
		if ally_cell.x < 0:
			continue
		if BoardMetrics.chebyshev(actor_cell, ally_cell) > weights.heal_ally_radius:
			continue
		if ratio < best_ratio:
			best = ally
			best_ratio = ratio
	if best == null:
		return null
	return _make_heal(best, "heal_ally", skill_id)


static func _make_heal(target: UnitState, reason: String, skill_id: StringName = &"") -> AiDecision:
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.HEAL, reason)
	decision.target_unit_id = target.unit_id
	decision.skill_id = skill_id
	return decision


static func _hp_ratio(unit: UnitState) -> float:
	var maximum: int = unit.get_max_hp()
	if maximum <= 0:
		return 1.0
	return clampf(float(unit.get_hp()) / float(maximum), 0.0, 1.0)
