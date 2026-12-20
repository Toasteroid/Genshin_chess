class_name InterruptContext
extends RefCounted
## 逻辑层：一个「插入点」的描述。
##
## 设计前提（用户确认）：本作的战斗与 XCOM 最大的差别是「有大量自身回合之外的行动」，
## 且插队可能发生在任何时刻。因此整个战斗被拆成「原子步」，
## 每完成一个原子步就产生一个 InterruptContext，所有中断源都有机会插队。
##
## 原子步锚点越细，能插队的时机越多：
##   移动   -> 每走 1 格（MOVE_TILE）
##   开火   -> 每结算 1 发子弹（SHOT_RESOLVED）
##   Hediff -> 每个 Hediff 结算完毕（HEDIFF_TICK）
##   回合   -> 回合开始 / 结束（TURN_START / TURN_END）
##   其他   -> 行动结束（ACTION_END）


enum Point {
	TURN_START,
	TURN_END,
	MOVE_BEGIN,
	MOVE_TILE,
	MOVE_END,
	SHOT_RESOLVED,
	HEDIFF_TICK,
	DAMAGE_DEALT,
	ACTION_END,
	MOVE_TILE_PRE,
}


var point: int = Point.ACTION_END
## 正在做事的单位
var actor_id: int = -1
var from_cell: Vector2i = Vector2i(-1, -1)
var to_cell: Vector2i = Vector2i(-1, -1)
## 受影响的单位（被打的人 / 被施加 Hediff 的人）
var subject_id: int = -1
## 额外载荷，由具体行动与中断源自行约定
var payload: Variant = null


static func make(
	p_point: int,
	p_actor_id: int = -1,
	p_from_cell: Vector2i = Vector2i(-1, -1),
	p_to_cell: Vector2i = Vector2i(-1, -1),
	p_subject_id: int = -1,
	p_payload: Variant = null
) -> InterruptContext:
	var context: InterruptContext = InterruptContext.new()
	context.point = p_point
	context.actor_id = p_actor_id
	context.from_cell = p_from_cell
	context.to_cell = p_to_cell
	context.subject_id = p_subject_id
	context.payload = p_payload
	return context


static func point_name(p_point: int) -> String:
	match p_point:
		Point.TURN_START:
			return "TURN_START"
		Point.TURN_END:
			return "TURN_END"
		Point.MOVE_BEGIN:
			return "MOVE_BEGIN"
		Point.MOVE_TILE:
			return "MOVE_TILE"
		Point.MOVE_END:
			return "MOVE_END"
		Point.SHOT_RESOLVED:
			return "SHOT_RESOLVED"
		Point.HEDIFF_TICK:
			return "HEDIFF_TICK"
		Point.DAMAGE_DEALT:
			return "DAMAGE_DEALT"
		Point.MOVE_TILE_PRE:
			return "MOVE_TILE_PRE"
		_:
			return "ACTION_END"


func describe() -> String:
	return "%s(actor=%d, %s->%s)" % [
		point_name(point), actor_id, str(from_cell), str(to_cell)
	]
