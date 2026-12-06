class_name BattleBoardView
extends Node2D

const CoverOverlayClass = preload("res://scripts/ui/battle/cover_overlay.gd")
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
## 撤退区域：红色发光框线（演出指引）
const EXIT_REGION_COLOR: Color = Color(1.0, 0.28, 0.24, 0.98)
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
## 敌人意图的绘制层（独立画布，见 IntentOverlay）
var _intent_overlay: IntentOverlay = null
## 撤退区域（演出用）：红色发光框线，把区域外边界圈出来
var _exit_region: Array[Vector2i] = []


## 撤退区域：传空数组 = 隐藏。只影响绘制。
func set_exit_region(cells: Array[Vector2i]) -> void:
	_exit_region = cells.duplicate()
	queue_redraw()


func clear_exit_region() -> void:
	if _exit_region.is_empty():
		return
	_exit_region.clear()
	queue_redraw()


func exit_region_cells() -> Array[Vector2i]:
	return _exit_region.duplicate()


## 主/副武器目标选择：绿色发光虚线圈出可攻击范围
var _weapon_range: Array[Vector2i] = []
## 方向型角色技能的候选地面（地形战术：正上/下/左/右 1~2 格）
var _skill_direction_cells: Array[Vector2i] = []
## 枭首候选尸体格（选技能时高亮）
var _corpse_cells: Array[Vector2i] = []
var _hit_chance_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _hit_chance_text: String = ""
## 命中率必须画在单位层之上（不能和棋盘一起被小人/血条盖住）。
var _hit_label: Label = null
const DEST_COLOR: Color = Color(1.0, 0.28, 0.24, 0.98)
const WEAPON_RANGE_COLOR: Color = Color(0.30, 1.0, 0.42, 0.98)
## 枭首候选格（敌人尸体）：绿色虚线，和武器射程区分开（更亮、更密）
const CORPSE_CELLS_COLOR: Color = Color(0.36, 1.0, 0.58, 0.98)
## 掩体边界是独立静态层：只在开关/数据变化时重绘，不跟悬停重绘。
var _cover_overlay: Node2D = null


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


## 敌人意图画布（Into the Breach 式，独立子节点）。场景直接对它推数据：
##   board_view.intents().set_intent(unit_id, steps) / clear_intent(unit_id)
## step = {unit_id, ap_index, kind, label, from_cell, path, target_cell, fire}。
func intents() -> IntentOverlay:
	if _intent_overlay == null or not is_instance_valid(_intent_overlay):
		_intent_overlay = IntentOverlay.new()
		_intent_overlay.name = "IntentOverlay"
		add_child(_intent_overlay)
	return _intent_overlay

## 设置掩体边界数据；half=可通过掩体，full=不可通过掩体。
func set_cover_cells(half: Array[Vector2i], full: Array[Vector2i]) -> void:
	_ensure_cover_overlay()
	_cover_overlay.set_cells(half, full)


func set_cover_visible(value: bool) -> void:
	_ensure_cover_overlay()
	_cover_overlay.set_enabled(value)


func is_cover_visible() -> bool:
	return _cover_overlay != null and _cover_overlay.is_enabled()


func cover_half_cells() -> Array[Vector2i]:
	return _cover_overlay.half_cells() if _cover_overlay != null else []


func cover_full_cells() -> Array[Vector2i]:
	return _cover_overlay.full_cells() if _cover_overlay != null else []


func _ensure_cover_overlay() -> void:
	if _cover_overlay != null:
		return
	_cover_overlay = CoverOverlayClass.new()
	_cover_overlay.name = "CoverOverlay"
	add_child(_cover_overlay)


func set_skill_direction_cells(cells: Array[Vector2i]) -> void:
	_skill_direction_cells = cells.duplicate()
	queue_redraw()


func skill_direction_cells() -> Array[Vector2i]:
	return _skill_direction_cells.duplicate()


