class_name AiLogMiniBoard
extends Control
## 2026-12-31：Vesna's Operation Room 全屏 AI 日志的实时小棋盘（只读）。
## 读取当前 BattleScenario/GridState + 选中的 AiDecisionLog 条目（actor_cell/path/dest/target），
## 画局部 17×11 格窗口：地形/掩体/门/道具/单位、行动者/目标/落点/路径。

const VIEW_W: int = 17
const VIEW_H: int = 11
const FONT_SIZE: int = 11

var _scenario: BattleScenario = null
var _grid: GridState = null
var _entry: Dictionary = {}
var _region: Rect2i = Rect2i(0, 0, VIEW_W, VIEW_H)
var _cell_size: float = 24.0
var _origin: Vector2 = Vector2.ZERO


func _init() -> void:
	name = "MiniBoard"
	custom_minimum_size = Vector2(420.0, 280.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(scenario: BattleScenario, grid: GridState, entry: Dictionary) -> void:
	_scenario = scenario
	_grid = grid
	_entry = entry.duplicate(true) if entry != null else {}
	_recompute_layout()
	queue_redraw()


func has_entry() -> bool:
	return not _entry.is_empty()


func region_rect() -> Rect2i:
	return _region


func focus_cell() -> Vector2i:
	var raw: Variant = _entry.get("actor_cell", Vector2i(-1, -1))
	if raw is Vector2i and (raw as Vector2i).x >= 0:
		return raw as Vector2i
	var path_raw: Variant = _entry.get("path", [])
	if path_raw is Array and not (path_raw as Array).is_empty() and (path_raw as Array)[0] is Vector2i:
		return (path_raw as Array)[0] as Vector2i
	return Vector2i(-1, -1)


func cell_center_in_control(cell: Vector2i) -> Vector2:
	return _origin + Vector2((float(cell.x - _region.position.x) + 0.5) * _cell_size,
		(float(cell.y - _region.position.y) + 0.5) * _cell_size)


func _recompute_layout() -> void:
	if _grid == null:
		_region = Rect2i(0, 0, VIEW_W, VIEW_H)
		_cell_size = 24.0
		_origin = Vector2.ZERO
		return
	var gsize: Vector2i = _grid.get_grid_size()
	var focus: Vector2i = focus_cell()
	if focus.x < 0:
		focus = Vector2i(gsize.x / 2, gsize.y / 2)
		if _scenario != null:
			for unit: UnitState in _scenario.units:
				if unit != null and unit.side == UnitState.Side.PLAYER and not unit.is_dead() and not unit.is_gone():
					if _grid.has_unit(unit.unit_id):
						focus = _grid.get_cell_of(unit.unit_id)
						break
	var view_w: int = mini(VIEW_W, maxi(1, gsize.x))
	var view_h: int = mini(VIEW_H, maxi(1, gsize.y))
	var rx: int = clampi(focus.x - view_w / 2, 0, maxi(0, gsize.x - view_w))
	var ry: int = clampi(focus.y - view_h / 2, 0, maxi(0, gsize.y - view_h))
	_region = Rect2i(rx, ry, view_w, view_h)
	var avail: Vector2 = size
	if avail.x <= 1.0 or avail.y <= 1.0:
		avail = custom_minimum_size
	var pad: float = 8.0
	_cell_size = maxf(4.0, minf((avail.x - pad * 2.0) / float(view_w), (avail.y - pad * 2.0) / float(view_h)))
	_origin = Vector2((avail.x - _cell_size * float(view_w)) * 0.5,
		(avail.y - _cell_size * float(view_h)) * 0.5)


func _resized() -> void:
	_recompute_layout()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_resized()


func _kind_color(kind: int) -> Color:
	match kind:
		CellKind.Type.PASSABLE_COVER: return Color(0.43, 0.31, 0.18, 1.0)
		CellKind.Type.IMPASSABLE_COVER: return Color(0.24, 0.31, 0.40, 1.0)
		CellKind.Type.BLOCKER: return Color(0.12, 0.12, 0.15, 1.0)
		CellKind.Type.DEEP_WATER: return Color(0.08, 0.20, 0.32, 1.0)
		_: return Color(0.16, 0.18, 0.21, 1.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.020, 0.024, 0.030, 0.88), true)
	if _grid == null:
		draw_string(ThemeDB.fallback_font, Vector2(16, 28), "棋盘数据不可用", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(0.80, 0.68, 0.42))
		return
	_recompute_layout()
	var door_set: Dictionary = {}
	for cell: Vector2i in _grid.door_cells():
		door_set[cell] = _grid.is_door_open(cell)
	for y: int in range(_region.position.y, _region.end.y):
		for x: int in range(_region.position.x, _region.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var pos: Vector2 = _origin + Vector2((x - _region.position.x) * _cell_size, (y - _region.position.y) * _cell_size)
			var rect: Rect2 = Rect2(pos, Vector2(_cell_size, _cell_size))
			var kind: int = _grid.get_cell_kind(cell)
			draw_rect(rect.grow(-0.5), _kind_color(kind), true)
			draw_rect(rect, Color(0.50, 0.56, 0.62, 0.20), false, 1.0)
			if door_set.has(cell):
				var closed: bool = not bool(door_set[cell])
				draw_rect(rect.grow(-2.0), Color(0.96, 0.72, 0.28, 0.90) if closed else Color(0.45, 0.78, 0.58, 0.85), false, 2.0)
			if _grid.is_prop(cell):
				draw_circle(rect.get_center(), maxf(1.5, _cell_size * 0.10), Color(0.62, 0.48, 0.86, 0.85))
	# 路径 / 落点 / 目标
	var path_cells: Array[Vector2i] = []
	var raw_actor: Variant = _entry.get("actor_cell", Vector2i(-1, -1))
	if raw_actor is Vector2i and (raw_actor as Vector2i).x >= 0:
		path_cells.append(raw_actor as Vector2i)
	var raw_path: Variant = _entry.get("path", [])
	if raw_path is Array:
		for raw_c: Variant in (raw_path as Array):
			if raw_c is Vector2i and (raw_c as Vector2i).x >= 0 and not path_cells.has(raw_c as Vector2i):
				path_cells.append(raw_c as Vector2i)
	var dest_raw: Variant = _entry.get("dest_cell", Vector2i(-1, -1))
	var dest: Vector2i = dest_raw as Vector2i if dest_raw is Vector2i else Vector2i(-1, -1)
	if dest.x >= 0 and not path_cells.has(dest):
		path_cells.append(dest)
	if path_cells.size() >= 2:
		var pts: PackedVector2Array = PackedVector2Array()
		for c: Vector2i in path_cells:
			pts.append(cell_center_in_control(c))
		draw_polyline(pts, Color(0.98, 0.83, 0.30, 0.90), 3.0, true)
	# 单位（实时位置）
	if _scenario != null:
		for unit: UnitState in _scenario.units:
			if unit == null or unit.is_dead() or unit.is_gone():
				continue
			if not _grid.has_unit(unit.unit_id):
				continue
			var c: Vector2i = _grid.get_cell_of(unit.unit_id)
			if not _region.has_point(c):
				continue
			var center: Vector2 = cell_center_in_control(c)
			var radius: float = maxf(4.0, _cell_size * 0.33)
			var col: Color = Color(0.84, 0.27, 0.24, 1.0) if unit.side == UnitState.Side.ENEMY else Color(0.28, 0.63, 0.94, 1.0)
			if unit.is_on_overwatch():
				draw_arc(center, radius + 3.0, 0.0, TAU, 20, Color(0.62, 0.90, 1.0, 0.85), 1.6, true)
			draw_circle(center, radius, col)
			draw_arc(center, radius, 0.0, TAU, 20, Color(0.03, 0.03, 0.04, 0.95), 1.4, true)
			draw_string(ThemeDB.fallback_font, center + Vector2(-radius * 0.9, radius * 0.35),
				"u%d" % unit.unit_id, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1, 1, 1, 0.96))
	# 行动者 / 目标 / 落点标记
	var actor_cell: Vector2i = focus_cell()
	if actor_cell.x >= 0 and _region.has_point(actor_cell):
		draw_arc(cell_center_in_control(actor_cell), maxf(6.0, _cell_size * 0.44), 0.0, TAU, 28,
			Color(0.98, 0.83, 0.30, 0.98), 2.4, true)
	var target_id: int = int(_entry.get("target_unit_id", -1))
	if target_id >= 0 and _scenario != null and _grid.has_unit(target_id):
		var tc: Vector2i = _grid.get_cell_of(target_id)
		if _region.has_point(tc):
			draw_arc(cell_center_in_control(tc), maxf(7.0, _cell_size * 0.48), 0.0, TAU, 28,
				Color(1.0, 0.42, 0.36, 0.98), 2.4, true)
	if dest.x >= 0 and dest != actor_cell and _region.has_point(dest):
		var dc: Vector2 = cell_center_in_control(dest)
		var r: float = maxf(4.0, _cell_size * 0.26)
		draw_polyline(PackedVector2Array([dc + Vector2(0, -r), dc + Vector2(r, 0), dc + Vector2(0, r), dc + Vector2(-r, 0), dc + Vector2(0, -r)]),
			Color(0.45, 0.95, 0.55, 0.98), 2.2, true)
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(10.0, size.y - 10.0), "金圈=本次行动者  红圈=目标  绿菱=落点  金线=路径（局部 %d×%d 格）" % [_region.size.x, _region.size.y],
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 20.0, 10, Color(0.78, 0.82, 0.86, 0.85))
