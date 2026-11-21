class_name AttackResolver
extends RefCounted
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


class ShotResult extends RefCounted:
	var index: int = 0
	var hit: bool = false
	var hit_chance: float = 0.0
	var evasion: float = 0.0
	var range_multiplier: float = 1.0
	var damage: float = 0.0
	var hp_damage: int = 0
	var shield_damage: float = 0.0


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
	var rejected_reason: String = ""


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
	allow_combo: bool
) -> VolleyResult:
	var result: VolleyResult = VolleyResult.new()

	if weapon == null or weapon.definition == null:
		result.rejected_reason = "no_weapon"
		return result
	var definition: WeaponDefinition = weapon.definition

	if not attacker.is_active():
		result.rejected_reason = "attacker_inactive"
		return result
	if not defender.can_be_targeted():
		result.rejected_reason = "target_invalid"
		return result
	# 近战无视掩体与视线遮挡（Rimworld 口径，已确认）；远程才要求 LoS 可选中。
	if not definition.is_melee():
		if not CombatTargeting.can_be_targeted(attacker_cell, defender_cell, cell_kind_of, defender_is_exposed):
			result.rejected_reason = "no_line_of_sight"
			return result

	var distance: int = 0
	if definition.is_melee():
		distance = BoardMetrics.chebyshev(attacker_cell, defender_cell)
		if distance > 1:
			result.rejected_reason = "out_of_range"
			return result
	else:
		distance = BoardMetrics.euclidean_tiles(attacker_cell, defender_cell)
		if distance > definition.max_range:
			result.rejected_reason = "out_of_range"
			return result

	if weapon.available_shots() <= 0:
		result.rejected_reason = "no_ammo"
		return result

	# ---- 命中侧的固定上下文
	# 近战不看掩体（Rimworld 口径）：掩体加成恒为 0。
	var cover_bonus: float = 0.0
	if not definition.is_melee():
		cover_bonus = CombatTargeting.cover_bonus(
			attacker_cell, defender_cell, cell_kind_of, defender_is_exposed,
			balance.cover_full, balance.cover_half
		)
	var evasion_multiplier: float = CombatEvasion.evasion_multiplier(
		defender.attributes.get_final(AttributeSet.DEF),
		cover_bonus,
		definition.def_pen,
		balance.defense_softness,
		balance.evasion_min,
		balance.evasion_max
	)
	var shot_chance: float = 0.0
	var range_multiplier: float = 1.0
	if definition.is_melee():
		shot_chance = CombatHitChance.melee_hit_chance(
			attacker.attributes.get_final(AttributeSet.STRIKE), evasion_multiplier)
	else:
		range_multiplier = CombatHitChance.range_multiplier_with_profile(
			definition.accuracy_profile,
			attacker.attributes.get_final(AttributeSet.SHOOT),
			distance,
			balance.free_range
		)
		shot_chance = clampf(range_multiplier * evasion_multiplier, 0.0, 1.0)

	# ---- 护甲快照：整次开火共用同一份
	var armor_snapshot: float = maxf(0.0, defender.attributes.get_final(AttributeSet.ARMOR))
	result.armor_snapshot = armor_snapshot

	# ---- 伤害端的增益（含武器特效）
	var damage_multiplier: float = attacker.attributes.get_final(AttributeSet.DMGMUL)
	var damage_flat: float = attacker.attributes.get_final(AttributeSet.DMGPLUS)
	var effect_bonus: Vector2 = _effect_damage_bonus(definition, defender)
	damage_multiplier += effect_bonus.x
	damage_flat += effect_bonus.y

	var defense_dim: float = defender.attributes.get_final(
		AttributeSet.STRIKE_DIM if definition.is_melee() else AttributeSet.SHOOT_DIM
	)

	# ---- 逐发结算
	var shots_to_fire: int = weapon.available_shots()
	var pending_pierce: float = 0.0

	for index: int in shots_to_fire:
		var shot: ShotResult = ShotResult.new()
		shot.index = index
		shot.hit_chance = shot_chance
		shot.evasion = 1.0 - evasion_multiplier
		shot.range_multiplier = range_multiplier

		if rng.roll_chance(shot_chance):
			shot.hit = true
			result.any_hit = true

			# 碎甲判定：每发独立投骰，但统一在整次开火后施加
			if definition.armor_pierce_rate > 0.0 and definition.armor_pierce_sum > 0.0:
				if rng.roll_chance(definition.armor_pierce_rate):
					pending_pierce += definition.armor_pierce_sum

			shot.damage = CombatDamage.final_damage(
				definition.attack,
				damage_multiplier,
				damage_flat,
				defense_dim,
				armor_snapshot,
				balance.damage_floor
			)

			var before_shield: float = defender.get_shield()
			var outcome: UnitState.DamageOutcome = defender.apply_damage(shot.damage)
			shot.shield_damage = maxf(0.0, before_shield - outcome.shield_after)
			shot.hp_damage = outcome.hp_damage

			result.total_shield_damage += shot.shield_damage
			result.total_hp_damage += shot.hp_damage
			if outcome.became_downed:
				result.defender_downed = true
			if outcome.died:
				result.defender_died = true
		result.shots.append(shot)

	# ---- 弹药
	result.shots_fired = shots_to_fire
	result.ammo_spent = weapon.spend(shots_to_fire)

	# ---- 碎甲：整次开火后才生效（A1 / E1）
	if pending_pierce > 0.0:
		result.armor_pierced = defender.apply_armor_pierce(pending_pierce)
	result.armor_after = maxf(0.0, defender.attributes.get_final(AttributeSet.ARMOR))

	# ---- 受伤事件（整次开火至多一次）
	result.defender_damaged = result.total_hp_damage > 0

	# ---- 连击：任一发命中即授予一次免费射击（不循环，由 allow_combo 控制）
	result.combo_available = (
		allow_combo
		and result.any_hit
		and definition.has_effect("combo")
	)

	return result


## 武器特效里对「伤害端」的增益。按全局规则：百分比汇入 DMGMUL，固定值汇入 DMGPLUS。
static func _effect_damage_bonus(definition: WeaponDefinition, defender: UnitState) -> Vector2:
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
