class_name VolleyEvents
extends RefCounted
## 逻辑层：把一次开火的**逐发结果**发进事件流（T-106：三连发要跳三次字）。
##
## 为什么单独一个文件：开火有两条路径（玩家/AI 的 AttackAction、监视的 OverwatchAttackAction），
## 「每发一条事件」的形状必须**只有一份真相**；否则监视打出的三连发又会变成一个总数。
##
## 与规则无关：R-08「整次开火只产生 1 次受伤事件」仍由 DAMAGE_DEALT 承担（AttackAction 发），
## 这里发的 SHOT_RESOLVED 是**每发一条**，只给表现层逐发跳字用，不参与任何判定。
## 2026-12-20：护盾削减也必须有逐发反馈（银灰色 -X），且护盾归零发 SHIELD_BROKEN；
## 唯一出口 emit_shot 同时服务 AttackAction 与 RocketBurstAction。


static func emit(
	result: AttackResolver.VolleyResult,
	attacker: UnitState,
	defender: UnitState,
	events: Array
) -> void:
	if events == null or result == null or attacker == null or defender == null:
		return
	for shot: AttackResolver.ShotResult in result.shots:
		emit_shot(events, attacker.unit_id, defender.unit_id, shot.hit,
			float(shot.hp_damage), shot.shield_damage, shot.shield_broken, shot.armor_blocked)


static func emit_shot(
	events: Array,
	attacker_id: int,
	defender_id: int,
	hit: bool,
	hp_damage: float,
	shield_damage: float = 0.0,
	shield_broken: bool = false,
	armor_blocked: bool = false
) -> void:
	if events == null:
		return
	if hit and shield_damage > 0.0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.SHIELD_DAMAGED, attacker_id, defender_id,
			shield_damage, "shield_damage"))
		if shield_broken:
			events.append(BattleEvent.make(
				BattleEvent.Kind.SHIELD_BROKEN, attacker_id, defender_id, 0.0, "shield_broken"))
	events.append(BattleEvent.make(
		BattleEvent.Kind.SHOT_RESOLVED, attacker_id, defender_id,
		hp_damage, "hit" if hit else "miss"))
	# 命中但护甲完全吸收：独立 BLOCK 事件（逐发一条；飘字/日志都由事件层统一出口）。
	if hit and armor_blocked:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ARMOR_BLOCKED, attacker_id, defender_id, 0.0, "armor_block"))
