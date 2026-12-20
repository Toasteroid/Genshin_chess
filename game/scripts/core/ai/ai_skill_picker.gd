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
			or skill.effect == "rocket_burst" or skill.effect == "self_shield":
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
		var nearest: UnitState = _nearest_ally(actor, allies, grid)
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
	# 燃烧羽翼（全图延迟轰炸）：无 CD；先确保站位（有 2 AP 时若站位不好先移动，移动后 1 AP 再放仍能结束回合）
	for raw: Variant in skills:
		var skill: CharacterSkill = raw as CharacterSkill
		if not _skill_ready(actor, skill) or skill.effect != "area_strike":
			continue
		if actor.get_ap() >= 2 and not _artillery_position_ok(actor, actor_cell, targets, allies, grid, weights):
			continue
		var center: Vector2i = _best_area_center(targets, grid, maxi(1, int(round(skill.radius))))
		if center.x < 0:
			continue
		var area: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AREA, "enemy_area")
		area.skill_id = skill.id
		area.skill_label = skill.display_name
		area.dest_cell = center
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


## 燃烧羽翼中心格：覆盖我方活跃单位最多；同数选剩余 HP 总和最低；再按行优先 y→x。
static func _best_area_center(targets: Array, grid: GridState, radius: int) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_count: int = 0
	var best_hp: int = 1 << 30
	var seen_centers: Dictionary = {}
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or not target.is_active() or grid == null:
			continue
		var center: Vector2i = grid.get_cell_of(target.unit_id)
		if center.x < 0 or seen_centers.has(center):
			continue
		seen_centers[center] = true
		var cells: Array = AreaStrikeFormulaClass.cells_for(center, radius, true)
		var area: Dictionary = {}
		for cell: Variant in cells:
			area[cell] = true
		var count: int = 0
		var hp_sum: int = 0
		for raw_unit: Variant in targets:
			var unit: UnitState = raw_unit as UnitState
			if unit == null or not unit.is_active():
				continue
			var cell: Vector2i = grid.get_cell_of(unit.unit_id)
			if cell.x < 0 or not area.has(cell):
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
			elif hp_sum == best_hp and (best.x < 0 or center.y < best.y or (center.y == best.y and center.x < best.x)):
				better = true
		if better:
			best = center
			best_count = count
			best_hp = hp_sum
	return best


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


static func _nearest_ally(actor: UnitState, allies: Array, grid: GridState) -> UnitState:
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
