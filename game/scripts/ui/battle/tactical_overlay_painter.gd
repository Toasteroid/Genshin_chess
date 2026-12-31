extends RefCounted
## 战术高亮层纯绘制工具（无状态、无逻辑、不读棋盘/规则）。
## 所有颜色/线宽/节奏/贴图来自 tactical_overlay_style.gd；贴图为 null 时一律回退矢量绘制（替换 UI 不影响战斗）。
## 几何全部复用 RangeOutline / AimLine 的纯几何函数（本次零改动）。

const StyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
const RangeOutlineClass = preload("res://scripts/ui/battle/range_outline.gd")
const AimLineClass = preload("res://scripts/ui/battle/aim_line.gd")
const EPS: float = 0.0001


static func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


static func _lighten(color: Color, amount: float) -> Color:
	return Color(
		lerpf(color.r, 1.0, amount), lerpf(color.g, 1.0, amount),
		lerpf(color.b, 1.0, amount), color.a)


## 范围描边：三层线（外辉光 ×2 → 主彩线 → 霜白内芯）+ 凸角星饰 + 稀疏星屑；虚线用于射程/候选格。
static func draw_range(canvas: CanvasItem, component: Array[Vector2i], accent: Color, cell_size: float, opts: Dictionary = {}) -> void:
	if canvas == null or component.is_empty():
		return
	var width: float = float(opts.get("width", StyleClass.OUTLINE_WIDTH))
	var inset: float = float(opts.get("inset", StyleClass.OUTLINE_INSET))
	var radius: float = float(opts.get("radius", StyleClass.OUTLINE_RADIUS))
	var dashed: bool = bool(opts.get("dashed", false))
	var dash: float = float(opts.get("dash", StyleClass.WEAPON_DASH))
	var include_holes: bool = bool(opts.get("include_holes", false))
	var ornaments: bool = bool(opts.get("ornaments", true))
	var sparkles: bool = bool(opts.get("sparkles", true))
	var loops: Array = RangeOutlineClass.boundary_loops(component)
	if not include_holes:
		loops = [RangeOutlineClass.outer_loop(loops)]
	for loop_variant: Variant in loops:
		var loop: Array = RangeOutlineClass.simplify(loop_variant as Array)
		if loop.size() < 3:
			continue
		var points: Array[Vector2] = RangeOutlineClass.inset_loop(loop, cell_size, inset)
		if points.size() < 3:
			continue
		var core_width: float = maxf(0.6, width * StyleClass.CORE_WIDTH_SCALE)
		if dashed:
			RangeOutlineClass._dashed_rounded_loop(canvas, points, radius,
				_with_alpha(accent, StyleClass.GLOW_ALPHA_WIDE), width * StyleClass.GLOW_WIDTH_WIDE, dash)
			RangeOutlineClass._dashed_rounded_loop(canvas, points, radius,
				_with_alpha(accent, StyleClass.GLOW_ALPHA_NEAR), width * StyleClass.GLOW_WIDTH_NEAR, dash)
			RangeOutlineClass._dashed_rounded_loop(canvas, points, radius, accent, width, dash)
			RangeOutlineClass._dashed_rounded_loop(canvas, points, radius, StyleClass.FROST_CORE, core_width, dash)
		else:
			RangeOutlineClass.stroke_loop(canvas, points, radius,
				_with_alpha(accent, StyleClass.GLOW_ALPHA_WIDE), width * StyleClass.GLOW_WIDTH_WIDE)
			RangeOutlineClass.stroke_loop(canvas, points, radius,
				_with_alpha(accent, StyleClass.GLOW_ALPHA_NEAR), width * StyleClass.GLOW_WIDTH_NEAR)
			RangeOutlineClass.stroke_loop(canvas, points, radius, accent, width)
			RangeOutlineClass.stroke_loop(canvas, points, radius, StyleClass.FROST_CORE, core_width)
		if ornaments:
			_draw_corner_stars(canvas, points, radius, accent,
				float(opts.get("ornament_size", StyleClass.CORNER_STAR_SIZE)))
		if sparkles:
			_draw_edge_sparkles(canvas, points, accent)


static func _draw_corner_stars(canvas: CanvasItem, points: Array[Vector2], radius: float, accent: Color, size: float) -> void:
	var tex: Texture2D = StyleClass.overlay_texture(StyleClass.CORNER_STAR_KEY)
	if tex == null or size <= 0.0:
		return
	var count: int = points.size()
	var drawn: int = 0
	for index: int in count:
		if drawn >= StyleClass.ORNAMENT_MAX_PER_REGION:
			break
		var previous: Vector2 = points[(index - 1 + count) % count]
		var current: Vector2 = points[index]
		var next: Vector2 = points[(index + 1) % count]
		var incoming: Vector2 = (current - previous).normalized()
		var outgoing: Vector2 = (next - current).normalized()
		if incoming.x * outgoing.y - incoming.y * outgoing.x <= EPS:
			continue
		var inward: Vector2 = RangeOutlineClass._inward_normal(previous, current) + RangeOutlineClass._inward_normal(current, next)
		if inward.length_squared() <= EPS:
			continue
		var center: Vector2 = current + inward.normalized() * minf(radius * 0.6, 5.0)
		var half: float = size * 0.5
		canvas.draw_texture_rect(tex, Rect2(center - Vector2(half, half), Vector2(size, size)), false,
			_with_alpha(_lighten(accent, 0.28), StyleClass.ORNAMENT_ALPHA))
		drawn += 1


