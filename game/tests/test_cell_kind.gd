extends SceneTree
## CellKind 语义守卫（2026-11-24 用户确认水域口径后新增）。
## 深水/海洋：不可通行、**不挡视线**、无掩体加成。
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== CellKind 语义 ===")
	_check("OPEN 可通行", not CellKind.blocks_movement(CellKind.Type.OPEN))
	_check("OPEN 不挡视线", not CellKind.blocks_los(CellKind.Type.OPEN))
	_check("半掩体可通行", not CellKind.blocks_movement(CellKind.Type.PASSABLE_COVER))
	_check("半掩体是掩体", CellKind.is_cover(CellKind.Type.PASSABLE_COVER))
	_check("全掩体不可通行", CellKind.blocks_movement(CellKind.Type.IMPASSABLE_COVER))
	_check("全掩体挡视线", CellKind.blocks_los(CellKind.Type.IMPASSABLE_COVER))
	_check("BLOCKER 不可通行且挡视线", CellKind.blocks_movement(CellKind.Type.BLOCKER) and CellKind.blocks_los(CellKind.Type.BLOCKER))
	_check("DEEP_WATER 不可通行", CellKind.blocks_movement(CellKind.Type.DEEP_WATER))
	_check("DEEP_WATER **不挡视线**（可以隔着河开枪）", not CellKind.blocks_los(CellKind.Type.DEEP_WATER))
	_check("DEEP_WATER 不是掩体", not CellKind.is_cover(CellKind.Type.DEEP_WATER))
	_check("DEEP_WATER 是合法类型（存档校验）", CellKind.is_valid(CellKind.Type.DEEP_WATER))
	_check("名字 → 枚举可用", CellKind.from_name("DEEP_WATER") == CellKind.Type.DEEP_WATER)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
