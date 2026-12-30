extends SceneTree
## 归位守卫（审计后第 51 轮）：非 MoveAction 的占位变化 —— Displacement（盾击/暴风的失衡位移）、
## 恐惧 FearMoveAction、嘲讽 TauntMoveAction 等 —— 直接 grid.remove_unit / grid.place_unit，
## 不经过 MoveCommit/AI 那两条会 sync 的路。BattlePathfinder 的 A* 固体若不同步：
##   · 旧格「已空但仍 solid」→ find_path 把目标格当障碍 → 返回空 → MoveCommit.build null → 拒绝点击
##     （vol5 全流程真实点击 round 4 的真实阻塞）。
## 修法：GridState 记录脏格，BattlePathfinder 在 find_path 前惰性 flush。

func _initialize() -> void:
	var checks: int = 0
	var fails: int = 0
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(2, Vector2i(3, 3))
	var pf: BattlePathfinder = BattlePathfinder.new()
	pf.setup(grid)
	grid.take_dirty_cells()
	var before_old: bool = pf.find_path(Vector2i(1, 1), Vector2i(3, 3)).is_empty()
	if before_old:
		checks += 1
		print("  OK   基线：目标格 (3,3) 被占 → find_path 不经过它")
	else:
		fails += 1
		print("  FAIL 基线：被占格应不可达")
	# 直接改格（模拟 Displacement）：不调用任何 sync
	grid.remove_unit(2)
	grid.place_unit(2, Vector2i(6, 6))
	var after_old: Array = pf.find_path(Vector2i(1, 1), Vector2i(3, 3))
	checks += 1
	if not after_old.is_empty():
		print("  OK   位移后旧格 (3,3) 重新可达（path %d 步）" % after_old.size())
	else:
		fails += 1
		print("  FAIL 位移后旧格 (3,3) 仍被 A* 当障碍（find_path 空）")
	var after_new: Array = pf.find_path(Vector2i(1, 1), Vector2i(6, 6))
	checks += 1
	if after_new.is_empty():
		print("  OK   位移后新格 (6,6) 变为不可达（被占）")
	else:
		fails += 1
		print("  FAIL 位移后新格 (6,6) 仍可被当作落点")
	# 再把单位移回（另一类位移），(6,6) 又能走
	grid.remove_unit(2)
	grid.place_unit(2, Vector2i(8, 8))
	checks += 1
	if not pf.find_path(Vector2i(1, 1), Vector2i(6, 6)).is_empty():
		print("  OK   再次位移后 (6,6) 也恢复可达")
	else:
		fails += 1
		print("  FAIL 再次位移后 (6,6) 仍不可达")
	# 死亡（remove_unit 不移走）：旧格应重新可走
	grid.remove_unit(2)
	checks += 1
	if not pf.find_path(Vector2i(1, 1), Vector2i(8, 8)).is_empty():
		print("  OK   单位移除后其格重新可达")
	else:
		fails += 1
		print("  FAIL 单位移除后其格仍被 A* 当障碍")
	print("")
	print("检查 %d 项，失败 %d 项" % [checks, fails])
	quit(1 if fails > 0 else 0)
