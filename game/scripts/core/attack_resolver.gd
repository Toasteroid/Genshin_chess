class_name AttackResolver
extends RefCounted

const CombatTargetClass = preload("res://scripts/core/combat_target.gd")
## 逻辑层：一次「开火行为」的完整结算编排。
##
## 位置说明：本类只做「编排」，不含任何公式（公式全在 scripts/systems/combat/）。
## 它需要 UnitState（同属 core），因此放在 core，保持依赖方向 shared <- combat <- core 单向。
##
## 一次开火的结构（P0-Ⅰ 已确认）：
##   一次开火行为 = BURST 发子弹（三连击 = 3）
##   每发独立判定命中/闪避、独立算伤害、独立消耗 1 发子弹
##   全部使用「开火瞬间」的护甲快照
##   碎甲在整次开火全部结算完毕后才施加
##   整次开火只产生 1 次「受伤事件」（WILL -1 至多一次）
##
## 连击（combo 特效）：任一发命中即授予一次免费射击机会。
## 本类不等待玩家输入：只把 combo_available 置位并返回，挂起由上层 BattleDirector 持有。
##
## 三个出口：
##   resolve_volley()  真正开火（消耗随机数 / 弹药 / 修改状态）
##   preview_volley()  预判（不消耗任何东西，供 AI 决策使用）
##   两者共用同一条 _prepare() 链路 —— 否则 AI 就得复制一遍命中链，变成两份真相。
##
## 探身（R-46/R-47）也在这条链路里：`_prepare()` 第一步就把「判定位置」算好，
## 因此预判、真实开火、AI 决策、监视反应射击看到的探身结果是同一个。


class ShotResult extends RefCounted:
	var index: int = 0
	var hit: bool = false
	## 这一发实际掷出的随机值（-1 = 命中率 0% 或 100%，没有投骰）。诊断用。
	var roll: float = -1.0
	var hit_chance: float = 0.0
	var evasion: float = 0.0
	var range_multiplier: float = 1.0
	var damage: float = 0.0
	var hp_damage: int = 0
	var shield_damage: float = 0.0
	var shield_before: float = 0.0
	var shield_after: float = 0.0
	var shield_broken: bool = false
	## 这一发命中但伤害被守方护甲完全吸收（BLOCK 飘字；不扣盾/HP）
	var armor_blocked: bool = false
	## 这一发被守方「免伤规避」完全吃掉（翔闪飞行 50%：UnitState.DamageOutcome.avoided）
	var avoided: bool = false
	## 多格 / 特殊部位预留（ARCHITECTURE.md §9.3）：这一发瞄准的部位 id（空 = 整只单位）
	var part_id: String = ""


class VolleyResult extends RefCounted:
	var shots: Array[ShotResult] = []
	var shots_fired: int = 0
	var ammo_spent: int = 0
	var any_hit: bool = false
	var total_hp_damage: int = 0
	var total_shield_damage: float = 0.0
	var armor_snapshot: float = 0.0
	var armor_after: float = 0.0
	var armor_pierced: float = 0.0
	var defender_damaged: bool = false
	var defender_downed: bool = false
	var defender_died: bool = false
	var combo_available: bool = false
	## reap 特效本次实际治疗量
	var reap_heal: int = 0
	var rejected_reason: String = ""
	## 本次结算用的判定链（诊断 / 日志用，便于解释「为什么没掉血」）
	var chain: VolleyChain = null


