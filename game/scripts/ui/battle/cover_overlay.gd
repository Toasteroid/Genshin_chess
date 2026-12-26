class_name BattleCoverOverlay
extends Node2D
## 掩体边界专用静态绘制层：只在开关/数据变化时重绘，不参与鼠标悬停刷新。
## 半掩体橙色虚线、全掩体橙色实线、内部斜线阴影；全部合并成 3 次 draw_multiline。

const StyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")

var _half: Array[Vector2i] = []
var _full: Array[Vector2i] = []
var _enabled: bool = false


func set_cells(half: Array[Vector2i], full: Array[Vector2i]) -> void:
	_half = half.duplicate()
	_full = full.duplicate()
	if _enabled:
		queue_redraw()


func set_enabled(value: bool) -> void:
	if _enabled == value:
		return
	_enabled = value
	queue_redraw()


func is_enabled() -> bool:
	return _enabled


func half_cells() -> Array[Vector2i]:
	return _half.duplicate()


func full_cells() -> Array[Vector2i]:
	return _full.duplicate()


func _draw() -> void:
	if not _enabled:
		return
	# 2026-12-27 第 11 阶段「苍星霜轨」：色板/线宽/虚线读 TacticalOverlayStyle；三层线（辉光→主色→霜芯）
	# 仍合并成少量 draw_multiline（性能优先，不逐段贴图）。
	var accent: Color = StyleClass.COVER_ACCENT
	var border_w: float = StyleClass.COVER_BORDER_WIDTH
	var core_w: float = maxf(0.6, border_w * StyleClass.CORE_WIDTH_SCALE)
	# 1) 内部斜线：所有格子合并成一次画线。
	var hatch: PackedVector2Array = PackedVector2Array()
	_append_hatch(hatch, _half)
	_append_hatch(hatch, _full)
	if not hatch.is_empty():
		draw_multiline(hatch, StyleClass.COVER_HATCH_COLOR, StyleClass.COVER_HATCH_WIDTH)
	# 2) 半掩体：连续格只保留外边界，按虚线合并画线（三层）。
	var dashed: PackedVector2Array = PackedVector2Array()
	_append_dashed_boundary(dashed, _half)
	if not dashed.is_empty():
		draw_multiline(dashed, StyleClass.with_alpha(accent, StyleClass.GLOW_ALPHA_WIDE), border_w * StyleClass.GLOW_WIDTH_WIDE)
		draw_multiline(dashed, StyleClass.with_alpha(accent, StyleClass.GLOW_ALPHA_NEAR), border_w * StyleClass.GLOW_WIDTH_NEAR)
		draw_multiline(dashed, accent, border_w)
		draw_multiline(dashed, StyleClass.FROST_CORE, core_w)
	# 3) 全掩体：连续格只保留外边界，实线合并画线（三层）。
	var solid: PackedVector2Array = PackedVector2Array()
	_append_boundary(solid, _full)
	if not solid.is_empty():
		draw_multiline(solid, StyleClass.with_alpha(accent, StyleClass.GLOW_ALPHA_WIDE), border_w * StyleClass.GLOW_WIDTH_WIDE)
		draw_multiline(solid, StyleClass.with_alpha(accent, StyleClass.GLOW_ALPHA_NEAR), border_w * StyleClass.GLOW_WIDTH_NEAR)
		draw_multiline(solid, accent, border_w)
		draw_multiline(solid, StyleClass.FROST_CORE, core_w)


func _append_hatch(out: PackedVector2Array, cells: Array[Vector2i]) -> void:
	for cell: Vector2i in cells:
		var rect: Rect2 = BoardInteraction.cell_rect(cell)
		var inset: float = 2.0
		var left: float = rect.position.x + inset
		var top: float = rect.position.y + inset
		var right: float = rect.end.x - inset
		var bottom: float = rect.end.y - inset
		var width: float = right - left
		var height: float = bottom - top
		if width <= 0.0 or height <= 0.0:
			continue
		for step: int in range(1, 6):
			var t: float = float(step) / 6.0
			out.append(Vector2(left, top + height * t))
			out.append(Vector2(left + width * t, bottom))
			out.append(Vector2(left + width * t, top))
			out.append(Vector2(right, top + height * (1.0 - t)))


func _append_boundary(out: PackedVector2Array, cells: Array[Vector2i]) -> void:
	var inside: Dictionary = {}
	for cell: Vector2i in cells:
		inside[cell] = true
	for cell: Vector2i in cells:
		var rect: Rect2 = BoardInteraction.cell_rect(cell)
		var tl: Vector2 = rect.position
		var tr: Vector2 = Vector2(rect.end.x, rect.position.y)
		var br: Vector2 = rect.end
		var bl: Vector2 = Vector2(rect.position.x, rect.end.y)
		if not inside.has(cell + Vector2i(0, -1)):
			out.append(tl); out.append(tr)
		if not inside.has(cell + Vector2i(1, 0)):
			out.append(tr); out.append(br)
		if not inside.has(cell + Vector2i(0, 1)):
			out.append(br); out.append(bl)
		if not inside.has(cell + Vector2i(-1, 0)):
			out.append(bl); out.append(tl)


func _append_dashed_boundary(out: PackedVector2Array, cells: Array[Vector2i]) -> void:
	var solid: PackedVector2Array = PackedVector2Array()
	_append_boundary(solid, cells)
	var i: int = 0
	while i + 1 < solid.size():
		var a: Vector2 = solid[i]
		var b: Vector2 = solid[i + 1]
		var delta: Vector2 = b - a
		var length: float = delta.length()
		if length <= 0.001:
			i += 2
			continue
		var dir: Vector2 = delta / length
		var t: float = 0.0
		while t < length:
			var end_t: float = minf(t + StyleClass.COVER_DASH, length)
			out.append(a + dir * t)
			out.append(a + dir * end_t)
			t += StyleClass.COVER_DASH + StyleClass.COVER_GAP
		i += 2
