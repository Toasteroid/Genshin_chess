class_name BattleBoardView
extends Node2D
## 表现层：棋盘高亮层（UI-02 / UI-04）。
##
## 只画五类东西：
##   可达格（按 AP 分档两色）/ 悬停框 / 选中框 / 攻击目标框 / **探身箭头**。
##
## 探身箭头（R-46）：从单位站的那格指向本次射击的「判定位置」，
## 让玩家一眼看出「这一枪是往哪个方向探出身去打的」。
##
## **不读逻辑状态**：全部由场景通过 set_* 推过来，它就是个纯画布。
## 也不做拾取（拾取在 BoardInteraction + ClickRouter）。

## UI-12-B：地块不再是半透明填充，改成「连通区域外边界的一圈荧光描边」（对齐 XCOM2）。
const ONE_AP_LINE: Color = Color(0.32, 0.72, 1.0, 0.95)
const ALL_AP_LINE: Color = Color(1.0, 0.78, 0.25, 0.95)
## 描边：向区域内缩 3px、凸角圆角半径 6px、线宽 2.5px
const OUTLINE_INSET: float = 3.0
## 圆角半径：只作用于凸角（凹角保持尖角，XCOM 也是这样）
const OUTLINE_RADIUS: float = 8.0
const OUTLINE_WIDTH: float = 2.5
## 瞄准虚线
const AIM_OK_COLOR: Color = Color(0.45, 0.80, 1.0, 0.95)
const AIM_BLOCKED_COLOR: Color = Color(1.0, 0.30, 0.28, 0.95)
const AIM_DASH: float = 7.0
const AIM_GAP: float = 5.0
const AIM_WIDTH: float = 2.0
const HOVER_LINE: Color = Color(1, 1, 1, 0.55)
const SELECTED_LINE: Color = Color(1.0, 0.90, 0.30, 0.95)
const TARGET_LINE: Color = Color(0.95, 0.35, 0.30, 0.95)
const PEEK_LINE: Color = Color(0.45, 0.95, 1.0, 0.95)
const LINE_WIDTH: float = 2.0
const PEEK_WIDTH: float = 3.0
const PEEK_HEAD: float = 7.0

var _one_ap: Array[Vector2i] = []
var _all_ap: Array[Vector2i] = []
var _hover: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _selected: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _target: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _peek_from: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _peek_to: Vector2i = BoardInteraction.OUT_OF_BOUNDS
## 瞄准虚线：从我方实际站位到目标，blocked_ranges 是「与阻挡格重合」的参数区间
var _aim_from: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _aim_to: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _aim_blocked: Array[Vector2] = []
## 剧情目标格（cell_reached 等）：红色发光圆角框线，和移动范围同一套描边
var _destination: Vector2i = BoardInteraction.OUT_OF_BOUNDS
## 主/副武器目标选择：绿色发光虚线圈出可攻击范围
var _weapon_range: Array[Vector2i] = []
## 方向型角色技能的候选地面（地形战术：正上/下/左/右 1~2 格）
var _skill_direction_cells: Array[Vector2i] = []
var _hit_chance_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _hit_chance_text: String = ""
const DEST_COLOR: Color = Color(1.0, 0.28, 0.24, 0.98)
const WEAPON_RANGE_COLOR: Color = Color(0.30, 1.0, 0.42, 0.98)
## 掩体边界：半掩体橙色虚线，全掩体橙色实线；内部统一橙色斜线阴影。
const COVER_COLOR: Color = Color(1.0, 0.58, 0.18, 0.98)
const COVER_FILL: Color = Color(1.0, 0.58, 0.18, 0.10)
const COVER_HATCH: Color = Color(1.0, 0.62, 0.24, 0.28)
var _cover_half: Array[Vector2i] = []
var _cover_full: Array[Vector2i] = []
var _cover_visible: bool = false


## 传入可达格（传 null 表示清空）。
## `origin_cell` = 单位自己站的那一格：**只用于绘制**，把它并进蓝色区域，
## 这样描边是完整的一圈、不会绕着单位抠出一个洞（用户 2026-11-21 要求）。
## 注意：这**不改变**逻辑上的行棋范围（`MoveRange` 仍然不含原地不动）。
func set_move_range(move_range: MoveRange, origin_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS) -> void:
	_one_ap = []
	_all_ap = []
	if move_range != null:
		_one_ap = move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
		_all_ap = move_range.cells_of_tier(MoveRange.Tier.ALL_AP)
	if origin_cell != BoardInteraction.OUT_OF_BOUNDS \
			and not _all_ap.has(origin_cell) and not _one_ap.has(origin_cell):
		_one_ap.append(origin_cell)
	queue_redraw()


## 绘制集合里是否包含该格（测试用：验证「本格被包进蓝框」）。
func has_range_cell(cell: Vector2i) -> bool:
	return _one_ap.has(cell) or _all_ap.has(cell)


func set_hover(cell: Vector2i) -> void:
	if _hover == cell:
		return
	_hover = cell
	queue_redraw()


