class_name BattleBoardView
extends Node2D

const CoverOverlayClass = preload("res://scripts/ui/battle/cover_overlay.gd")
const TacticalOverlayStyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
const TacticalOverlayPainterClass = preload("res://scripts/ui/battle/tactical_overlay_painter.gd")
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

## 2026-12-27 第 11 阶段「苍星霜轨」：颜色 / 线宽 / 虚线节奏 / 装饰贴图统一在 tactical_overlay_style.gd；
## 本文件只保留纯画布状态与绘制分派（几何语义 / 判定等价零改动）。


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
## 撤退区域（演出用）：红色发光框线，把区域外边界圈出来
var _exit_region: Array[Vector2i] = []
## 刷怪区提示（用户 2026-12-30，bug 6）：待刷的 region_entered 波次触发带（每条带一组格子）——
## 进入前画淡色虚线边框，踩进去刷出该波后由场景把这一带从列表里去掉。只影响绘制，纯只读。
var _spawn_regions: Array = []


func set_spawn_regions(regions: Array) -> void:
	_spawn_regions = regions.duplicate()
	queue_redraw()


func spawn_region_count() -> int:
	return _spawn_regions.size()


func spawn_region_cells(index: int = 0) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if index < 0 or index >= _spawn_regions.size():
		return out
	for raw: Variant in (_spawn_regions[index] as Array):
		if raw is Vector2i:
			out.append(raw as Vector2i)
	return out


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
## 技能候选格（绿虚线）：枭首的敌人尸体格、抱起的倒地友方格 —— 同一份渲染。
var _corpse_cells: Array[Vector2i] = []
var _hit_chance_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
var _hit_chance_text: String = ""
var _hit_chance_actual: int = -1
var _hit_chance_no_cover: int = -1
## 命中率必须画在单位层之上（不能和棋盘一起被小人/血条盖住）。
## 2026-12-31：改用 RichTextLabel 以在同一块切角玻璃牌里渲染双色 78%(98%)。
var _hit_label: RichTextLabel = null
## 语义色 / 线宽 / 贴图统一在 TacticalOverlayStyle（第 11 阶段·苍星霜轨）。
## 掩体边界是独立静态层：只在开关/数据变化时重绘，不跟悬停重绘。
var _cover_overlay: Node2D = null


func _ready() -> void:
	# 首帧绘制前预热 overlay 贴图（缺图也会在此时记录回退，不影响绘制）
	TacticalOverlayStyleClass.prewarm()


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


## 技能候选格（绿虚线）：由表现层按当前技能算出（枭首 = 尸体格 / 抱起 = 倒地友方格）
func set_skill_candidate_cells(cells: Array[Vector2i]) -> void:
	_corpse_cells = cells.duplicate()
	queue_redraw()


func skill_candidate_cells() -> Array[Vector2i]:
	return _corpse_cells.duplicate()


## 兼容旧名（技能候选格以前只服务枭首）：新代码请用 skill_candidate_cells
func corpse_cells() -> Array[Vector2i]:
	return skill_candidate_cells()


func weapon_range_cells() -> Array[Vector2i]:
	return _weapon_range.duplicate()


## 悬停敌人时在目标格上显示命中率（-1 = 隐藏）。
## percent_without_cover >= 0 且与 percent 不同时显示双色 78%(98%)：实际命中率绿色，括号与无掩体命中率黄色。
func set_hit_chance(cell: Vector2i, percent: int, percent_without_cover: int = -1) -> void:
	_hit_chance_cell = cell
	_hit_chance_actual = percent
	_hit_chance_no_cover = percent_without_cover
	_hit_chance_text = ""
	if percent >= 0:
		_hit_chance_text = "%d%%" % percent
		if percent_without_cover >= 0 and percent_without_cover != percent:
			_hit_chance_text = "%d%%(%d%%)" % [percent, percent_without_cover]
	_ensure_hit_label()
	if _hit_label != null:
		var show: bool = percent >= 0 and _hit_chance_cell != BoardInteraction.OUT_OF_BOUNDS
		_hit_label.visible = show
		_hit_label.text = TacticalOverlayPainterClass.hit_chance_bbcode(percent, percent_without_cover) if show else ""
		if show:
			_resize_hit_label()
			_sync_hit_label()
	queue_redraw()


