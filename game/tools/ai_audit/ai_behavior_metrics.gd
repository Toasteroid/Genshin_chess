extends RefCounted
## P0 AI 行为体检的纯函数（只读、无状态、不被生产逻辑引用）。
## 口径解释见 AI升级执行文档/P0_基线测量与护栏_修改思路.md。

const CellKindClass = preload("res://scripts/shared/cell_kind.gd")


## END_TURN 分类：AP 仍 >0 的结束回合是空过候选；reason 为空/非常规原因单独记录。
static func classify_end_turn(ap_before: int, reason: String) -> Dictionary:
	var text: String = reason.strip_edges()
	var reason_class: String = "empty"
	if text == "no_ap" or text == "fixed_cycle_no_ap" or text == "no_session" or text == "no_actor":
		reason_class = text
	elif not text.is_empty():
		reason_class = "other"
	var ap_positive: bool = ap_before > 0
	return {
		"ap_positive": ap_positive,
		"empty_reason": text.is_empty(),
		"reason_class": reason_class,
		"ap_positive_end_turn": ap_positive,
		"idle_candidate": ap_positive and reason_class != "fixed_cycle_no_ap",
	}


## 连续两次移动是否 A→B→A（同一单位，且 B≠A）。
static func is_backtrack(prev_from: Vector2i, prev_to: Vector2i, cur_from: Vector2i, cur_to: Vector2i) -> bool:
	if prev_from == prev_to:
		return false
	return cur_from == prev_to and cur_to == prev_from


## 落点是否与任一掩体格（可通过或不可通过掩体）八邻域相邻。
static func is_cover_adjacent(cell: Vector2i, cell_kind_of: Callable) -> bool:
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var kind: int = int(cell_kind_of.call(cell + Vector2i(dx, dy)))
			if CellKindClass.is_cover(kind):
				return true
	return false


static func round3(value: float) -> float:
	return roundf(value * 1000.0) / 1000.0


## 决策摘要：按顺序哈希每行决策字符串，用于同 seed 两次运行的确定性对比。
static func decision_digest(lines: Array) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for line: Variant in lines:
		ctx.update((str(line) + "\n").to_utf8_buffer())
	return ctx.finish().hex_encode()