## 一次开火的「链路」：全部合法性与命中 / 伤害侧参数。
## 抽出来的唯一目的：让「实际结算」与「AI 预判」调用同一份公式，改平衡不会有第二处要同步。
class VolleyChain extends RefCounted:
	var legal: bool = false
	var reject_reason: String = ""
	var definition: WeaponDefinition = null
	var is_melee: bool = false
	var distance: int = 0
	var cover_bonus: float = 0.0
	var evasion_multiplier: float = 1.0
	var shot_chance: float = 0.0
	## 2026-12-31：同一链上「不计掩体」的命中率（只供瞄准预览展示，不参与结算）
	var shot_chance_no_cover: float = 0.0
	var range_multiplier: float = 1.0
	var armor_snapshot: float = 0.0
	var damage_per_hit: float = 0.0
	## 减伤后仍有正伤害但被护甲全部吸收（整次开火共用）
	var armor_blocks_all: bool = false
	var shots: int = 0
	## 实际参与结算的「判定位置」（R-46/R-47）。探身时它们≠单位站的那格。
	var attacker_cell: Vector2i = Vector2i(-1, -1)
	var defender_cell: Vector2i = Vector2i(-1, -1)
	## 防守方判定位置：只用于「攻击方能不能看到它」；距离/掩体仍用 defender_cell
	var defender_los_cell: Vector2i = Vector2i(-1, -1)
	var attacker_peeked: bool = false
	var defender_peeked: bool = false

	# ---- UI-11 来源标注：每项数值怎么来的都要说清楚（只抄原值，不改公式）
	## 提供掩体加成的那一格（cover_bonus > 0 时有效）
	var cover_cell: Vector2i = Vector2i(-1, -1)
	var cover_kind: int = 0
	## D% = DEF / (DEF + defense_softness)
	var defense_value: float = 0.0
	var def_pen: float = 0.0
	var defense_softness: float = 0.0
	## 距离系数：距离 <= free_range 时恒为 1，否则 SHOOT^(超出格数)
	var shoot_value: float = 0.0
	var free_range: int = 0
	## 防御方的减伤属性（近战看 STRIKE_DIM，远程看 SHOOT_DIM）
	var defense_dim: float = 0.0


## 近战命中率（供【劫越】这类「成功率 = 近战命中率、但不造成伤害」的技能复用同一条公式链）。
## 与 _prepare 的近战口径一致：掩体不加成、吃目标全部最终闪避（含网困×0.5）。
static func melee_hit_chance_vs(
	attacker: UnitState,
	defender: CombatTarget,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	balance: CombatBalance
) -> float:
	var straight_distance: float = BoardMetrics.euclidean_tiles(attacker_cell, defender_cell)
	var evasion_bonus_total: float = defender.evasion_next_attack_bonus() + defender.evasion_bonus_vs_distance(straight_distance)
	var evasion_total: float = CombatEvasion.total_evasion(
		defender.attributes_proxy().get_final(AttributeSet.DEF),
		0.0,
		0.0,
		balance.defense_softness,
		balance.evasion_min,
		balance.evasion_max,
		evasion_bonus_total
	)
	var evasion_scale: float = defender.final_evasion_multiplier()
	if not is_equal_approx(evasion_scale, 1.0):
		evasion_total = clampf(evasion_total * evasion_scale, balance.evasion_min, balance.evasion_max)
	return _apply_control_penalty(attacker, clampf(CombatHitChance.melee_hit_chance(
		attacker.attributes.get_final(AttributeSet.STRIKE), 1.0 - evasion_total), 0.0, 1.0), balance)


## 被敌方心控（心灵的终结）的命中惩罚唯一出口：每 1 点 WILL 降低 controlled_hit_penalty_per_will。
## 只有 is_enemy_controlled() 才罚 —— 玩家控制敌人（伴尔共沦）不受影响（vol2 平衡不变）。
static func _apply_control_penalty(attacker: UnitState, chance: float, balance: CombatBalance) -> float:
	if attacker == null or balance == null or not attacker.is_enemy_controlled():
		return chance
	var penalty: float = CombatHitChance.controlled_penalty(
		attacker.attributes.get_final(AttributeSet.WILL), balance.controlled_hit_penalty_per_will)
	return clampf(chance - penalty, 0.0, 1.0)


