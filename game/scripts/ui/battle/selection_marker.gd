extends Node2D
## 选中单位四角（2026-12-27 第 11 阶段「苍星霜轨」）：绘制交给 TacticalOverlayPainter 的霜枝角括号贴图；
## 缺图时 painter 自动回退三遍发光线。挂在 BoardView 上（地面高亮层），位于小人/武器之下；只做表现，不拥有选中状态。

const INVALID: Vector2i = BoardInteraction.OUT_OF_BOUNDS
const StyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
const PainterClass = preload("res://scripts/ui/battle/tactical_overlay_painter.gd")

var _cell: Vector2i = INVALID


func _ready() -> void:
	StyleClass.prewarm()


func set_cell(cell: Vector2i) -> void:
	if _cell == cell:
		return
	_cell = cell
	queue_redraw()


func _draw() -> void:
	if _cell == INVALID:
		return
	var rect: Rect2 = BoardInteraction.cell_rect(_cell).grow(1.0)
	PainterClass.draw_selection_corners(self, rect, StyleClass.SELECTED_ACCENT)