## 剧情目的地：传 OUT_OF_BOUNDS 清除。只影响绘制，不改任何逻辑状态。
func set_destination(cell: Vector2i) -> void:
	if _destination == cell:
		return
	_destination = cell
	queue_redraw()


## 主/副武器目标选择范围（绿色虚线）；空数组 = 隐藏。
func set_weapon_range(cells: Array[Vector2i]) -> void:
	_weapon_range = cells.duplicate()
	queue_redraw()


func clear_weapon_range() -> void:
	if _weapon_range.is_empty():
		return
	_weapon_range.clear()
	queue_redraw()


func has_weapon_range() -> bool:
	return not _weapon_range.is_empty()


## 设置掩体边界数据；half=可通过掩体，full=不可通过掩体。
func set_cover_cells(half: Array[Vector2i], full: Array[Vector2i]) -> void:
	_cover_half = half.duplicate()
	_cover_full = full.duplicate()
	queue_redraw()


func set_cover_visible(value: bool) -> void:
	if _cover_visible == value:
		return
	_cover_visible = value
	queue_redraw()


func is_cover_visible() -> bool:
	return _cover_visible


func cover_half_cells() -> Array[Vector2i]:
	return _cover_half.duplicate()


func cover_full_cells() -> Array[Vector2i]:
	return _cover_full.duplicate()


func set_skill_direction_cells(cells: Array[Vector2i]) -> void:
	_skill_direction_cells = cells.duplicate()
	queue_redraw()


func skill_direction_cells() -> Array[Vector2i]:
	return _skill_direction_cells.duplicate()


func weapon_range_cells() -> Array[Vector2i]:
	return _weapon_range.duplicate()


## 悬停敌人时在目标格上显示绿色命中率（-1 或空串 = 隐藏）。
func set_hit_chance(cell: Vector2i, percent: int) -> void:
	_hit_chance_cell = cell
	_hit_chance_text = "%d%%" % percent if percent >= 0 else ""
	queue_redraw()


func hit_chance_text() -> String:
	return _hit_chance_text


func has_destination() -> bool:
	return _destination != BoardInteraction.OUT_OF_BOUNDS


func destination_cell() -> Vector2i:
	return _destination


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


## 探身箭头：from = 单位站位，to = 判定位置。任一越界表示不画。
func set_peek_arrow(from_cell: Vector2i, to_cell: Vector2i) -> void:
	if _peek_from == from_cell and _peek_to == to_cell:
		return
	_peek_from = from_cell
	_peek_to = to_cell
	queue_redraw()


## 瞄准虚线：from = 我方实际站位，to = 目标格；blocked 是阻挡段（0..1 参数区间）。
func set_aim_line(from_cell: Vector2i, to_cell: Vector2i, blocked: Array[Vector2]) -> void:
	if _aim_from == from_cell and _aim_to == to_cell and _aim_blocked == blocked:
		return
	_aim_from = from_cell
	_aim_to = to_cell
	_aim_blocked = blocked.duplicate()
	queue_redraw()


func has_aim_line() -> bool:
	return _aim_from != BoardInteraction.OUT_OF_BOUNDS \
		and _aim_to != BoardInteraction.OUT_OF_BOUNDS


## 阻挡段数量（测试用：能验证「红色那几段」真的算出来了）。
func aim_blocked_count() -> int:
	return _aim_blocked.size()


## 瞄准线的起点格（测试用：验证探身时从探身格出发）。
func aim_line_start() -> Vector2i:
	return _aim_from


## 瞄准线的终点格。
func aim_line_end() -> Vector2i:
	return _aim_to


## 当前是否画着探身箭头（测试与调试用）。
func has_peek_arrow() -> bool:
	return _peek_from != BoardInteraction.OUT_OF_BOUNDS \
		and _peek_to != BoardInteraction.OUT_OF_BOUNDS


## 清空全部高亮（只保留悬停）。
func clear_all() -> void:
	_one_ap = []
	_all_ap = []
	_selected = BoardInteraction.OUT_OF_BOUNDS
	_target = BoardInteraction.OUT_OF_BOUNDS
	_peek_from = BoardInteraction.OUT_OF_BOUNDS
	_peek_to = BoardInteraction.OUT_OF_BOUNDS
	_aim_from = BoardInteraction.OUT_OF_BOUNDS
	_aim_to = BoardInteraction.OUT_OF_BOUNDS
	_aim_blocked = []
	_destination = BoardInteraction.OUT_OF_BOUNDS
	_weapon_range.clear()
	_hit_chance_cell = BoardInteraction.OUT_OF_BOUNDS
	_hit_chance_text = ""
	queue_redraw()


