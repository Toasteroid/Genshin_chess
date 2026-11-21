class_name BoardMetrics
extends RefCounted
## 逻辑层：棋盘的两种距离度量。纯函数，不持有状态，不引用表现层。
##
## 依据 P0-5（已确认）：
##   站位与移动  -> 切比雪夫（斜向 1 格算 1 格，与 XCOM 2 一致）
##   视线与射程  -> 欧氏距离，向下取整（E4：floor）
##
## 两个度量绝不能混用：SPEED/AP 用 chebyshev，命中率/LoS/射程用 euclidean_tiles。


## 切比雪夫距离：横向、纵向、斜向都记 1 格。用于移动计格与 SPEED。
static func chebyshev(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var delta: Vector2i = to_cell - from_cell
	return maxi(absi(delta.x), absi(delta.y))


## 欧氏距离向下取整的整数格数。用于射程、命中距离衰减、LoS 距离。
## 例：斜向 3 格 = floor(4.243) = 4 格。
static func euclidean_tiles(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var delta: Vector2 = Vector2(to_cell - from_cell)
	return int(floor(delta.length()))


## 是否在「身边 8 格」内（含斜角 4 格）。用于协助撤退、紧邻掩体判定。
static func is_adjacent8(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	return chebyshev(from_cell, to_cell) == 1


## 该格是否在目标的 8 邻域内（含正交与斜角）。
static func neighbors8(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx: int in [-1, 0, 1]:
		for dy: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			out.append(cell + Vector2i(dx, dy))
	return out