static func _draw_edge_sparkles(canvas: CanvasItem, points: Array[Vector2], accent: Color) -> void:
	var tex: Texture2D = StyleClass.overlay_texture(StyleClass.SPARKLE_KEY)
	if tex == null:
		return
	var count: int = points.size()
	var drawn: int = 0
	var step: float = StyleClass.SPARKLE_STEP
	for index: int in count:
		if drawn >= StyleClass.SPARKLE_MAX_PER_REGION:
			break
		var a: Vector2 = points[index]
		var b: Vector2 = points[(index + 1) % count]
		var edge: Vector2 = b - a
		var length: float = edge.length()
		if length < step * 0.6:
			continue
		var dir: Vector2 = edge / length
		var normal: Vector2 = Vector2(-dir.y, dir.x)
		# 确定性偏移（不用随机数）：同一条边每次重绘位置一致
		var cursor: float = step * (0.35 + 0.12 * float((index * 7) % 5))
		var slot: int = 0
		while cursor < length - 2.0 and drawn < StyleClass.SPARKLE_MAX_PER_REGION:
			var side: float = 1.0 if (slot + index) % 2 == 0 else -1.0
			var pos: Vector2 = a + dir * cursor + normal * side * StyleClass.SPARKLE_OFFSET
			var size: float = StyleClass.SPARKLE_SIZE * (0.75 + 0.25 * float((slot + index) % 3))
			var half: float = size * 0.5
			var alpha: float = StyleClass.SPARKLE_ALPHA * (0.65 + 0.35 * float((slot + index) % 2))
			canvas.draw_texture_rect(tex, Rect2(pos - Vector2(half, half), Vector2(size, size)), false,
				_with_alpha(_lighten(accent, 0.36), alpha))
			drawn += 1
			cursor += step
			slot += 1


## 瞄准虚线：沿用 AimLine 的 dash 游标与 is_blocked 判定；每段三层线；端点加霜星/准星（缺图退回矢量）。
static func draw_aim_line(canvas: CanvasItem, from_px: Vector2, to_px: Vector2, blocked_ranges: Array[Vector2],
		ok_accent: Color, blocked_accent: Color) -> void:
	if canvas == null:
		return
	var delta: Vector2 = to_px - from_px
	var total: float = delta.length()
	if total <= EPS:
		return
	var direction: Vector2 = delta / total
	var stride: float = maxf(1.0, StyleClass.AIM_DASH + StyleClass.AIM_GAP)
	var cursor: float = 0.0
	while cursor < total:
		var dash_end: float = minf(cursor + StyleClass.AIM_DASH, total)
		var t_mid: float = ((cursor + dash_end) * 0.5) / total
		var accent: Color = blocked_accent if AimLineClass.is_blocked(t_mid, blocked_ranges) else ok_accent
		var p0: Vector2 = from_px + direction * cursor
		var p1: Vector2 = from_px + direction * dash_end
		canvas.draw_line(p0, p1, _with_alpha(accent, StyleClass.AIM_GLOW_ALPHA),
			StyleClass.AIM_GLOW_WIDTH, true)
		canvas.draw_line(p0, p1, accent, StyleClass.AIM_WIDTH, true)
		if StyleClass.AIM_CORE_WIDTH > 0.0:
			canvas.draw_line(p0, p1, StyleClass.FROST_CORE, StyleClass.AIM_CORE_WIDTH, true)
		cursor += stride
	var blocked: bool = not blocked_ranges.is_empty()
	_draw_centered_texture(canvas, StyleClass.CORNER_STAR_KEY, from_px, StyleClass.AIM_ORIGIN_SIZE,
		_with_alpha(_lighten(ok_accent, 0.30), 0.92))
	_draw_centered_texture(canvas, StyleClass.AIM_RETICLE_KEY, to_px, StyleClass.AIM_RETICLE_SIZE,
		_with_alpha(_lighten(blocked_accent if blocked else ok_accent, 0.20), 0.96))


static func _draw_centered_texture(canvas: CanvasItem, key: String, center: Vector2, size: float, modulate: Color) -> void:
	var tex: Texture2D = StyleClass.overlay_texture(key)
	if tex == null or size <= 0.0:
		return
	var half: float = size * 0.5
	canvas.draw_texture_rect(tex, Rect2(center - Vector2(half, half), Vector2(size, size)), false, modulate)


