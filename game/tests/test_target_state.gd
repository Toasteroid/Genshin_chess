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
