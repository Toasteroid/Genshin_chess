class_name VolleyEvents
extends RefCounted
## 逻辑层：把一次开火的**逐发结果**发进事件流（T-106：三连发要跳三次字）。
##
## 为什么单独一个文件：开火有两条路径（玩家/AI 的 AttackAction、监视的 OverwatchAttackAction），
## 「每发一条事件」的形状必须**只有一份真相**；否则监视打出的三连发又会变成一个总数。
##
## 与规则无关：R-08「整次开火只产生 1 次受伤事件」仍由 DAMAGE_DEALT 承担（AttackAction 发），
## 这里发的 SHOT_RESOLVED 是**每发一条**，只给表现层逐发跳字用，不参与任何判定。


static func emit(
	result: AttackResolver.VolleyResult,
	attacker: UnitState,
	defender: UnitState,
	events: Array
) -> void:
	if events == null or result == null or attacker == null or defender == null:
		return
	for shot: AttackResolver.ShotResult in result.shots:
		events.append(BattleEvent.make(
			BattleEvent.Kind.SHOT_RESOLVED,
			attacker.unit_id,
			defender.unit_id,
			float(shot.hp_damage),
			"hit" if shot.hit else "miss"
		))
