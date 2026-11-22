extends SceneTree
## R-46 / R-47 验收：探身射击的「判定位置」。
##
## R-46（用户 2026-11-21 确认）：站在掩体后没有 LoS 时，可以朝掩体【靠近敌人】的一侧探身射击。
##   人不动，判定位置挪到掩体另一侧；射完回缩，不会因此暴露给本来看不到自己的敌人。
##   候选必须同时满足 ①可通行 ②从判定格有 LoS ③比原位置更靠近目标 ④紧邻挡视线的掩体。
## R-47：处于监视状态时判定位置**恒为**探身格 —— 所以监视者会暴露在敌方视线里。
## R-51（2026-11-22）：本人站在掩体上不能探身。
## R-52（2026-11-22）：本人必须与那堵挡视线的掩体**正交相邻**；斜对角站着不算「在掩体后」。

const NO_CELL: Vector2i = CombatPeek.NO_CELL

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 探身射击判定位置（R-46 / R-47）===")
	_test_find_cell()
	_test_no_peek_cases()
	_test_resolve_positions()
	_test_overwatch_exposure()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 找判定格

func _test_find_cell() -> void:
	# 最典型的横向探身：单位(2,2)、掩体(3,2) 正右方挡住、目标(6,2) 同一排
	var grid: GridState = _make_grid(Vector2i(10, 6))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var basis: Vector2i = Vector2i(2, 2)
	var toward: Vector2i = Vector2i(6, 2)
	var peek: Vector2i = CombatPeek.find_cell(basis, toward, Callable(grid, "cell_kind_at"))
	_check("横向探身：找到判定格 %s" % str(peek), peek != NO_CELL)
	_check("判定格是 (2,1)（正北，与用户画的箭头一致）", peek == Vector2i(2, 1))
	_check("探身只能是上下左右四正交格（斜向不允许）",
		absi(peek.x - basis.x) + absi(peek.y - basis.y) == 1)

	# 关键规则（用户纠正过一次）：「更近」只是优先级，不是过滤条件。
	# 正对掩体时横探必然更远（这里 8.00 -> 8.06），但仍然必须允许。
	var d_before: int = BoardMetrics.euclidean_tiles(basis, toward)
	var d_after: int = BoardMetrics.euclidean_tiles(peek, toward)
	_check("这个例子里判定格其实**更远**（%d -> %d），仍然允许探身" % [d_before, d_after],
		d_after >= d_before)
	var sq_before: int = (basis.x - toward.x) * (basis.x - toward.x) + (basis.y - toward.y) * (basis.y - toward.y)
	var sq_after: int = (peek.x - toward.x) * (peek.x - toward.x) + (peek.y - toward.y) * (peek.y - toward.y)
	_check("平方距离同样更远（%d -> %d）却被接受 —— 证明它不是过滤条件" % [sq_before, sq_after],
		sq_after > sq_before)

	# 从判定格必须有 LoS（否则就不该被选中）
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(grid.cell_kind_at(cell))
	_check("判定格到目标 LoS 畅通",
		CombatLineOfSight.has_clear_los(peek, toward, blocking))
	_check("原位置到目标 LoS 是堵的（否则不需要探身）",
		not CombatLineOfSight.has_clear_los(basis, toward, blocking))