func _ensure_hit_label() -> void:
	if _hit_label != null:
		return
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HitChanceLayer"
	layer.layer = 5
	add_child(layer)
	_hit_label = RichTextLabel.new()
	_hit_label.name = "HitChance"
	_hit_label.bbcode_enabled = true
	_hit_label.fit_content = true
	_hit_label.scroll_active = false
	_hit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hit_label.size = Vector2(68, 28)
	TacticalOverlayPainterClass.apply_hit_rich_label_style(_hit_label)
	layer.add_child(_hit_label)


func _resize_hit_label() -> void:
	if _hit_label == null:
		return
	var font: Font = _hit_label.get_theme_font("normal_font")
	if font == null:
		font = ThemeDB.fallback_font
	var width: float = 68.0
	if font != null:
		width = maxf(68.0, font.get_string_size(_hit_chance_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			TacticalOverlayStyleClass.HIT_FONT_SIZE).x + 26.0)
	_hit_label.size = Vector2(width, 28.0)


func _sync_hit_label() -> void:
	if _hit_label == null or _hit_chance_cell == BoardInteraction.OUT_OF_BOUNDS:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var center: Vector2 = vp.get_canvas_transform() * BoardInteraction.cell_center(_hit_chance_cell)
	# 目标小人 + 血条/血量数字都在格心上方；命中率再抬高一层，避免被身体挡住。
	_hit_label.position = Vector2(center.x - _hit_label.size.x * 0.5, center.y - 90.0)


func _process(_delta: float) -> void:
	if _hit_label != null and _hit_label.visible:
		_sync_hit_label()


func hit_chance_text() -> String:
	return _hit_chance_text


func hit_chance_actual_percent() -> int:
	return _hit_chance_actual


func hit_chance_without_cover_percent() -> int:
	return _hit_chance_no_cover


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
	_hit_chance_actual = -1
	_hit_chance_no_cover = -1
	if _hit_label != null:
		_hit_label.visible = false
		_hit_label.text = ""
	queue_redraw()


func _draw() -> void:
	var cell_size: float = float(BoardInteraction.CELL_SIZE)
	# 2026-12-27 第 11 阶段「苍星霜轨」：几何语义完全不变，只换画法（三层线 + 角饰/星屑；缺图回退矢量）。
	var base_opts: Dictionary = {
		"inset": TacticalOverlayStyleClass.OUTLINE_INSET,
		"radius": TacticalOverlayStyleClass.OUTLINE_RADIUS,
		"width": TacticalOverlayStyleClass.OUTLINE_WIDTH,
		"include_holes": false,
	}
	for group: Array in RangeOutline.components(_one_ap):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.ONE_AP_ACCENT, cell_size, base_opts)
	for group: Array in RangeOutline.components(_all_ap):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.ALL_AP_ACCENT, cell_size, base_opts)
	_draw_exit_region(cell_size, base_opts)
	_draw_spawn_regions(cell_size, base_opts)
	_draw_weapon_range(cell_size, base_opts)
	_draw_skill_direction(cell_size, base_opts)
	_draw_corpse_cells(cell_size, base_opts)
	if _destination != BoardInteraction.OUT_OF_BOUNDS:
		var dest_opts: Dictionary = base_opts.duplicate()
		dest_opts["sparkles"] = false
		for group: Array in RangeOutline.components([_destination]):
			TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.DANGER_ACCENT, cell_size, dest_opts)
	if has_aim_line():
		TacticalOverlayPainterClass.draw_aim_line(self,
			BoardInteraction.cell_center(_aim_from),
			BoardInteraction.cell_center(_aim_to),
			_aim_blocked,
			TacticalOverlayStyleClass.AIM_OK_ACCENT,
			TacticalOverlayStyleClass.AIM_BLOCKED_ACCENT)
	if _hover != BoardInteraction.OUT_OF_BOUNDS:
		TacticalOverlayPainterClass.draw_cell_frame(self, BoardInteraction.cell_rect(_hover),
			TacticalOverlayStyleClass.HOVER_ACCENT, TacticalOverlayStyleClass.LINE_WIDTH)
	if _target != BoardInteraction.OUT_OF_BOUNDS:
		TacticalOverlayPainterClass.draw_cell_frame(self, BoardInteraction.cell_rect(_target),
			TacticalOverlayStyleClass.TARGET_ACCENT, TacticalOverlayStyleClass.LINE_WIDTH)
	if _peek_from != BoardInteraction.OUT_OF_BOUNDS and _peek_to != BoardInteraction.OUT_OF_BOUNDS:
		_draw_peek_arrow(
			BoardInteraction.cell_center(_peek_from), BoardInteraction.cell_center(_peek_to))