## 一次开火的预判结果。不消耗随机数、不消耗弹药、不修改任何状态。
class VolleyPreview extends RefCounted:
	var legal: bool = false
	var reject_reason: String = ""
	var distance: int = 0
	var is_melee: bool = false
	var shots: int = 0
	var hit_chance: float = 0.0
	## 2026-12-31：不计掩体时的命中率（仅展示；公式与实际命中率同源）
	var hit_chance_no_cover: float = 0.0
	var evasion: float = 0.0
	var range_multiplier: float = 1.0
	var damage_per_hit: float = 0.0
	var armor_snapshot: float = 0.0
	## 判定位置：探身时 attacker_cell ≠ 单位实际站的格（UI 据此画探身箭头）
	var attacker_cell: Vector2i = Vector2i(-1, -1)
	var defender_cell: Vector2i = Vector2i(-1, -1)
	var defender_los_cell: Vector2i = Vector2i(-1, -1)
	var attacker_peeked: bool = false
	var defender_peeked: bool = false
	## UI-11：掩体来自哪一格、DEF/穿透/软化/SHOOT/必中区（用于来源标注）
	var cover_cell: Vector2i = Vector2i(-1, -1)
	var cover_kind: int = 0
	var defense_value: float = 0.0
	var def_pen: float = 0.0
	var defense_softness: float = 0.0
	var shoot_value: float = 0.0
	var free_range: int = 0
	var defense_dim: float = 0.0
	## 掩体加成百分点（UI-11 来源标注用）
	var cover_bonus: float = 0.0

	## 期望打掉的护盾量（护盾先承伤）
	func expected_shield_damage(shield: float) -> float:
		return minf(maxf(0.0, shield), expected_damage())

	## 期望打到 HP 的量
	func expected_hp_damage(shield: float) -> float:
		return maxf(0.0, expected_damage() - maxf(0.0, shield))

	## 期望总伤害（不分护盾 / HP）
	func expected_damage() -> float:
		return float(shots) * hit_chance * damage_per_hit


## 结算一次开火。所有入参都是具名的，返回 VolleyResult。
static func resolve_volley(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	rng: DeterministicRng,
	allow_combo: bool,
	target_profile_override: Dictionary = {},
	burst_override: int = 0,
	aim_cell: Vector2i = Vector2i(-1, -1)
) -> VolleyResult:
	# 多格预留（ARCHITECTURE.md §9.3）：给了 aim_cell 就用它当「防守方格」算 LoS/掩体/距离（1×1 时 = defender_cell）。
	var use_cell: Vector2i = aim_cell if aim_cell.x >= 0 else defender_cell
	return _resolve_target(
		attacker, CombatTargetClass.for_unit(defender, target_profile_override, aim_cell), weapon,
		attacker_cell, use_cell, defender_is_exposed, cell_kind_of, balance, rng, allow_combo,
		burst_override)


## 统一目标结算：UnitState / TargetState 都由 CombatTarget 适配。
static func resolve_target(
	attacker: UnitState,
	defender: CombatTarget,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	rng: DeterministicRng,
	allow_combo: bool,
	burst_override: int = 0
) -> VolleyResult:
	return _resolve_target(
		attacker, defender, weapon, attacker_cell, defender_cell,
		defender_is_exposed, cell_kind_of, balance, rng, allow_combo, burst_override)


