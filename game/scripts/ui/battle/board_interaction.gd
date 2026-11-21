class_name BoardInteraction
extends RefCounted
## 表现层：世界坐标 ↔ 棋盘格的**唯一**换算处（UI-02）。
##
## 为什么需要它：
##   格子边长（32）和「格子中心怎么算」原先散在 `battle_3v3_scene` 里，
##   而 BoardView 高亮、鼠标拾取、伤害飘字都会要同一套换算。
##   统一搬到这里，只留一份（AGENTS §8.8：不复制实现，移动而非复制）。
##
## 设计取舍：屏幕 → 世界只接受 **Transform2D**，不接受 `Camera2D`。
##   这样它是纯函数，headless 下用构造出来的变换就能断言（含相机缩放）。
##   需要从相机取变换时，调用方写 `cam.get_canvas_transform()` 即可。
##
## 不做：不读 GridState、不判断可达性/可选中性、不画任何东西。


## 一格边长（像素）。R-42：地表材质与世界格子同为 32×32。
const CELL_SIZE: int = 32

## 越界哨兵值。刻意与 `BattlePathfinder.OUT_OF_BOUNDS` 取同一个值，
## 免得「拾取到哪一格」和「寻路找不到」出现两套越界表示。
const OUT_OF_BOUNDS: Vector2i = Vector2i(-1, -1)


## 格子坐标 → 该格**中心**的世界坐标。
static func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(
		float(cell.x) * CELL_SIZE + CELL_SIZE * 0.5,
		float(cell.y) * CELL_SIZE + CELL_SIZE * 0.5
	)


## 格子坐标 → 该格矩形（左上角 + 尺寸）。高亮/拾取框用它。
static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(
		Vector2(float(cell.x) * CELL_SIZE, float(cell.y) * CELL_SIZE),
		Vector2(CELL_SIZE, CELL_SIZE)
	)


## 世界坐标 → 格子坐标。**不做边界检查**：可能返回负数或超出棋盘。
static func cell_of(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_pos.x / float(CELL_SIZE)),
		floori(world_pos.y / float(CELL_SIZE))
	)


## 世界坐标 → 格子坐标，带边界检查；越界返回 `OUT_OF_BOUNDS`。
static func cell_at(world_pos: Vector2, grid_size: Vector2i) -> Vector2i:
	var cell: Vector2i = cell_of(world_pos)
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_size.x or cell.y >= grid_size.y:
		return OUT_OF_BOUNDS
	return cell


## 屏幕坐标 → 世界坐标。
## `canvas_transform` 来自 `camera.get_canvas_transform()`（它的方向是 世界 → 屏幕）。
static func screen_to_world(screen_pos: Vector2, canvas_transform: Transform2D) -> Vector2:
	return canvas_transform.affine_inverse() * screen_pos


## 世界坐标 → 屏幕坐标（上一函数的逆）。UI 定位飘字/气泡时用。
static func world_to_screen(world_pos: Vector2, canvas_transform: Transform2D) -> Vector2:
	return canvas_transform * world_pos
