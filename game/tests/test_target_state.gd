extends SceneTree
## TargetState 守卫：靶子状态（可破坏道具）的唯一所有者，纯逻辑。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 靶子状态（TargetState）===")
	var targets: TargetState = TargetState.new()
	var errors: Array[String] = targets.setup([
		{"cell": [5, 2], "hp": 1},
		{"cell": [6, 2], "hp": 2},
	])
	_check("setup 干净（%s）" % str(errors), errors.is_empty())
	_check("两个靶子", targets.remaining() == 2)
	_check("按格查询", targets.has(Vector2i(5, 2)) and targets.has(Vector2i(6, 2)))
	_check("不在的格返回 false", not targets.has(Vector2i(9, 9)))
	_check("HP 读得到（%d / %d）" % [targets.hp(Vector2i(5, 2)), targets.hp(Vector2i(6, 2))],
		targets.hp(Vector2i(5, 2)) == 1 and targets.hp(Vector2i(6, 2)) == 2)

	var destroyed_cells: Array = []
	targets.destroyed.connect(func(cell: Vector2i) -> void: destroyed_cells.append(cell))
	_check("多血靶子第一次没打掉", targets.damage(Vector2i(6, 2), 1) == false and targets.hp(Vector2i(6, 2)) == 1)
	_check("第二次打掉", targets.damage(Vector2i(6, 2), 1) == true)
	_check("打掉时发信号（%s）" % str(destroyed_cells), destroyed_cells == [Vector2i(6, 2)])
	_check("打掉后剩余 1", targets.remaining() == 1)
	_check("重复打同一格返回 false（并告警）", targets.damage(Vector2i(6, 2), 1) == false)

	# 高价值物品（第六章）：同一份 TargetState 扩展 tier/score 元数据；计分只在打掉时累加
	var valuables: TargetState = TargetState.new()
	var v_errors: Array[String] = valuables.setup([
		{"cell": [1, 1], "hp": 10, "tier": "A", "score": 13},
		{"cell": [2, 1], "hp": 2, "tier": "D", "score": 3},
	])
	_check("valuables setup 干净（%s）" % str(v_errors), v_errors.is_empty())
	_check("读取 tier/score（%s/%d）" % [valuables.tier(Vector2i(1, 1)), valuables.score_of(Vector2i(1, 1))],
		valuables.tier(Vector2i(1, 1)) == "A" and valuables.score_of(Vector2i(1, 1)) == 13)
	var valuable_events: Array = []
	valuables.valuable_destroyed.connect(func(cell: Vector2i, tier: String, score: int) -> void:
		valuable_events.append([cell, tier, score]))
	_check("A 级未打掉前总分 0", valuables.score() == 0)
	_check("A 级受 5 伤未打掉（剩余 5）", valuables.damage(Vector2i(1, 1), 5) == false and valuables.hp(Vector2i(1, 1)) == 5)
	_check("A 级再受 5 伤打掉并 +13 分", valuables.damage(Vector2i(1, 1), 5) == true and valuables.score() == 13)
	_check("valuable_destroyed 带 tier/score（%s）" % str(valuable_events), valuable_events == [[Vector2i(1, 1), "A", 13]])
	_check("destroy 无视 HP 直接打掉 D 级并 +3 分", valuables.destroy(Vector2i(2, 1)) == true and valuables.score() == 16)
	_check("打掉后 remaining=0", valuables.remaining() == 0)

	# 快照：元数据与总分随快照往返；旧形状（无 tier/score）快照字节不变
	var v_snap: Dictionary = valuables.to_snapshot()
	_check("快照含 score_total=16（%s）" % str(v_snap), int(v_snap.get("score_total", -1)) == 16)
	var restored: TargetState = TargetState.new()
	restored.restore_snapshot(v_snap)
	_check("恢复后总分仍 16", restored.score() == 16)
	var plain: TargetState = TargetState.new()
	plain.setup([{"cell": [5, 2], "hp": 1}])
	_check("旧形状快照不多写字段（%s）" % str(plain.to_snapshot()),
		plain.to_snapshot() == {"cells": [{"cell": [5, 2], "hp": 1}]})
	var planted: TargetState = TargetState.new()
	planted.setup([{"cell": [3, 3], "hp": 7, "tier": "B", "score": 9}])
	planted.damage(Vector2i(3, 3), 2)
	var round_trip: TargetState = TargetState.new()
	round_trip.restore_snapshot(planted.to_snapshot())
	_check("恢复后 tier/score/HP 保留（%s/%d/%d）" % [round_trip.tier(Vector2i(3, 3)),
		round_trip.score_of(Vector2i(3, 3)), round_trip.hp(Vector2i(3, 3))],
		round_trip.tier(Vector2i(3, 3)) == "B" and round_trip.score_of(Vector2i(3, 3)) == 9
		and round_trip.hp(Vector2i(3, 3)) == 5 and round_trip.score() == 0)

	# 非法数据要报错，不静默
	var bad: TargetState = TargetState.new()
	var bad_errors: Array[String] = bad.setup([{"cell": [1, 2]}, {"cell": "x"}, {"cell": [1, 2]}])
	_check("非法条目被报错（%s）" % str(bad_errors), bad_errors.size() == 2)
	_check("合法条目仍然建立", bad.remaining() == 1)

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
