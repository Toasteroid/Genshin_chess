extends SceneTree
## 棋盘 / 视线 / 可选中性 headless 自测。
## 运行：godot --headless --path game --import 然后 -s res://tests/test_grid_and_targeting.gd
##
## 覆盖 AGENTS.md §7「涉及网格/寻路的改动必须验证至少一次有障碍/无路径的场景」。

const CellKind = preload("res://scripts/shared/cell_kind.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Sight = preload("res://scripts/systems/combat/combat_line_of_sight.gd")
const Targeting = preload("res://scripts/systems/combat/targeting.gd")

const FULL: float = 0.40
const HALF: float = 0.20

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess 棋盘 / 视线 / 可选中性自测 ===")
	_test_cell_kind()
	_test_grid_state()
	_test_serialization()
	_test_los()
	_test_targeting()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 格子类型

func _test_cell_kind() -> void:
	_check("空地 不挡视线", not CellKind.blocks_los(CellKind.Type.OPEN))
	_check("空地 可通行", not CellKind.blocks_movement(CellKind.Type.OPEN))
	_check("空地 非掩体", not CellKind.is_cover(CellKind.Type.OPEN))

	_check("可通过掩体 不挡视线", not CellKind.blocks_los(CellKind.Type.PASSABLE_COVER))
	_check("可通过掩体 可通行", not CellKind.blocks_movement(CellKind.Type.PASSABLE_COVER))
	_check("可通过掩体 是掩体", CellKind.is_cover(CellKind.Type.PASSABLE_COVER))

	_check("不可通过掩体 挡视线", CellKind.blocks_los(CellKind.Type.IMPASSABLE_COVER))
	_check("不可通过掩体 不可通行", CellKind.blocks_movement(CellKind.Type.IMPASSABLE_COVER))
	_check("不可通过掩体 是掩体", CellKind.is_cover(CellKind.Type.IMPASSABLE_COVER))

	_check("纯障碍 挡视线", CellKind.blocks_los(CellKind.Type.BLOCKER))
	_check("纯障碍 不可通行", CellKind.blocks_movement(CellKind.Type.BLOCKER))
	_check("纯障碍 非掩体", not CellKind.is_cover(CellKind.Type.BLOCKER))


# ---------------------------------------------------------------- 棋盘状态

func _test_grid_state() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))

	# 边界
	_check("(0,0) 在界内", grid.is_inside(Vector2i(0, 0)))
	_check("(9,9) 在界内", grid.is_inside(Vector2i(9, 9)))
	_check("(10,0) 越界", not grid.is_inside(Vector2i(10, 0)))
	_check("(-1,0) 越界", not grid.is_inside(Vector2i(-1, 0)))

	# 默认空地
	_check("默认是空地", grid.get_cell_kind(Vector2i(3, 3)) == CellKind.Type.OPEN)

	# 地形可通行性
	grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.IMPASSABLE_COVER)
	_check("障碍格 不可通行", not grid.is_terrain_walkable(Vector2i(4, 4)))
	_check("障碍格 挡视线", grid.is_los_blocking(Vector2i(4, 4)))
	grid.set_cell_kind(Vector2i(4, 5), CellKind.Type.PASSABLE_COVER)
	_check("可通过掩体 可通行", grid.is_terrain_walkable(Vector2i(4, 5)))
	_check("可通过掩体 不挡视线", not grid.is_los_blocking(Vector2i(4, 5)))

	# 设置回 OPEN 会清掉登记
	grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.OPEN)
	_check("改回空地后可通行", grid.is_terrain_walkable(Vector2i(4, 4)))

	# 占用
	_check("空格 occupant = -1", grid.get_occupant(Vector2i(2, 2)) == -1)
	_check("放下单位成功", grid.place_unit(7, Vector2i(2, 2)))
	_check("占位正确", grid.get_occupant(Vector2i(2, 2)) == 7)
	_check("反查位置正确", grid.get_cell_of(7) == Vector2i(2, 2))

	# 不能站在障碍格上
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	_check("不能站在障碍格", not grid.place_unit(8, Vector2i(3, 3)))

	# 不能被另一个单位抢占
	_check("不能抢占", not grid.place_unit(9, Vector2i(2, 2)))

	# 移动会更新双向映射
	_check("移动到新格", grid.place_unit(7, Vector2i(5, 5)))
	_check("旧格已释放", grid.get_occupant(Vector2i(2, 2)) == -1)
	_check("新格已占用", grid.get_occupant(Vector2i(5, 5)) == 7)

	# 移除
	grid.remove_unit(7)
	_check("移除后格子空出", grid.get_occupant(Vector2i(5, 5)) == -1)
	_check("移除后反查失效", not grid.has_unit(7))

	# 占用阻挡（普通单位 vs 倒地者）
	grid.place_unit(11, Vector2i(6, 6))
	var blocks_always: Callable = func(_id: int) -> bool: return true
	var never_blocks: Callable = func(_id: int) -> bool: return false
	_check("普通单位阻挡通行", not grid.is_walkable_for(Vector2i(6, 6), 12, blocks_always))
	_check("倒地者可被穿过", grid.is_walkable_for(Vector2i(6, 6), 12, never_blocks))
	_check("自己所在格可行走", grid.is_walkable_for(Vector2i(6, 6), 11, blocks_always))