func _test_no_peek_cases() -> void:
	# ① LoS 本来就通 -> 不需要探身，返回 NO_CELL
	var basis: Vector2i = Vector2i(2, 2)
	var toward: Vector2i = Vector2i(6, 1)
	var open_grid: GridState = _make_grid(Vector2i(10, 6))
	_check("视线本来就通时不探身",
		CombatPeek.find_cell(basis, toward, Callable(open_grid, "cell_kind_at")) == NO_CELL)

	# ② 纯障碍（BLOCKER）不是掩体 -> 不能绕着它探身
	var blocker_grid: GridState = _make_grid(Vector2i(10, 6))
	blocker_grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.BLOCKER)
	_check("纯障碍挡路时不能探身",
		CombatPeek.find_cell(basis, toward, Callable(blocker_grid, "cell_kind_at")) == NO_CELL)

	# ③ 三层厚的墙：一格探身绕不过去（把正北那条路也堵上）
	var thick_grid: GridState = _make_grid(Vector2i(12, 8))
	for y: int in [1, 2, 3]:
		thick_grid.set_cell_kind(Vector2i(3, y), CellKind.Type.IMPASSABLE_COVER)
	thick_grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.IMPASSABLE_COVER)
	_check("三层厚的墙探身也看不到",
		CombatPeek.find_cell(basis, toward, Callable(thick_grid, "cell_kind_at")) == NO_CELL)

	# ③.5 【R-51】本人站在掩体上时**不能**探身（用户 2026-11-22 实机报的「敌人站在掩体上探身射我」）
	var on_cover: GridState = _make_grid(Vector2i(10, 6))
	on_cover.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	on_cover.set_cell_kind(basis, CellKind.Type.PASSABLE_COVER)   # 本人站在半身掩体（沙袋）上
	_check("站在半身掩体上不能探身",
		CombatPeek.find_cell(basis, toward, Callable(on_cover, "cell_kind_at")) == NO_CELL)
	# 对照：同一张图，本人站回空地就必须能探身（证明上一条不是「永远返回 NO_CELL」）
	var on_open: GridState = _make_grid(Vector2i(10, 6))
	on_open.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	_check("对照：同样布局、本人站空地时仍能探身",
		CombatPeek.find_cell(basis, toward, Callable(on_open, "cell_kind_at")) != NO_CELL)
	# 防御性：数据出错把单位放到全身掩体/纯障碍上时，也不许探身
	var on_wall: GridState = _make_grid(Vector2i(10, 6))
	on_wall.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	on_wall.set_cell_kind(basis, CellKind.Type.IMPASSABLE_COVER)
	_check("站在全身掩体上（异常数据）也不探身",
		CombatPeek.find_cell(basis, toward, Callable(on_wall, "cell_kind_at")) == NO_CELL)

	# ③.6 【R-52】必须与掩体**正交相邻**（紧贴着墙）才能探身。
	#   下面的反例是从「12×8 单掩体棋盘全枚举」扫描出来的真实反例（旧实现确实会放行）：
	#     掩体 (5,4)；本人 (4,2) 与掩体曼哈顿距离 3（根本不相邻），旧实现挑 (4,3) 当判定格 ——
	#     因为 (4,3) 与掩体斜邻、又恰好与本人正交相邻。
	var far_grid: GridState = _make_grid(Vector2i(12, 8))
	far_grid.set_cell_kind(Vector2i(5, 4), CellKind.Type.IMPASSABLE_COVER)
	var far_kind: Callable = Callable(far_grid, "cell_kind_at")
	_check("与掩体不相邻时不能探身（旧实现会挑 (4,3)）",
		CombatPeek.find_cell(Vector2i(4, 2), Vector2i(5, 7), far_kind) == NO_CELL)
	# 对照（同一张图、同一堵掩体）：正交贴上去就必须能探身 —— 证明上一条不是「永远 NO_CELL」
	_check("对照：正交贴着同一堵掩体时仍能探身",
		CombatPeek.find_cell(Vector2i(5, 3), Vector2i(5, 7), far_kind) != CombatPeek.NO_CELL)

	# ④ 攻击者四个正交方向都不可站立 -> 没有可用的判定格
	var boxed_grid: GridState = _make_grid(Vector2i(10, 6))
	boxed_grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	for offset: Vector2i in [Vector2i(0,-1), Vector2i(-1,0), Vector2i(1,0), Vector2i(0,1)]:
		boxed_grid.set_cell_kind(basis + offset, CellKind.Type.IMPASSABLE_COVER)
	_check("四个正交方向都不可站立时不能探身",
		CombatPeek.find_cell(basis, toward, Callable(boxed_grid, "cell_kind_at")) == NO_CELL)


# ---------------------------------------------------------------- 两个判定位置

