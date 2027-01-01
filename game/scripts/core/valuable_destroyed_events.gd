class_name ValuableDestroyedEvents
extends RefCounted
## 可破坏道具/高价值物品被打掉时的统一事件出口（第六章作乱复用，避免三个动作各写一套）。
##   TARGET_DESTROYED（通用：所有靶子/道具都发，text=target@x,y）
##   VALUABLE_DESTROYED（高价值物品专属：amount=得分，text=品级 A~E）—— 仅 tier 非空或 score>0 时发
## 计分账本在 TargetState（唯一所有者），这里只把已发生的事实翻译成 BattleEvent（逻辑层 → 表现层）。

static func append_destroyed(events: Array, actor_id: int, cell: Vector2i, tier: String,
		score: int, hp: int, skill_label: String) -> void:
	events.append(BattleEvent.make(
		BattleEvent.Kind.TARGET_DESTROYED, actor_id, -1, float(hp),
		"target@%d,%d" % [cell.x, cell.y], [], skill_label))
	if not tier.is_empty() or score > 0:
		events.append(BattleEvent.make(
			BattleEvent.Kind.VALUABLE_DESTROYED, actor_id, -1, float(score), tier, [], skill_label))