# ---------------------------------------------------------------- 序列化

func _test_serialization() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 8))
	grid.set_cell_kind(Vector2i(1, 1), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.PASSABLE_COVER)
	grid.set_cell_kind(Vector2i(3, 1), CellKind.Type.BLOCKER)
	grid.place_unit(21, Vector2i(5, 5))
	grid.place_unit(22, Vector2i(6, 6))

	var saved: Dictionary = grid.to_dict()

	# 过一遍 JSON 往返，模拟真实存档
	var as_text: String = JSON.stringify(saved)
	var parsed: Dictionary = JSON.parse_string(as_text) as Dictionary

	var loaded: GridState = GridState.new()
	_check("存档可载入", loaded.load_from_dict(parsed))
	_check("尺寸一致", loaded.get_grid_size() == Vector2i(12, 8))
	_check("不可通过掩体一致", loaded.get_cell_kind(Vector2i(1, 1)) == CellKind.Type.IMPASSABLE_COVER)
	_check("可通过掩体一致", loaded.get_cell_kind(Vector2i(2, 1)) == CellKind.Type.PASSABLE_COVER)
	_check("纯障碍一致", loaded.get_cell_kind(Vector2i(3, 1)) == CellKind.Type.BLOCKER)
	_check("单位位置一致 A", loaded.get_cell_of(21) == Vector2i(5, 5))
	_check("单位位置一致 B", loaded.get_cell_of(22) == Vector2i(6, 6))
	_check("占用反查一致", loaded.get_occupant(Vector2i(5, 5)) == 21)

	# 深拷贝互不影响（用界内格，否则 set 会被拒绝而变成假通过）
	var copy: GridState = grid.duplicate_state()
	copy.set_cell_kind(Vector2i(9, 6), CellKind.Type.IMPASSABLE_COVER)
	_check("深拷贝本身已修改", copy.get_cell_kind(Vector2i(9, 6)) == CellKind.Type.IMPASSABLE_COVER)
	_check("深拷贝互不影响", grid.get_cell_kind(Vector2i(9, 6)) == CellKind.Type.OPEN)


# ---------------------------------------------------------------- 视线

func _test_los() -> void:
	# 射线几何
	var ray: Array[Vector2i] = Sight.cells_on_ray(Vector2i(0, 0), Vector2i(3, 0))
	_check("直线射线含两端 = 4 格", ray.size() == 4 and ray[0] == Vector2i(0, 0) and ray[3] == Vector2i(3, 0))
	_check("中间格不含两端", Sight.cells_between(Vector2i(0, 0), Vector2i(3, 0)).size() == 2)
	_check("相邻格中间为空", Sight.cells_between(Vector2i(0, 0), Vector2i(1, 0)).is_empty())

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var blocking: Callable = Callable(grid, "is_los_blocking")

	# 无遮挡
	_check("无遮挡 -> 视线通", Sight.has_clear_los(Vector2i(1, 5), Vector2i(6, 5), blocking))

	# 不可通过掩体挡住
	grid.set_cell_kind(Vector2i(4, 5), CellKind.Type.IMPASSABLE_COVER)
	_check("不可通过掩体 -> 视线断", not Sight.has_clear_los(Vector2i(1, 5), Vector2i(6, 5), blocking))

	# 可通过掩体不挡视线
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(10, 10))
	grid2.set_cell_kind(Vector2i(4, 5), CellKind.Type.PASSABLE_COVER)
	var blocking2: Callable = Callable(grid2, "is_los_blocking")
	_check("可通过掩体 -> 视线仍通", Sight.has_clear_los(Vector2i(1, 5), Vector2i(6, 5), blocking2))

	# 纯障碍挡视线
	grid2.set_cell_kind(Vector2i(4, 5), CellKind.Type.BLOCKER)
	_check("纯障碍 -> 视线断", not Sight.has_clear_los(Vector2i(1, 5), Vector2i(6, 5), blocking2))

	# 起点格挡视线也不影响（射手所在格不判自己）
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(10, 10))
	grid3.set_cell_kind(Vector2i(1, 5), CellKind.Type.IMPASSABLE_COVER)
	var blocking3: Callable = Callable(grid3, "is_los_blocking")
	_check("起点格挡视线不影响", Sight.has_clear_los(Vector2i(1, 5), Vector2i(6, 5), blocking3))

	# 自己看自己
	_check("同格 -> 视线通", Sight.has_clear_los(Vector2i(5, 5), Vector2i(5, 5), blocking))


# ---------------------------------------------------------------- 可选中性 / 掩体

