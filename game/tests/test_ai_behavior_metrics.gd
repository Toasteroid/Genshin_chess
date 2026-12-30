extends SceneTree
## P0 护栏：AI 行为体检纯函数（分类/折返/掩体邻接/确定性摘要）。
const MetricsClass = preload("res://tools/ai_audit/ai_behavior_metrics.gd")
const CellKindClass = preload("res://scripts/shared/cell_kind.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== AI 行为体检纯函数护栏 ===")
	_run()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _kind_of(cell: Vector2i) -> int:
	if cell == Vector2i(1, 1):
		return CellKindClass.Type.PASSABLE_COVER
	if cell == Vector2i(4, 4):
		return CellKindClass.Type.IMPASSABLE_COVER
	return CellKindClass.Type.OPEN


func _run() -> void:
	var a: Dictionary = MetricsClass.classify_end_turn(2, "")
	_check("END_TURN AP>0 且空 reason 计为空过候选", bool(a.get("ap_positive", false)) and bool(a.get("empty_reason", false)) and bool(a.get("idle_candidate", false)) and str(a.get("reason_class", "")) == "empty")
	var b: Dictionary = MetricsClass.classify_end_turn(0, "no_ap")
	_check("END_TURN AP=0 reason=no_ap 不算空过候选", not bool(b.get("ap_positive", true)) and not bool(b.get("idle_candidate", true)) and str(b.get("reason_class", "")) == "no_ap")
	var c: Dictionary = MetricsClass.classify_end_turn(1, "no_action_available")
	_check("END_TURN AP>0 且有其他 reason 仍为空过候选，reason_class=other", bool(c.get("idle_candidate", false)) and not bool(c.get("empty_reason", true)) and str(c.get("reason_class", "")) == "other")
	var d: Dictionary = MetricsClass.classify_end_turn(1, "fixed_cycle_no_ap")
	_check("BOSS 固定循环 no_ap 不算空过候选", not bool(d.get("idle_candidate", true)) and str(d.get("reason_class", "")) == "fixed_cycle_no_ap")

	_check("连续移动 A→B→A 判定折返", MetricsClass.is_backtrack(Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 2), Vector2i(2, 2)))
	_check("连续移动 A→B→C 不判折返", not MetricsClass.is_backtrack(Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 2), Vector2i(4, 2)))
	_check("原地踏步 A→A→B 不判折返", not MetricsClass.is_backtrack(Vector2i(2, 2), Vector2i(2, 2), Vector2i(2, 2), Vector2i(3, 2)))
	_check("同向重复 A→B→B 不判折返", not MetricsClass.is_backtrack(Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 2), Vector2i(3, 2)))

	_check("掩体八邻域正交相邻识别（可通过掩体）", MetricsClass.is_cover_adjacent(Vector2i(0, 1), Callable(self, "_kind_of")))
	_check("掩体八邻域对角相邻识别（不可通过掩体）", MetricsClass.is_cover_adjacent(Vector2i(3, 3), Callable(self, "_kind_of")))
	_check("距离 2 格不算掩体相邻", not MetricsClass.is_cover_adjacent(Vector2i(0, 3), Callable(self, "_kind_of")))

	var lines1: Array = ["1|u1|a", "2|u2|b"]
	var lines2: Array = ["1|u1|a", "2|u2|b"]
	var lines3: Array = ["1|u1|a", "2|u2|c"]
	_check("决策摘要：相同序列哈希一致（64 位十六进制）", MetricsClass.decision_digest(lines1) == MetricsClass.decision_digest(lines2) and MetricsClass.decision_digest(lines1).length() == 64)
	_check("决策摘要：决策变化会改变哈希", MetricsClass.decision_digest(lines1) != MetricsClass.decision_digest(lines3))
	_check("决策摘要：顺序变化会改变哈希", MetricsClass.decision_digest(["a", "b"]) != MetricsClass.decision_digest(["b", "a"]))
	_check("round3 保留三位小数", absf(MetricsClass.round3(1.23456) - 1.235) < 0.0001)
