extends Node2D
## 选中单位的红色发光四角。挂在 FxLayer 上、z_index 高于小人，
## 所以四个角不会被身体挡住；它只做表现，不拥有选中状态。

const INVALID: Vector2i = BoardInteraction.OUT_OF_BOUNDS
const GLOW: Color = Color(1.0, 0.12, 0.10, 0.95)
const GLOW_SOFT: Color = Color(1.0, 0.12, 0.10, 0.28)

var _cell: Vector2i = INVALID


func set_cell(cell: Vector2i) -> void:
	if _cell == cell:
		return
	_cell = cell
	queue_redraw()


func _draw() -> void:
	if _cell == INVALID:
		return
	var rect: Rect2 = BoardInteraction.cell_rect(_cell).grow(1.0)
	var arm: float = minf(rect.size.x, rect.size.y) * 0.30
	var corners: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	var dirs: Array[Array] = [
		[Vector2(1, 0), Vector2(0, 1)],
		[Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(-1, 0), Vector2(0, -1)],
		[Vector2(1, 0), Vector2(0, -1)],
	]
	for glow_pass: int in [0, 1, 2]:
		var color: Color = GLOW_SOFT if glow_pass == 0 else GLOW
		var width: float = 7.0 if glow_pass == 0 else (3.5 if glow_pass == 1 else 1.8)
		for i: int in 4:
			for dir: Vector2 in dirs[i]:
				draw_line(corners[i], corners[i] + dir * arm, color, width)