## 撤退区域：绯晶红三层线（和移动范围同一套圆角几何，宽 ×1.6）。
func _draw_exit_region(cell_size: float, base_opts: Dictionary) -> void:
	if _exit_region.is_empty():
		return
	var opts: Dictionary = base_opts.duplicate()
	opts["width"] = float(base_opts.get("width", TacticalOverlayStyleClass.OUTLINE_WIDTH)) * TacticalOverlayStyleClass.EXIT_WIDTH_MULT
	opts["sparkles"] = false
	for group: Array in RangeOutline.components(_exit_region):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.DANGER_ACCENT, cell_size, opts)


## 刷怪区（待刷波次的触发带）：淡色虚线边框（比武器射程更淡，仅作「往这走会刷怪」的提示）。
func _draw_spawn_regions(cell_size: float, base_opts: Dictionary) -> void:
	if _spawn_regions.is_empty():
		return
	var opts: Dictionary = base_opts.duplicate()
	opts["dashed"] = true
	opts["dash"] = TacticalOverlayStyleClass.WEAPON_DASH
	opts["sparkles"] = false
	opts["ornaments"] = false
	var accent: Color = TacticalOverlayStyleClass.ONE_AP_ACCENT
	accent.a *= 0.55
	for raw_cells: Variant in _spawn_regions:
		var cells: Array[Vector2i] = []
		for raw_cell: Variant in (raw_cells as Array):
			if raw_cell is Vector2i:
				cells.append(raw_cell as Vector2i)
		if cells.is_empty():
			continue
		for group: Array in RangeOutline.components(cells):
			TacticalOverlayPainterClass.draw_range(self, group, accent, cell_size, opts)


## 武器射程：翠星绿虚轨（三层虚线 + 角饰）。
func _draw_weapon_range(cell_size: float, base_opts: Dictionary) -> void:
	if _weapon_range.is_empty():
		return
	var opts: Dictionary = base_opts.duplicate()
	opts["dashed"] = true
	opts["dash"] = TacticalOverlayStyleClass.WEAPON_DASH
	opts["sparkles"] = false
	opts["ornaments"] = false
	for group: Array in RangeOutline.components(_weapon_range):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.WEAPON_RANGE_ACCENT, cell_size, opts)


func _draw_skill_direction(cell_size: float, base_opts: Dictionary) -> void:
	if _skill_direction_cells.is_empty():
		return
	var opts: Dictionary = base_opts.duplicate()
	opts["sparkles"] = false
	for group: Array in RangeOutline.components(_skill_direction_cells):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.SKILL_DIRECTION_ACCENT, cell_size, opts)


## 技能候选格（枭首尸体 / 抱起倒地友方）：极光青绿虚轨（更亮、更密）。
func _draw_corpse_cells(cell_size: float, base_opts: Dictionary) -> void:
	if _corpse_cells.is_empty():
		return
	var opts: Dictionary = base_opts.duplicate()
	opts["dashed"] = true
	opts["dash"] = TacticalOverlayStyleClass.CANDIDATE_DASH
	opts["width"] = float(base_opts.get("width", TacticalOverlayStyleClass.OUTLINE_WIDTH)) * TacticalOverlayStyleClass.CANDIDATE_WIDTH_MULT
	opts["sparkles"] = false
	opts["ornaments"] = false
	for group: Array in RangeOutline.components(_corpse_cells):
		TacticalOverlayPainterClass.draw_range(self, group, TacticalOverlayStyleClass.SKILL_CANDIDATE_ACCENT, cell_size, opts)


func _draw_peek_arrow(from: Vector2, to: Vector2) -> void:
	TacticalOverlayPainterClass.draw_peek_arrow(self, from, to, TacticalOverlayStyleClass.PEEK_ACCENT)