static func _resolve_target(
	attacker: UnitState,
	defender: CombatTarget,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	rng: DeterministicRng,
	allow_combo: bool,
	burst_override: int = 0
) -> VolleyResult:
	var result: VolleyResult = VolleyResult.new()

	var chain: VolleyChain = _prepare(
		attacker, defender, weapon,
		attacker_cell, defender_cell, defender_is_exposed,
		cell_kind_of, balance, burst_override
	)
	result.chain = chain
	if not chain.legal:
		result.rejected_reason = chain.reject_reason
		return result

	var definition: WeaponDefinition = chain.definition
	result.armor_snapshot = chain.armor_snapshot

	# ---- 逐发结算
	var shots_to_fire: int = chain.shots
	var pending_pierce: float = 0.0

	for index: int in shots_to_fire:
		var shot: ShotResult = ShotResult.new()
		shot.index = index
		shot.hit_chance = chain.shot_chance
		shot.evasion = 1.0 - chain.evasion_multiplier
		shot.range_multiplier = chain.range_multiplier
		shot.part_id = defender.part_id   # 部位预留：命中格落在部位上才有值（1×1 恒空）

		shot.hit = rng.roll_chance(chain.shot_chance)
		shot.roll = rng.last_roll
		if shot.hit:
			result.any_hit = true

			# 碎甲判定：每发独立投骰，但统一在整次开火后施加
			if definition.armor_pierce_rate > 0.0 and definition.armor_pierce_sum > 0.0:
				if rng.roll_chance(definition.armor_pierce_rate):
					pending_pierce += definition.armor_pierce_sum

			shot.damage = chain.damage_per_hit
			# 专注：对同一目标第 1/2/3+ 次「命中」按档位放大（每发命中即计次，向上取整）
			if attacker.has_focus() and defender.is_unit() and defender.unit != null:
				var focus_mult: float = attacker.focus_multiplier_for(defender.unit.unit_id)
				if not is_equal_approx(focus_mult, 1.0):
					shot.damage = ceilf(shot.damage * focus_mult)

			var before_shield: float = defender.get_shield()
			var outcome: UnitState.DamageOutcome = defender.apply_damage(shot.damage)
			shot.avoided = outcome.avoided
			shot.shield_before = before_shield
			shot.shield_after = outcome.shield_after
			shot.shield_damage = maxf(0.0, before_shield - outcome.shield_after)
			shot.shield_broken = before_shield > 0.0 and outcome.shield_after <= 0.0
			shot.hp_damage = outcome.hp_damage
			shot.armor_blocked = chain.armor_blocks_all

			result.total_shield_damage += shot.shield_damage
			result.total_hp_damage += shot.hp_damage
			if outcome.became_downed:
				result.defender_downed = true
				# 倒地倒计时只属于单位；可破坏物没有倒地态。
				if defender.is_unit():
					DownedTimer.enter_downed_with_roll(defender.unit, rng, balance)
			if outcome.died:
				result.defender_died = true
			if attacker.has_focus() and defender.is_unit() and defender.unit != null:
				attacker.record_focus_hit(defender.unit.unit_id)
		result.shots.append(shot)

	# ---- 弹药
	result.shots_fired = shots_to_fire
	result.ammo_spent = weapon.spend(shots_to_fire)

	# ---- 碎甲：整次开火后才生效（A1 / E1）
	if pending_pierce > 0.0:
		result.armor_pierced = defender.apply_armor_pierce(pending_pierce)
	result.armor_after = defender.get_armor()

	# ---- 受伤事件（整次开火至多一次）
	result.defender_damaged = result.total_hp_damage > 0
	if definition.has_effect("reap") and result.total_hp_damage > 0:
		var ratio: float = definition.effect_value("reap", "heal_ratio", 0.0)
		result.reap_heal = attacker.heal(int(floor(result.total_hp_damage * ratio)))
	if definition.has_effect("growth") and result.defender_died:
		weapon.grow_attack(
			definition.effect_value("growth", "amount", 0.0),
			definition.effect_value("growth", "max", 0.0)
		)

	# ---- 连击：任一发命中即授予一次免费射击（不循环，由 allow_combo 控制）
	result.combo_available = (
		allow_combo
		and result.any_hit
		and definition.has_effect("combo")
		# R-10：**弹药耗尽时不触发**（打完这一枪弹匣空了就没有额外那一枪）
		and weapon.available_shots() > 0
	)

	return result


## 预判一次开火：与 resolve_volley 完全相同的判定链，但**不消耗随机数、不消耗弹药、不改状态**。
## 只给 AI 决策用；真正开火必须走 resolve_volley。
static func preview_volley(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	aim_cell: Vector2i = Vector2i(-1, -1)
) -> VolleyPreview:
	var use_cell: Vector2i = aim_cell if aim_cell.x >= 0 else defender_cell
	return preview_target(
		attacker, CombatTargetClass.for_unit(defender, {}, aim_cell), weapon,
		attacker_cell, use_cell, defender_is_exposed,
		cell_kind_of, balance)