func _test_resolve_positions() -> void:
	var grid: GridState = _make_grid(Vector2i(10, 6))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")

	# 「无阻挡」必须用**一块没有掩体的棋盘**，否则射线恰好穿过掩体就又变成探身了
	var open_grid: GridState = _make_grid(Vector2i(10, 6))
	var plain: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 2), Vector2i(6, 1), false, Callable(open_grid, "cell_kind_at"))
	_check("无阻挡时两个判定位置 == 实际位置",
		plain["attacker_cell"] == Vector2i(2, 2) and plain["defender_los_cell"] == Vector2i(6, 1))
	_check("无阻挡时不算探身",
		not plain["attacker_peeked"] and not plain["defender_peeked"])

	# 攻击方被掩体挡住 -> 自动探身（正北）
	var peeked: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 2), Vector2i(6, 2), false, kind_of)
	_check("攻击方挡住视线时自动探身", peeked["attacker_peeked"])
	_check("攻击方判定位置 = (2,1)（正北）", peeked["attacker_cell"] == Vector2i(2, 1))
	_check("防守方判定位置不变",
		peeked["defender_los_cell"] == Vector2i(6, 2) and not peeked["defender_peeked"])

	# **口径变更后的边界（2026-11-21，supercover）**：只剩单格掩体时，
	# 绕出去的那条线一定会「擦到墙角」，按新规则（线碰到就算挡）就绕不出去。
	var single_block_watcher: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 2), Vector2i(4, 2), true, kind_of)
	_check("单格掩体后面探不出去（新口径：擦角也算挡）",
		not single_block_watcher["defender_peeked"])

	# 防守方在监视、且贴在**两格高**的掩体后 -> 判定位置挪到掩体外（R-47），实际格子不变
	# 用两格高的墙（与用户原图一致）：单格掩体时代码会靠 Bresenham 从墙角挤过去，
	# 现在不允许，必须真的从墙的尽头绕出去。
	var wall_grid: GridState = _make_grid(Vector2i(10, 6))
	wall_grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	wall_grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	var wall_kind: Callable = Callable(wall_grid, "cell_kind_at")
	var watcher: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 1), Vector2i(4, 2), true, wall_kind)
	_check("监视者的判定位置挪到掩体外", watcher["defender_peeked"])
	_check("监视者的**实际**格子不变（距离/掩体仍按它算）",
		watcher["defender_cell"] == Vector2i(4, 2))
	_check("监视者的判定位置是它的四正交邻格（%s）" % str(watcher["defender_los_cell"]),
		_manhattan(watcher["defender_los_cell"], Vector2i(4, 2)) == 1)


func _test_overwatch_exposure() -> void:
	# R-47 的意义：监视者探出身 -> 敌人能看见它 -> 也就能打它
	# 用**两格高**的掩体（和用户原图一样）：单格掩体时斜线会擦到墙角，探出去也还是被挡着
	var grid: GridState = _make_grid(Vector2i(10, 6))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")
	# 攻击方放到 (2,1)：新口径下「擦到墙角也算挡」，所以必须从墙的上方绕过去才谈得上暴露
	var positions: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 1), Vector2i(4, 2), true, kind_of)
	# 判定位置确实移出了掩体（「能不能被看到」用哪一格，是结构问题）
	_check("监视者的判定位置 ≠ 它的实际位置",
		positions["defender_los_cell"] != positions["defender_cell"])
	_check("监视者的判定位置是它的四正交邻格",
		absi(positions["defender_los_cell"].x - positions["defender_cell"].x) \
			+ absi(positions["defender_los_cell"].y - positions["defender_cell"].y) == 1)
	# 注：这里**不**断言「敌人一定看得到它」——单格掩体时斜线会擦到墙角，
	# 探出去可能仍然被挡。规则层面要守的是「可选中性按判定格判」，由上面的结构断言覆盖。
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(grid.cell_kind_at(cell))
	_check("监视者实际位置仍被掩体挡住（所以平时不可选中）",
		not CombatLineOfSight.has_clear_los(Vector2i(2, 2), Vector2i(4, 2), blocking))


# ---------------------------------------------------------------- 工具

func _make_grid(size: Vector2i) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	for y: int in size.y:
		for x: int in size.x:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	return grid


func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