func _test_targeting() -> void:
	var attacker: Vector2i = Vector2i(1, 5)
	var target: Vector2i = Vector2i(6, 5)

	# ---- 场景 1：无掩体
	var open_grid: GridState = GridState.new()
	open_grid.set_grid_size(Vector2i(10, 10))
	var open_kind: Callable = Callable(open_grid, "cell_kind_at")
	_check("无掩体 可选中", Targeting.can_be_targeted(attacker, target, open_kind))
	_check("无掩体 加成为 0",
		_eq(Targeting.cover_bonus(attacker, target, open_kind, false, FULL, HALF), 0.0))

	# ---- 场景 2：不可通过掩体在射线上，目标未探身
	var full_grid: GridState = GridState.new()
	full_grid.set_grid_size(Vector2i(10, 10))
	full_grid.set_cell_kind(Vector2i(5, 5), CellKind.Type.IMPASSABLE_COVER)
	var full_kind: Callable = Callable(full_grid, "cell_kind_at")
	_check("全身掩体 未探身 -> 不可选中",
		not Targeting.can_be_targeted(attacker, target, full_kind))
	# R-14 修正（2026-11-22 用户实机报「红线却打中」）：探身**不给穿墙豁免**。
	# 探身的效果是「判定位置挪到掩体外侧」，所以能打的是**判定格**，不是墙后那一格。
	_check("全身掩体 探身也不许隔墙打（判定格被挡时不可选中）",
		not Targeting.can_be_targeted(attacker, target, full_kind))
	_check("探身时打的是判定格：判定格可见 -> 可选中",
		Targeting.can_be_targeted(attacker, Vector2i(6, 4), full_kind))
	_check("全身掩体 探身 -> +40%",
		_eq(Targeting.cover_bonus(attacker, target, full_kind, true, FULL, HALF), 0.40))
	_check("全身掩体 未探身 -> 加成 0",
		_eq(Targeting.cover_bonus(attacker, target, full_kind, false, FULL, HALF), 0.0))

	# ---- 场景 3：可通过掩体在射线上
	var half_grid: GridState = GridState.new()
	half_grid.set_grid_size(Vector2i(10, 10))
	half_grid.set_cell_kind(Vector2i(5, 5), CellKind.Type.PASSABLE_COVER)
	var half_kind: Callable = Callable(half_grid, "cell_kind_at")
	_check("半身掩体 -> 可选中（不挡视线）",
		Targeting.can_be_targeted(attacker, target, half_kind))
	_check("半身掩体 -> +20%",
		_eq(Targeting.cover_bonus(attacker, target, half_kind, false, FULL, HALF), 0.20))
	_check("半身掩体 探身仍 +20%（不叠加）",
		_eq(Targeting.cover_bonus(attacker, target, half_kind, true, FULL, HALF), 0.20))

	# ---- 场景 4：掩体在目标旁边但不在射线上
	var flank_grid: GridState = GridState.new()
	flank_grid.set_grid_size(Vector2i(10, 10))
	flank_grid.set_cell_kind(Vector2i(6, 4), CellKind.Type.IMPASSABLE_COVER)
	var flank_kind: Callable = Callable(flank_grid, "cell_kind_at")
	_check("掩体不在射线上 -> 可选中（侧翼可打）",
		Targeting.can_be_targeted(attacker, target, flank_kind))
	_check("掩体不在射线上 -> 无加成",
		_eq(Targeting.cover_bonus(attacker, target, flank_kind, false, FULL, HALF), 0.0))

	# ---- 场景 5：绕侧翼打全身掩体后的目标（P0-8 的破解方式）
	var flanker: Vector2i = Vector2i(6, 0)
	_check("侧翼攻击者 可选中全身掩体后的目标",
		Targeting.can_be_targeted(flanker, target, full_kind))
	_check("侧翼攻击者 无掩体加成",
		_eq(Targeting.cover_bonus(flanker, target, full_kind, false, FULL, HALF), 0.0))

	# ---- 场景 6：纯障碍挡视线但不给掩体
	var blocker_grid: GridState = GridState.new()
	blocker_grid.set_grid_size(Vector2i(10, 10))
	blocker_grid.set_cell_kind(Vector2i(5, 5), CellKind.Type.BLOCKER)
	var blocker_kind: Callable = Callable(blocker_grid, "cell_kind_at")
	_check("纯障碍 -> 不可选中",
		not Targeting.can_be_targeted(attacker, target, blocker_kind))
	_check("纯障碍 -> 即使探身也没有掩体加成",
		_eq(Targeting.cover_bonus(attacker, target, blocker_kind, true, FULL, HALF), 0.0))

	# ---- 场景 7：全身掩体优先于半身掩体（取最高，不叠加）
	var mixed_grid: GridState = GridState.new()
	mixed_grid.set_grid_size(Vector2i(10, 10))
	mixed_grid.set_cell_kind(Vector2i(5, 5), CellKind.Type.IMPASSABLE_COVER)
	mixed_grid.set_cell_kind(Vector2i(5, 4), CellKind.Type.PASSABLE_COVER)
	var mixed_kind: Callable = Callable(mixed_grid, "cell_kind_at")
	_check("混合掩体 探身取 40% 而非 60%",
		_eq(Targeting.cover_bonus(attacker, target, mixed_kind, true, FULL, HALF), 0.40))


# ---------------------------------------------------------------- 断言工具

func _eq(actual: float, expected: float) -> bool:
	return absf(actual - expected) < 0.0001


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