## 与 preview_volley 同一条 _prepare 链路，但目标是 CombatTarget（靶子/可破坏物）。
## 靶场和单位开火必须共用探身、LoS、射程、掩体与命中链，不能用另一条 raw LoS 校验。
static func preview_target(
	attacker: UnitState,
	defender: CombatTarget,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance
) -> VolleyPreview:
	var chain: VolleyChain = _prepare(
		attacker, defender, weapon,
		attacker_cell, defender_cell, defender_is_exposed,
		cell_kind_of, balance
	)
	var preview: VolleyPreview = VolleyPreview.new()
	preview.legal = chain.legal
	preview.reject_reason = chain.reject_reason
	preview.distance = chain.distance
	preview.is_melee = chain.is_melee
	preview.shots = chain.shots
	preview.hit_chance = chain.shot_chance
	preview.hit_chance_no_cover = chain.shot_chance_no_cover
	preview.evasion = 1.0 - chain.evasion_multiplier
	preview.range_multiplier = chain.range_multiplier
	preview.damage_per_hit = chain.damage_per_hit
	# 专注：预判按「这一次命中」的档位给出伤害（与 resolve 的逐发口径一致）
	if attacker.has_focus() and defender.is_unit() and defender.unit != null:
		var focus_mult_preview: float = attacker.focus_multiplier_for(defender.unit.unit_id)
		if not is_equal_approx(focus_mult_preview, 1.0):
			preview.damage_per_hit = ceilf(preview.damage_per_hit * focus_mult_preview)
	preview.armor_snapshot = chain.armor_snapshot
	preview.attacker_cell = chain.attacker_cell
	preview.defender_cell = chain.defender_cell
	preview.defender_los_cell = chain.defender_los_cell
	preview.attacker_peeked = chain.attacker_peeked
	preview.defender_peeked = chain.defender_peeked
	preview.cover_cell = chain.cover_cell
	preview.cover_kind = chain.cover_kind
	preview.defense_value = chain.defense_value
	preview.def_pen = chain.def_pen
	preview.defense_softness = chain.defense_softness
	preview.shoot_value = chain.shoot_value
	preview.free_range = chain.free_range
	preview.defense_dim = chain.defense_dim
	preview.cover_bonus = chain.cover_bonus
	return preview


## 远程射击命中拆解（唯一公式）：距离曲线 × (1 - 总闪避) × 飞行惩罚 × 攻击方命中乘数。
## 供 AttackResolver._prepare 与纵火狂等「本质是一次远程射击」的技能共用，避免两套闪避/掩体公式。
## 参数里的 attacker_cell/defender_cell 已经过探身判定位置解析（调用方负责）；不改任何状态。
static func ranged_hit_breakdown(
	attacker: UnitState,
	defender: CombatTarget,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	def_pen: float = 0.0,
	accuracy_profile: Array = []
) -> Dictionary:
	var cover_bonus: float = 0.0
	var cover_cell: Vector2i = Vector2i(-1, -1)
	var cover_kind: int = 0
	if balance == null:
		balance = CombatBalance.load_from()
	var cover: Dictionary = CombatTargeting.best_cover(attacker_cell, defender_cell, cell_kind_of)
	cover_cell = cover["cell"] as Vector2i
	cover_kind = int(cover["kind"])
	cover_bonus = CombatTargeting.cover_bonus(
		attacker_cell, defender_cell, cell_kind_of, defender_is_exposed,
		balance.cover_full, balance.cover_half)
	if attacker.is_flying() or defender.is_flying():
		cover_bonus = 0.0
		cover_cell = Vector2i(-1, -1)
		cover_kind = 0
	var distance: int = BoardMetrics.euclidean_tiles(attacker_cell, defender_cell)
	var defense_value: float = defender.attributes_proxy().get_final(AttributeSet.DEF)
	var evasion_bonus_total: float = defender.evasion_next_attack_bonus() \
		+ defender.evasion_bonus_vs_distance(float(distance))
	var range_multiplier: float = CombatHitChance.range_multiplier_with_profile(
		accuracy_profile, attacker.attributes.get_final(AttributeSet.SHOOT),
		distance, balance.free_range)
	var with_cover: Dictionary = _ranged_outcome(attacker, defender, defense_value, cover_bonus, def_pen,
		balance, evasion_bonus_total, range_multiplier)
	var without_cover: Dictionary = _ranged_outcome(attacker, defender, defense_value, 0.0, def_pen,
		balance, evasion_bonus_total, range_multiplier)
	return {
		"cover_cell": cover_cell,
		"cover_kind": cover_kind,
		"cover_bonus": cover_bonus,
		"defense_value": defense_value,
		"def_pen": def_pen,
		"evasion_multiplier": float(with_cover["evasion_multiplier"]),
		"range_multiplier": range_multiplier,
		"shot_chance": float(with_cover["chance"]),
		"evasion_multiplier_no_cover": float(without_cover["evasion_multiplier"]),
		"shot_chance_no_cover": float(without_cover["chance"]),
	}