## 枭首候选尸体格（绿虚线）
func set_corpse_cells(cells: Array[Vector2i]) -> void:
	_corpse_cells = cells.duplicate()
	queue_redraw()


func corpse_cells() -> Array[Vector2i]:
	return _corpse_cells.duplicate()


func weapon_range_cells() -> Array[Vector2i]:
	return _weapon_range.duplicate()


## 悬停敌人时在目标格上显示绿色命中率（-1 或空串 = 隐藏）。
func set_hit_chance(cell: Vector2i, percent: int) -> void:
	_hit_chance_cell = cell
	_hit_chance_text = "%d%%" % percent if percent >= 0 else ""
	_ensure_hit_label()
	if _hit_label != null:
		_hit_label.text = _hit_chance_text
		_hit_label.visible = not _hit_chance_text.is_empty() 			and _hit_chance_cell != BoardInteraction.OUT_OF_BOUNDS
		_sync_hit_label()
	queue_redraw()


func _ensure_hit_label() -> void:
	if _hit_label != null:
		return
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HitChanceLayer"
	layer.layer = 5
	add_child(layer)
	_hit_label = Label.new()
	_hit_label.name = "HitChance"
	_hit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_label.size = Vector2(64, 26)
	_hit_label.add_theme_font_size_override("font_size", 18)
	_hit_label.add_theme_color_override("font_color", Color(0.30, 1.0, 0.42, 1.0))
	_hit_label.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.06, 1.0))
	_hit_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_hit_label)


func _sync_hit_label() -> void:
	if _hit_label == null or _hit_chance_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	var center: Vector2 = get_viewport().get_canvas_transform() * BoardInteraction.cell_center(_hit_chance_cell)
	# 目标小人 + 血条/血量数字都在格心上方；命中率再抬高一层，避免被身体挡住。
	_hit_label.position = center + Vector2(-32.0, -88.0)


func _process(_delta: float) -> void:
	if _hit_label != null and _hit_label.visible:
		_sync_hit_label()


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
	# UI-12-B：按**连通区域**各画一圈圆角荧光描边（不填充、不合并轮廓）
	for group: Array in RangeOutline.components(_one_ap):
		RangeOutline.draw_region(self, group, ONE_AP_LINE, cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false)
	for group: Array in RangeOutline.components(_all_ap):
		RangeOutline.draw_region(self, group, ALL_AP_LINE, cell_size,
			OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS, false)
	_draw_exit_region(cell_size)
	_draw_weapon_range(cell_size)
	_draw_skill_direction(cell_size)
	_draw_corpse_cells(cell_size)
	if _destination != BoardInteraction.OUT_OF_BOUNDS:
		# 与移动范围完全同一套描边参数，只换颜色：不会把相邻格子的靶子盖住
		for group: Array in RangeOutline.components([_destination]):
			RangeOutline.draw_region(self, group, DEST_COLOR, cell_size,
				OUTLINE_WIDTH, OUTLINE_INSET, OUTLINE_RADIUS)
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



## 撤退区域：红色发光框线（和移动范围同一套圆角几何，只换颜色）
func _draw_exit_region(cell_size: float) -> void:
	if _exit_region.is_empty():
		return
	for group: Array in RangeOutline.components(_exit_region):
		RangeOutline.draw_region(self, group, EXIT_REGION_COLOR, cell_size,
			OUTLINE_WIDTH * 1.6, OUTLINE_INSET, OUTLINE_RADIUS)


## 绿色武器射程：与移动范围同一套圆角几何，但描边改为虚线。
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


## 枭首候选尸体格：绿色虚线区域（与武器射程的绿虚线同款，但更亮）
func _draw_corpse_cells(cell_size: float) -> void:
	if _corpse_cells.is_empty():
		return
	for group: Array in RangeOutline.components(_corpse_cells):
		RangeOutline.draw_dashed_region(self, group, CORPSE_CELLS_COLOR, cell_size,
			OUTLINE_WIDTH * 1.2, OUTLINE_INSET, OUTLINE_RADIUS, false, 6.0)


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