func _draw() -> void:
	var cell_size: float = float(BoardInteraction.CELL_SIZE)
	_draw_cover(cell_size)
	# UI-12-B：按**连通区域**各画一圈圆角荧光描边（不填充、不合并轮廓）
	for group: Array in RangeOutline.components(_one_ap):
		RangeOutline.draw_region(self, group, ONE_AP_LINE, cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false)
	for group: Array in RangeOutline.components(_all_ap):
		RangeOutline.draw_region(self, group, ALL_AP_LINE, cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false)
	_draw_weapon_range(cell_size)
	_draw_skill_direction(cell_size)
	if _destination != BoardInteraction.OUT_OF_BOUNDS:
		# 与移动范围完全同一套描边参数，只换颜色：不会把相邻格子的靶子盖住
		for group: Array in RangeOutline.components([_destination]):
			RangeOutline.draw_region(self, group, DEST_COLOR, cell_size,
				OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS)
	# 悬停命中率：绿色数字画在目标格上
	if not _hit_chance_text.is_empty() and _hit_chance_cell != BoardInteraction.OUT_OF_BOUNDS:
		var font: Font = ThemeDB.fallback_font
		var center: Vector2 = BoardInteraction.cell_center(_hit_chance_cell)
		draw_string(font, center + Vector2(-18.0, -24.0), _hit_chance_text,
			HORIZONTAL_ALIGNMENT_CENTER, 36, 18, Color(0.30, 1.0, 0.42, 1.0))
	# 瞄准虚线：蓝段正常、与阻挡格重合的段变红
	if has_aim_line():
		AimLine.draw(self,
			BoardInteraction.cell_center(_aim_from),
			BoardInteraction.cell_center(_aim_to),
			_aim_blocked, AIM_OK_COLOR, AIM_BLOCKED_COLOR,
			AIM_DASH, AIM_GAP, AIM_WIDTH)
	if _hover != BoardInteraction.OUT_OF_BOUNDS:
		draw_rect(BoardInteraction.cell_rect(_hover), HOVER_LINE, false, LINE_WIDTH)

	if _target != BoardInteraction.OUT_OF_BOUNDS:
		draw_rect(BoardInteraction.cell_rect(_target), TARGET_LINE, false, LINE_WIDTH)
	if _peek_from != BoardInteraction.OUT_OF_BOUNDS and _peek_to != BoardInteraction.OUT_OF_BOUNDS:
		_draw_peek_arrow(
			BoardInteraction.cell_center(_peek_from), BoardInteraction.cell_center(_peek_to))


## 一根带箭头的粗线：从单位指向判定位置。
## 掩体边界开关：连续格子只画外边界；半掩体虚线、全掩体实线；格内斜线阴影。
func _draw_cover(cell_size: float) -> void:
	if not _cover_visible:
		return
	for cell: Vector2i in _cover_half:
		_draw_cover_hatch(cell, cell_size)
	for cell: Vector2i in _cover_full:
		_draw_cover_hatch(cell, cell_size)
	for group: Array in RangeOutline.components(_cover_half):
		RangeOutline.draw_dashed_region(self, group, COVER_COLOR, cell_size,
			2.2, 2.0, 6.0, false, 7.0)
	for group: Array in RangeOutline.components(_cover_full):
		RangeOutline.draw_region(self, group, COVER_COLOR, cell_size,
			2.2, 2.0, 6.0, false)


func _draw_cover_hatch(cell: Vector2i, cell_size: float) -> void:
	var rect: Rect2 = BoardInteraction.cell_rect(cell)
	draw_rect(rect, COVER_FILL, true)
	var inset: float = 2.0
	var left: float = rect.position.x + inset
	var top: float = rect.position.y + inset
	var right: float = rect.end.x - inset
	var bottom: float = rect.end.y - inset
	var width: float = right - left
	var height: float = bottom - top
	if width <= 0.0 or height <= 0.0:
		return
	# 两族 45° 斜线，端点都裁在格内；不调用 clip，避免影响其它高亮。
	for step: int in range(1, 6):
		var t: float = float(step) / 6.0
		draw_line(Vector2(left, top + height * t), Vector2(left + width * t, bottom),
			COVER_HATCH, 1.2)
		draw_line(Vector2(left + width * t, top), Vector2(right, top + height * (1.0 - t)),
			COVER_HATCH, 1.2)


func _draw_weapon_range(cell_size: float) -> void:
	if _weapon_range.is_empty():
		return
	for group: Array in RangeOutline.components(_weapon_range):
		RangeOutline.draw_dashed_region(self, group, WEAPON_RANGE_COLOR, cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false, 8.0)


func _draw_skill_direction(cell_size: float) -> void:
	if _skill_direction_cells.is_empty():
		return
	for group: Array in RangeOutline.components(_skill_direction_cells):
		RangeOutline.draw_region(self, group, Color(0.35, 0.92, 1.0, 0.95), cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false)


func _draw_peek_arrow(from: Vector2, to: Vector2) -> void:
	draw_line(from, to, PEEK_LINE, PEEK_WIDTH)
	var direction: Vector2 = (to - from).normalized()
	if direction == Vector2.ZERO:
		return
	var normal: Vector2 = Vector2(-direction.y, direction.x)
	var base: Vector2 = to - direction * PEEK_HEAD
	draw_colored_polygon(PackedVector2Array([
		to,
		base + normal * (PEEK_HEAD * 0.6),
		base - normal * (PEEK_HEAD * 0.6),
	]), PEEK_LINE)