## 2026-12-31：一次远程命中计算的唯一实现（含掩体 / 无掩体两次调用），
## 保证「实际命中率」与「不计掩体命中率」只在掩体加成一项上不同。
static func _ranged_outcome(
	attacker: UnitState,
	defender: CombatTarget,
	defense_value: float,
	cover_bonus: float,
	def_pen: float,
	balance: CombatBalance,
	evasion_bonus_total: float,
	range_multiplier: float
) -> Dictionary:
	var evasion_total: float = CombatEvasion.total_evasion(
		defense_value, cover_bonus, def_pen, balance.defense_softness,
		balance.evasion_min, balance.evasion_max, evasion_bonus_total)
	var evasion_scale: float = defender.final_evasion_multiplier()
	if not is_equal_approx(evasion_scale, 1.0):
		evasion_total = clampf(evasion_total * evasion_scale, balance.evasion_min, balance.evasion_max)
	var evasion_multiplier: float = 1.0 - evasion_total
	var chance: float = clampf(range_multiplier * evasion_multiplier, 0.0, 1.0)
	if defender.is_flying() and not attacker.is_flying():
		chance = clampf(chance * 0.5, 0.0, 1.0)
	var hit_multiplier: float = attacker.shot_chance_multiplier()
	if not is_equal_approx(hit_multiplier, 1.0):
		chance = clampf(chance * hit_multiplier, 0.0, 1.0)
	chance = _apply_control_penalty(attacker, chance, balance)
	return {"evasion_multiplier": evasion_multiplier, "chance": chance}


