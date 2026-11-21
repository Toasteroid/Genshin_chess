class_name VolleyReport
extends RefCounted
## 逻辑层：把一次开火的**完整判定链**格式化成可读日志（诊断用，不参与规则）。
##
## 用户 2026-11-21 的要求：「至少能在控制台告诉我，武器有没有成功发射、有没有命中、
## 为什么没掉血、具体在哪一层（闪避？护甲？）没过」。
##
## 输出形状：
##   [开火] u2 连发步枪 -> u11｜判定 (4,5)（探身）-> (13,3)｜距离 6 格｜命中 90.0%｜3 发
##   [开火]   #1 掷骰 0.417 < 0.900 → 命中｜伤害 8.0｜护盾吸收 0.0｜HP -8（90→82）
##   [开火]   #2 掷骰 0.930 ≥ 0.900 → 被闪避（总闪避 10.0%：DEF 3 + 掩体 0.0%）
##   [开火] 结果：命中 1/3｜总伤害 8｜目标 HP 90→82

const PREFIX: String = "[开火] "


## 结算成功时用。chain/result 都来自同一次 `resolve_volley`。
static func format_volley(
	chain: AttackResolver.VolleyChain,
	result: AttackResolver.VolleyResult,
	attacker: UnitState,
	defender: UnitState
) -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append(PREFIX + "u%d %s -> u%d｜判定 %s%s -> %s｜距离 %d 格｜命中 %.1f%%｜%d 发" % [
		attacker.unit_id, _weapon_name(chain), defender.unit_id,
		str(chain.attacker_cell), "（探身）" if chain.attacker_peeked else "",
		str(chain.defender_cell), chain.distance,
		chain.shot_chance * 100.0, chain.shots])

	for shot: AttackResolver.ShotResult in result.shots:
		if shot.hit:
			var absorbed: float = maxf(0.0, shot.damage - float(shot.hp_damage) - shot.shield_damage)
			lines.append(PREFIX + "  #%d %s → 命中｜伤害 %.1f｜护盾吸收 %.1f｜护甲吸收 %.1f｜HP -%d" % [
				shot.index + 1, _roll_text(shot.roll, shot.hit_chance),
				shot.damage, shot.shield_damage, absorbed, shot.hp_damage])
		else:
			lines.append(PREFIX + "  #%d %s → 被闪避（总闪避 %.1f%% ＝ DEF %.0f ＋ 掩体 %.1f%% － 穿透）" % [
				shot.index + 1, _roll_text(shot.roll, shot.hit_chance),
				shot.evasion * 100.0, defender.attributes.get_final(AttributeSet.DEF),
				chain.cover_bonus * 100.0])

	lines.append(PREFIX + "结果：命中 %d/%d｜总伤害 %d｜护甲 %.1f → %.1f｜目标 HP %d → %d" % [
		_hit_count(result), result.shots_fired, result.total_hp_damage,
		result.armor_snapshot, result.armor_after, _hp_before(defender, result), defender.get_hp()])
	return lines


## 被拒绝时用（说清「根本没打出去」以及卡在哪一条）。
static func format_rejection(
	reason: String,
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState
) -> String:
	var weapon_text: String = "无武器" if weapon == null or weapon.definition == null \
		else weapon.definition.display_name
	return PREFIX + "被拒绝：%s｜u%d（%s）-> u%d" % [
		reason, attacker.unit_id if attacker != null else -1, weapon_text,
		defender.unit_id if defender != null else -1]


static func _roll_text(roll: float, chance: float) -> String:
	if roll < 0.0:
		return "免投骰（命中率 %.0f%%）" % (chance * 100.0)
	var sign_text: String = "<" if roll < chance else ">="
	return "掷骰 %.3f %s %.3f" % [roll, sign_text, chance]


static func _hit_count(result: AttackResolver.VolleyResult) -> int:
	var hits: int = 0
	for shot: AttackResolver.ShotResult in result.shots:
		if shot.hit:
			hits += 1
	return hits


static func _hp_before(defender: UnitState, result: AttackResolver.VolleyResult) -> int:
	return defender.get_hp() + result.total_hp_damage


static func _weapon_name(chain: AttackResolver.VolleyChain) -> String:
	if chain.definition == null:
		return "无武器"
	return chain.definition.display_name
