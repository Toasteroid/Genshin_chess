class_name CombatLineOfSight
extends RefCounted
## 逻辑层：视线（LoS）几何。叶子模块，不依赖 GridState。
##
## **2026-11-21 口径变更（用户裁决，对齐 XCOM）**：
##   旧：格心到格心 **Bresenham** 直线，只有「线实际走过的那一串格子」才算阻挡。
##       问题：Bresenham 从起点走，线段擦过格子交角时 A→B 与 B→A 经过的格子不同，
##       实测真实地形 25440 对格子里有 **1632 对（6.4%）** 出现「A 看得见 B、B 看不见 A」。
##       表现层画出来的线（我方→敌方）与敌方开火用的判定（敌方→我方）因此会打架，
##       观感就是「线是红的，敌人却照样打中」。
##   新：改为 **supercover**（线段触及的格子全算）。
##       规则一句话：**线只要有任何一处红了，这次瞄准就不成立**。
##       好处：① 天然对称（几何相交是对称的）；② 与瞄准线的红段完全等价，
##             玩家看到什么就是什么，不再有「逻辑通、画面红」的矛盾。
##
## 其余口径不变：
##   · 从格心到格心；
##   · **起点格与终点格不参与阻挡判定**（射手与目标所在的格子不挡自己）；
##   · 用 Callable 传入「该格是否挡视线」，本模块不依赖 GridState / CellKind，保持零依赖，
##     避免 core 与 combat 之间出现环。
##
## 注意：类名带 Combat 前缀，因为 addons/ai_perception/line_of_sight.gd 已占用全局类名 LineOfSight
## （那个是给别的玩法用的 Bresenham 实现，与战斗无关）。

const EPS: float = 0.0001


## 射线经过的所有格，含起点与终点（Bresenham 顺序，仅供可视化/调试用）。
## ⚠️ 阻挡判定**不要**用它 —— 用 `cells_between()`（supercover，对称）。
static func cells_on_ray(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = absi(to_cell.x - from_cell.x)
	var dy: int = absi(to_cell.y - from_cell.y)
	var step_x: int = 1 if from_cell.x < to_cell.x else -1
	var step_y: int = 1 if from_cell.y < to_cell.y else -1
	var err: int = dx - dy
	var current: Vector2i = from_cell

	while true:
		cells.append(current)
		if current == to_cell:
			break
		var doubled: int = err * 2
		if doubled > -dy:
			err -= dy
			current.x += step_x
		if doubled < dx:
			err += dx
			current.y += step_y

	return cells


## 线段「触及」的中间格（不含两端）—— supercover。
## 用闭区间矩形求交，因此**擦到角**的格子也算：这正是「线红了就算被挡」的依据。
## 求交是对称的，所以 `cells_between(a, b)` 与 `cells_between(b, a)` 得到同一集合。
static func cells_between(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from_cell == to_cell:
		return out
	# 以「格」为单位：从 A 的格心到 B 的格心
	var p0: Vector2 = Vector2(from_cell.x + 0.5, from_cell.y + 0.5)
	var p1: Vector2 = Vector2(to_cell.x + 0.5, to_cell.y + 0.5)
	var min_x: int = mini(from_cell.x, to_cell.x) - 1
	var max_x: int = maxi(from_cell.x, to_cell.x) + 1
	var min_y: int = mini(from_cell.y, to_cell.y) - 1
	var max_y: int = maxi(from_cell.y, to_cell.y) + 1
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var cell: Vector2i = Vector2i(x, y)
			if cell == from_cell or cell == to_cell:
				continue   # 两端不参与
			if _segment_touches_cell(p0, p1, cell):
				out.append(cell)
	return out


## 线段与一格（闭区间矩形）是否相交。
static func _segment_touches_cell(p0: Vector2, p1: Vector2, cell: Vector2i) -> bool:
	var t0: float = 0.0
	var t1: float = 1.0
	var d: Vector2 = p1 - p0
	var low: Vector2 = Vector2(cell.x, cell.y)
	var high: Vector2 = Vector2(cell.x + 1.0, cell.y + 1.0)
	if absf(d.x) < EPS:
		if p0.x < low.x - EPS or p0.x > high.x + EPS:
			return false
	else:
		var ta: float = (low.x - p0.x) / d.x
		var tb: float = (high.x - p0.x) / d.x
		if ta > tb:
			var swap_x: float = ta
			ta = tb
			tb = swap_x
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1 + EPS:
			return false
	if absf(d.y) < EPS:
		if p0.y < low.y - EPS or p0.y > high.y + EPS:
			return false
	else:
		var tc: float = (low.y - p0.y) / d.y
		var td: float = (high.y - p0.y) / d.y
		if tc > td:
			var swap_y: float = tc
			tc = td
			td = swap_y
		t0 = maxf(t0, tc)
		t1 = minf(t1, td)
		if t0 > t1 + EPS:
			return false
	return t1 >= -EPS and t0 <= 1.0 + EPS


## 视线是否通畅。is_blocking 接受 Vector2i 返回 bool。
## 语义：**只要线触及的任一中间格挡视线，就不通**（与瞄准线红段完全等价）。
static func has_clear_los(from_cell: Vector2i, to_cell: Vector2i, is_blocking: Callable) -> bool:
	if from_cell == to_cell:
		return true
	for cell: Vector2i in cells_between(from_cell, to_cell):
		if bool(is_blocking.call(cell)):
			return false
	return true