## 合法性判定 + 命中链 + 伤害端。resolve_volley 与 preview_volley 的唯一真相。
static func _prepare(
	attacker: UnitState,
	defender: CombatTarget,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	burst_override: int = 0
) -> VolleyChain:
	var chain: VolleyChain = VolleyChain.new()

	if weapon == null or weapon.definition == null:
		chain.reject_reason = "no_weapon"
		return chain
	var definition: WeaponDefinition = weapon.definition
	chain.definition = definition
	chain.is_melee = definition.is_melee()

	# ---- 判定位置（R-46/R-47）：探身只改「从哪算」，不改人站的位置。
	# 放在最前面，保证距离 / LoS / 掩体加成 / 命中全部用同一组坐标（A-21 单一真相）。
	var positions: Dictionary = CombatPeek.resolve_positions(
		attacker_cell, defender_cell, defender_is_exposed, cell_kind_of)
	attacker_cell = positions["attacker_cell"]
	defender_cell = positions["defender_cell"]
	var defender_los_cell: Vector2i = positions["defender_los_cell"]
	chain.attacker_cell = attacker_cell
	chain.defender_cell = defender_cell
	chain.defender_los_cell = defender_los_cell
	chain.attacker_peeked = positions["attacker_peeked"]
	chain.defender_peeked = positions["defender_peeked"]

	if not attacker.is_active():
		chain.reject_reason = "attacker_inactive"
		return chain
	if not defender.can_be_targeted():
		chain.reject_reason = "target_invalid"
		return chain
	# 近战无视掩体与视线遮挡（Rimworld 口径，已确认）；远程才要求 LoS 可选中。
	if not chain.is_melee:
		# 可选中性按「判定位置」判：监视者探出身来就会被看见（R-47）
		# R-14 修正：探身只把「看哪一格」挪到掩体外侧，不再给穿墙豁免 —— 这里只判到判定格的 LoS。
		# 飞行：无视 LoS（阿廖莎/薇斯纳）
		if not attacker.is_flying() and not CombatTargeting.can_be_targeted(attacker_cell, defender_los_cell, cell_kind_of):
			chain.reject_reason = "no_line_of_sight"
			return chain

	if chain.is_melee:
		# 近战距离用切比雪夫；射程用武器自己的 max_range（多格近战武器如长柄/大剑 = 2，不再写死 1；2026-12-27 用户报障）
		chain.distance = BoardMetrics.chebyshev(attacker_cell, defender_cell)
		if chain.distance > maxi(1, definition.max_range):
			chain.reject_reason = "out_of_range"
			return chain
	else:
		chain.distance = BoardMetrics.euclidean_tiles(attacker_cell, defender_cell)
		if chain.distance > definition.max_range:
			chain.reject_reason = "out_of_range"
			return chain

	if weapon.disabled:
		chain.reject_reason = "weapon_disabled"
		return chain
	if weapon.available_shots() <= 0:
		chain.reject_reason = "no_ammo"
		return chain
	chain.shots = weapon.available_shots(burst_override)
	if defender.profile.has("shots"):
		chain.shots = mini(chain.shots, maxi(1, int(defender.profile.get("shots", 1))))

	# 训练靶：必中，但仍走同一条射程/LoS/弹药链。
	if bool(defender.profile.get("guaranteed_hit", false)):
		chain.cover_bonus = 0.0
		chain.evasion_multiplier = 1.0
		chain.range_multiplier = 1.0
		chain.shot_chance = 1.0
		chain.shot_chance_no_cover = 1.0
		chain.defense_value = 0.0
		chain.defense_dim = 0.0
		chain.armor_snapshot = 0.0
		chain.damage_per_hit = float(defender.profile.get("damage", 1.0))
		chain.legal = true
		return chain

	# ---- 命中侧：近战/远程共用同一份闪避来源；远程走 ranged_hit_breakdown（与纵火狂等远程技能同一公式）
	chain.defense_softness = balance.defense_softness
	chain.shoot_value = attacker.attributes.get_final(AttributeSet.SHOOT)
	chain.free_range = balance.free_range
	if chain.is_melee:
		chain.cover_bonus = 0.0
		chain.defense_value = defender.attributes_proxy().get_final(AttributeSet.DEF)
		chain.def_pen = definition.def_pen
		var straight_distance_melee: float = BoardMetrics.euclidean_tiles(attacker_cell, defender_cell)
		var evasion_bonus_melee: float = defender.evasion_next_attack_bonus() \
			+ defender.evasion_bonus_vs_distance(straight_distance_melee)
		var evasion_total_melee: float = CombatEvasion.total_evasion(
			defender.attributes_proxy().get_final(AttributeSet.DEF),
			0.0, definition.def_pen, balance.defense_softness,
			balance.evasion_min, balance.evasion_max, evasion_bonus_melee)
		var evasion_scale_melee: float = defender.final_evasion_multiplier()
		if not is_equal_approx(evasion_scale_melee, 1.0):
			evasion_total_melee = clampf(evasion_total_melee * evasion_scale_melee,
				balance.evasion_min, balance.evasion_max)
		chain.evasion_multiplier = 1.0 - evasion_total_melee
		chain.range_multiplier = 1.0
		chain.shot_chance = CombatHitChance.melee_hit_chance(
			attacker.attributes.get_final(AttributeSet.STRIKE), chain.evasion_multiplier)
		if defender.is_flying() and not attacker.is_flying():
			chain.shot_chance = clampf(chain.shot_chance * 0.5, 0.0, 1.0)
		chain.shot_chance = _apply_control_penalty(attacker, chain.shot_chance, balance)
		chain.shot_chance_no_cover = chain.shot_chance
	else:
		var hit: Dictionary = ranged_hit_breakdown(
			attacker, defender, attacker_cell, defender_cell, defender_is_exposed,
			cell_kind_of, balance, definition.def_pen, definition.accuracy_profile)
		chain.cover_cell = hit["cover_cell"] as Vector2i
		chain.cover_kind = int(hit["cover_kind"])
		chain.cover_bonus = float(hit["cover_bonus"])
		chain.defense_value = float(hit["defense_value"])
		chain.def_pen = float(hit["def_pen"])
		chain.evasion_multiplier = float(hit["evasion_multiplier"])
		chain.range_multiplier = float(hit["range_multiplier"])
		chain.shot_chance = float(hit["shot_chance"])
		chain.shot_chance_no_cover = float(hit["shot_chance_no_cover"])

	# 目标身上的「被命中率」修正（vol5【标记】等）：HIT_TAKEN 是加算百分比，+0.15 = 被命中率 +15%
	var hit_taken: float = defender.attributes_proxy().get_final(AttributeSet.HIT_TAKEN)
	if not is_equal_approx(hit_taken, 0.0):
		chain.shot_chance = clampf(chain.shot_chance * (1.0 + hit_taken), 0.0, 1.0)
		if chain.is_melee:
			chain.shot_chance_no_cover = chain.shot_chance
		else:
			chain.shot_chance_no_cover = clampf(chain.shot_chance_no_cover * (1.0 + hit_taken), 0.0, 1.0)

	# 开发者测试武器「最终必中」：无视距离衰减/闪避/掩体/飞行惩罚（合法性/弹药仍在上面校验）
	if definition.guaranteed_hit:
		chain.shot_chance = 1.0
		chain.shot_chance_no_cover = 1.0

	# 训练假人「必不中」策略（剧本演示闪避用）：仍走完整结算链，只是命中率压到 0（必然 MISS/闪避）
	if bool(defender.profile.get("force_miss", false)):
		chain.shot_chance = 0.0
		chain.shot_chance_no_cover = 0.0

	# ---- 护甲快照：整次开火共用同一份
	chain.armor_snapshot = maxf(0.0, defender.get_armor())

	# ---- 伤害端（含武器特效）
	var damage_multiplier: float = attacker.attributes.get_final(AttributeSet.DMGMUL)
	var damage_flat: float = attacker.attributes.get_final(AttributeSet.DMGPLUS)
	var effect_bonus: Vector2 = _effect_damage_bonus(definition, defender)
	damage_multiplier += effect_bonus.x
	damage_flat += effect_bonus.y

	var defense_dim: float = defender.attributes_proxy().get_final(
		AttributeSet.STRIKE_DIM if chain.is_melee else AttributeSet.SHOOT_DIM
	)
	chain.defense_dim = defense_dim
	chain.damage_per_hit = CombatDamage.final_damage(
		weapon.grown_attack(),
		damage_multiplier,
		damage_flat,
		defense_dim,
		chain.armor_snapshot,
		balance.damage_floor
	)
	chain.armor_blocks_all = CombatDamage.fully_absorbed_by_armor(
		weapon.grown_attack(), damage_multiplier, damage_flat,
		defense_dim, chain.armor_snapshot, balance.damage_floor)

	chain.legal = true
	return chain


