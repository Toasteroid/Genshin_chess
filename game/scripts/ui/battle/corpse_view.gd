class_name CorpseView
extends Node2D
## 尸体表现层：每个尸体格画一个暗色方块 + 红叉（face=south）。
## 只读 session.corpses，不参与任何逻辑。

const BODY_COLOR: Color = Color(0.20, 0.16, 0.16, 0.85)
const CROSS_COLOR: Color = Color(0.90, 0.20, 0.20, 0.95)
const CELL_SIZE: float = 32.0

var _cells: Array[Vector2i] = []


func sync_from(field: CorpseField) -> void:
	var next: Array[Vector2i] = []
	if field != null:
		for raw: Variant in field.cells():
			next.append(raw as Vector2i)
	if next == _cells:
		return
	_cells = next
	queue_redraw()


func cell_count() -> int:
	return _cells.size()


func _draw() -> void:
	for cell: Vector2i in _cells:
		var center: Vector2 = BoardInteraction.cell_center(cell)
		var half: float = CELL_SIZE * 0.34
		draw_rect(Rect2(center - Vector2(half, half), Vector2(half * 2.0, half * 2.0)), BODY_COLOR, true)
		draw_line(center - Vector2(half, half), center + Vector2(half, half), CROSS_COLOR, 3.0)
		draw_line(center + Vector2(-half, half), center + Vector2(half, -half), CROSS_COLOR, 3.0)
