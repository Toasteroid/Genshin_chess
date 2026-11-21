class_name BattleBoardView
extends Node2D
## 表现层：棋盘高亮层（UI-02 / UI-04）。
##
## 只画四类东西：
##   可达格（按 AP 分档两色）/ 悬停框 / 选中框 / 攻击目标框。
##
## **不读逻辑状态**：全部由场景通过 set_* 推过来，它就是个纯画布。
## 也不做拾取（拾取在 BoardInteraction + ClickRouter）。

const ONE_AP_FILL: Color = Color(0.35, 0.62, 0.95, 0.22)
const ALL_AP_FILL: Color = Color(0.95, 0.70, 0.30, 0.22)
const HOVER_LINE: Color = Color(1, 1, 1, 0.55)
const SELECTED_LINE: Color = Color(1.0, 0.90, 0.30, 0.95)
const TARGET_LINE: Color = Color(0.95, 0.35, 0.30, 0.95)
const LINE_WIDTH: float = 2.0

var _one_ap: Array[Vector2i] = []
var _all_ap: Array[Vector2i] = []
var _hover: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _selected: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _target: Vector2i = BoardInteraction.OUT_OF_BOUNDS


## 传入可达格（传 null 表示清空）。
func set_move_range(move_range: MoveRange) -> void:
	_one_ap = []
	_all_ap = []
	if move_range != null:
		_one_ap = move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
		_all_ap = move_range.cells_of_tier(MoveRange.Tier.ALL_AP)
	queue_redraw()


func set_hover(cell: Vector2i) -> void:
	if _hover == cell:
		return
	_hover = cell
	queue_redraw()


func set_selected(cell: Vector2i) -> void:
	if _selected == cell:
		return
	_selected = cell
	queue_redraw()


func set_target(cell: Vector2i) -> void:
	if _target == cell:
		return
	_target = cell
	queue_redraw()


## 清空全部高亮（只保留悬停）。
func clear_all() -> void:
	_one_ap = []
	_all_ap = []
	_selected = BoardInteraction.OUT_OF_BOUNDS
	_target = BoardInteraction.OUT_OF_BOUNDS
	queue_redraw()


func _draw() -> void:
	for cell: Vector2i in _one_ap:
		draw_rect(BoardInteraction.cell_rect(cell), ONE_AP_FILL)
	for cell: Vector2i in _all_ap:
		draw_rect(BoardInteraction.cell_rect(cell), ALL_AP_FILL)
	if _hover != BoardInteraction.OUT_OF_BOUNDS:
		draw_rect(BoardInteraction.cell_rect(_hover), HOVER_LINE, false, LINE_WIDTH)
	if _selected != BoardInteraction.OUT_OF_BOUNDS:
		draw_rect(BoardInteraction.cell_rect(_selected), SELECTED_LINE, false, LINE_WIDTH)
	if _target != BoardInteraction.OUT_OF_BOUNDS:
		draw_rect(BoardInteraction.cell_rect(_target), TARGET_LINE, false, LINE_WIDTH)