## 武器特效里对「伤害端」的增益。按全局规则：百分比汇入 DMGMUL，固定值汇入 DMGPLUS。
static func _effect_damage_bonus(definition: WeaponDefinition, defender: CombatTarget) -> Vector2:
	var bonus: Vector2 = Vector2.ZERO

	if definition.has_effect("bonus_vs_shield") and defender.get_shield() > 0.0:
		bonus += Vector2(
			definition.effect_value("bonus_vs_shield", "mul", 0.0),
			definition.effect_value("bonus_vs_shield", "flat", 0.0)
		)

	if definition.has_effect("bonus_vs_hp"):
		bonus += Vector2(
			definition.effect_value("bonus_vs_hp", "mul", 0.0),
			definition.effect_value("bonus_vs_hp", "flat", 0.0)
		)

	if definition.has_effect("bonus_vs_low_hp"):
		var threshold: float = definition.effect_value("bonus_vs_low_hp", "threshold", 0.3)
		var max_hp: int = defender.get_max_hp()
		var ratio: float = 0.0 if max_hp <= 0 else float(defender.get_hp()) / float(max_hp)
		if ratio <= threshold:
			bonus += Vector2(
				definition.effect_value("bonus_vs_low_hp", "mul", 0.0),
				definition.effect_value("bonus_vs_low_hp", "flat", 0.0)
			)

	return bonus