## 探身箭头：三层线 + 冰晶箭头贴图（缺图退回实心三角）。
static func draw_peek_arrow(canvas: CanvasItem, from_px: Vector2, to_px: Vector2, accent: Color) -> void:
	if canvas == null:
		return
	var delta: Vector2 = to_px - from_px
	var length: float = delta.length()
	if length <= EPS:
		return
	var direction: Vector2 = delta / length
	canvas.draw_line(from_px, to_px, _with_alpha(accent, StyleClass.AIM_GLOW_ALPHA),
		StyleClass.PEEK_WIDTH * StyleClass.GLOW_WIDTH_NEAR, true)
	canvas.draw_line(from_px, to_px, accent, StyleClass.PEEK_WIDTH, true)
	canvas.draw_line(from_px, to_px, StyleClass.FROST_CORE, StyleClass.PEEK_CORE_WIDTH, true)
	var head_tex: Texture2D = StyleClass.overlay_texture(StyleClass.PEEK_ARROW_KEY)
	if head_tex != null:
		var head_size: float = StyleClass.PEEK_HEAD_SIZE
		canvas.draw_set_transform(to_px, direction.angle(), Vector2.ONE)
		canvas.draw_texture_rect(head_tex, Rect2(-head_size, -head_size * 0.5, head_size, head_size), false,
			_with_alpha(_lighten(accent, 0.24), 0.96))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var head: float = StyleClass.PEEK_HEAD
	var normal: Vector2 = Vector2(-direction.y, direction.x)
	var base: Vector2 = to_px - direction * head
	canvas.draw_colored_polygon(PackedVector2Array([
		to_px, base + normal * (head * 0.6), base - normal * (head * 0.6),
	]), accent)


## 选中单位四角：霜枝角括号贴图（按四角旋转；缺图退回三遍发光线）。
static func draw_selection_corners(canvas: CanvasItem, rect: Rect2, accent: Color) -> void:
	if canvas == null:
		return
	var corners: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	var angles: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	var tex: Texture2D = StyleClass.overlay_texture(StyleClass.CORNER_BRACKET_KEY)
	if tex != null:
		var size: float = minf(StyleClass.SELECTION_BRACKET_SIZE, minf(rect.size.x, rect.size.y) * 0.55)
		for index: int in 4:
			canvas.draw_set_transform(corners[index], angles[index], Vector2.ONE)
			canvas.draw_texture_rect(tex, Rect2(Vector2.ZERO, Vector2(size, size)), false,
				_with_alpha(accent, 0.96))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var arm: float = minf(rect.size.x, rect.size.y) * StyleClass.SELECTION_ARM_RATIO
	var dirs: Array = [
		[Vector2(1, 0), Vector2(0, 1)],
		[Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(-1, 0), Vector2(0, -1)],
		[Vector2(1, 0), Vector2(0, -1)],
	]
	for pass_index: int in [0, 1, 2]:
		var color: Color = _with_alpha(accent, 0.24) if pass_index == 0 else accent
		var width: float = 7.0 if pass_index == 0 else (3.5 if pass_index == 1 else 1.8)
		for index: int in 4:
			for dir: Vector2 in dirs[index]:
				canvas.draw_line(corners[index], corners[index] + dir * arm, color, width, true)


## 悬停 / 目标格框：细线 + 轻微外辉光（替代原 draw_rect 单层）。
static func draw_cell_frame(canvas: CanvasItem, rect: Rect2, accent: Color, width: float) -> void:
	if canvas == null:
		return
	canvas.draw_rect(rect.grow(1.5), _with_alpha(accent, 0.14), false, width * 2.6, true)
	canvas.draw_rect(rect, accent, false, width, true)


## 命中率标签：深蓝墨切角玻璃牌 + 霜绿字（复用 ChamferStyleBox；不新增美术）。
static func apply_hit_label_style(label: Label) -> void:
	if label == null:
		return
	label.add_theme_font_size_override("font_size", StyleClass.HIT_FONT_SIZE)
	label.add_theme_color_override("font_color", StyleClass.HIT_CHANCE_TEXT)
	label.add_theme_color_override("font_outline_color", StyleClass.HIT_OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", StyleClass.HIT_OUTLINE_SIZE)
	label.add_theme_stylebox_override("normal", StyleClass.hit_chip_style())


## 2026-12-31：吃掩体时的双色命中率牌（78% 绿色 + (98%) 黄色，同一块切角玻璃牌）。
static func apply_hit_rich_label_style(label: RichTextLabel) -> void:
	if label == null:
		return
	label.add_theme_font_size_override("normal_font_size", StyleClass.HIT_FONT_SIZE)
	label.add_theme_color_override("default_color", StyleClass.HIT_CHANCE_TEXT)
	label.add_theme_color_override("font_outline_color", StyleClass.HIT_OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", StyleClass.HIT_OUTLINE_SIZE)
	label.add_theme_stylebox_override("normal", StyleClass.hit_chip_style())


## BBCode 颜色字面量（取同一份语义色板，不在 BoardView 硬编码颜色）。
static func hit_chance_bbcode(actual_percent: int, no_cover_percent: int = -1) -> String:
	var green: String = StyleClass.HIT_CHANCE_TEXT.to_html(false)
	var yellow: String = StyleClass.HIT_NO_COVER_TEXT.to_html(false)
	var out: String = "[color=#%s]%d%%[/color]" % [green, actual_percent]
	if no_cover_percent >= 0 and no_cover_percent != actual_percent:
		out += "[color=#%s](%d%%)[/color]" % [yellow, no_cover_percent]
	return out
