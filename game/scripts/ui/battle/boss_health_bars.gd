extends Control
## 表现层：BOSS 级敌人的血条固定显示在屏幕上方（BattleHUD CanvasLayer 内，不随相机移动）。
## 口径：
##   - 只显示仍存活/在场的敌方 BOSS（rank == "BOSS"）；BOSS 不在棋盘头顶重复画血条；
##   - 固定在屏幕上方居中；多条 BOSS 时按 unit_id 顺序向下排列；
##   - 数字与头顶血条同源：HpTextLayout；默认 BOSS 红 HP + 银灰护盾；
##   - 每个 BOSS 可有专属血条/数字 UI：单位配置 boss_bar_style → data/ui/boss_bar_styles.json；
##     薇斯纳 Alter = vesna_alter（整图黑金外框 + 金/银填充 + Cambria Math 金/银黑边大数字）；
##     未配置/未登记的样式走默认位阶条（保持旧行为）；
##   - BOSS 被打死后该条从屏幕上方消失（一块消失，不留残影）。

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")
const HpBarViewClass = preload("res://scripts/ui/battle/hp_bar_view.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BossBarStylesClass = preload("res://scripts/ui/battle/boss_bar_styles.gd")
const BossBarFrameViewClass = preload("res://scripts/ui/battle/boss_bar_frame_view.gd")

const BOSS_BAR_WIDTH: float = 520.0
const BOSS_BAR_HEIGHT: float = 22.0
const BOSS_BAR_FRAME_PX: float = 2.4
const TEXT_FONT_SIZE: int = 16
const TEXT_TOP_GAP: float = 4.0
const TEXT_LINE_HEIGHT: float = 22.0
const TEXT_GAP: float = 8.0
const ROW_GAP: float = 8.0
const ROW_HEIGHT: float = BOSS_BAR_HEIGHT + TEXT_TOP_GAP + TEXT_LINE_HEIGHT + ROW_GAP
const DEFAULT_OUTLINE_COLOR: Color = Color(0.04, 0.05, 0.07, 0.9)
const DEFAULT_OUTLINE_SIZE: int = 3

var scenario: BattleScenario = null
var _rows: Dictionary = {}
var _frame_views: Dictionary = {}
var _units: Array[UnitState] = []
var _row_meta: Array[Dictionary] = []
var _font_cache: Dictionary = {}
var _signature: String = "<uninitialized>"


func setup(p_scenario: BattleScenario) -> void:
	scenario = p_scenario
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	for raw: Variant in _rows.values():
		if raw is Node and is_instance_valid(raw):
			(raw as Node).queue_free()
	for raw_fv: Variant in _frame_views.values():
		if raw_fv is Node and is_instance_valid(raw_fv):
			(raw_fv as Node).queue_free()
	_rows.clear()
	_frame_views.clear()
	_row_meta.clear()
	_units.clear()
	_signature = "<uninitialized>"
	refresh()


func _process(_delta: float) -> void:
	if scenario != null:
		refresh()


## 当前是否显示（有存活 BOSS）。
func has_bosses() -> bool:
	return not _units.is_empty()


func row_count() -> int:
	return _units.size()


func boss_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	for unit: UnitState in _units:
		ids.append(unit.unit_id)
	return ids


## 顶栏上某个 BOSS 的文字分段（测试/展示共用唯一 HpTextLayout；专属样式用其 HP/护盾颜色）。
func parts_for(unit_id: int) -> Array[Dictionary]:
	var meta: Dictionary = _meta_for(unit_id)
	if meta.is_empty():
		return []
	var unit: UnitState = meta.get("unit", null) as UnitState
	if unit == null:
		return []
	return HpTextLayoutClass.parts_for(unit, meta.get("hp_color", HpTextLayoutClass.HP_TEXT_COLOR),
		meta.get("shield_color", HpTextLayoutClass.SHIELD_TEXT_COLOR))


func hp_text_for(unit_id: int) -> String:
	return HpTextLayoutClass.text_from_parts(parts_for(unit_id))


## 顶栏血条当前进度 (hp_frac, shield_frac)：默认条读 HpBarView，专属条读 BossBarFrameView。
func progress_for(unit_id: int) -> Vector2:
	if _rows.has(unit_id):
		var bar: Variant = _rows.get(unit_id, null)
		if bar != null and is_instance_valid(bar):
			return (bar as HpBarView).progress()
	if _frame_views.has(unit_id):
		var frame_view: Variant = _frame_views.get(unit_id, null)
		if frame_view != null and is_instance_valid(frame_view):
			return (frame_view as BossBarFrameView).progress()
	return Vector2.ZERO


func bar_view_for(unit_id: int) -> HpBarView:
	var bar: Variant = _rows.get(unit_id, null)
	if bar == null or not is_instance_valid(bar):
		return null
	return bar as HpBarView


## 专属样式 BOSS 的整图血条视图（默认条返回 null）。
func frame_view_for(unit_id: int) -> BossBarFrameView:
	var frame_view: Variant = _frame_views.get(unit_id, null)
	if frame_view == null or not is_instance_valid(frame_view):
		return null
	return frame_view as BossBarFrameView


## 某 BOSS 的专属样式（无专属样式返回 {}）。
func boss_style_for(unit_id: int) -> Dictionary:
	var meta: Dictionary = _meta_for(unit_id)
	if meta.is_empty():
		return {}
	return (meta.get("style", {}) as Dictionary).duplicate(true)


## 某 BOSS 数字的最终排版/字体/颜色/基线（_draw 与测试共用唯一来源）。
func text_style_for(unit_id: int) -> Dictionary:
	var meta: Dictionary = _meta_for(unit_id)
	if meta.is_empty():
		return {}
	return {
		"font": meta.get("font", null),
		"font_path": str(meta.get("font_path", "")),
		"font_size": int(meta.get("font_size", TEXT_FONT_SIZE)),
		"outline_size": int(meta.get("outline_size", DEFAULT_OUTLINE_SIZE)),
		"outline_color": meta.get("outline_color", DEFAULT_OUTLINE_COLOR),
		"gap": float(meta.get("gap", TEXT_GAP)),
		"hp_color": meta.get("hp_color", HpTextLayoutClass.HP_TEXT_COLOR),
		"shield_color": meta.get("shield_color", HpTextLayoutClass.SHIELD_TEXT_COLOR),
		"baseline_y": float(meta.get("baseline", 0.0)),
		"row_height": float(meta.get("row_height", ROW_HEIGHT)),
		"frame_height": float(meta.get("frame_height", BOSS_BAR_HEIGHT)),
	}


## 每帧/每次受击后收敛：只改自己创建的节点（HpBarView / BossBarFrameView）。
func refresh() -> void:
	var bosses: Array[UnitState] = _live_bosses()
	var sig_parts: PackedStringArray = PackedStringArray()
	for unit: UnitState in bosses:
		sig_parts.append("%d:%d:%.2f:%.2f" % [unit.unit_id, unit.get_hp(), unit.get_shield(), unit.get_max_hp()])
	var sig: String = "|".join(sig_parts)
	if sig == _signature:
		return
	_signature = sig
	_units = bosses
	var live_ids: Dictionary = {}
	for unit: UnitState in _units:
		live_ids[unit.unit_id] = true
	for raw_id: Variant in _rows.keys():
		var unit_id: int = int(raw_id)
		if live_ids.has(unit_id):
			continue
		var stale: Variant = _rows.get(unit_id, null)
		if stale != null and is_instance_valid(stale):
			(stale as Node).queue_free()
		_rows.erase(unit_id)
	for raw_fv_id: Variant in _frame_views.keys():
		var fv_id: int = int(raw_fv_id)
		if live_ids.has(fv_id):
			continue
		var stale_fv: Variant = _frame_views.get(fv_id, null)
		if stale_fv != null and is_instance_valid(stale_fv):
			(stale_fv as Node).queue_free()
		_frame_views.erase(fv_id)
	_row_meta.clear()
	var row_y: float = 0.0
	for unit: UnitState in _units:
		var style: Dictionary = BossBarStylesClass.style_for_unit(unit)
		var fractions: Dictionary = UnitViewClass.hp_bar_fractions(unit)
		var hp_frac: float = float(fractions.get("hp_frac", 0.0))
		var shield_frac: float = float(fractions.get("shield_frac", 0.0))
		var meta: Dictionary = {}
		if style.is_empty():
			var stale_fv2: Variant = _frame_views.get(unit.unit_id, null)
			if stale_fv2 != null and is_instance_valid(stale_fv2):
				(stale_fv2 as Node).queue_free()
			_frame_views.erase(unit.unit_id)
			var bar: HpBarView = _rows.get(unit.unit_id, null) as HpBarView
			if bar == null or not is_instance_valid(bar):
				bar = HpBarViewClass.new()
				bar.name = "BossBar_%d" % unit.unit_id
				add_child(bar)
				bar.setup(BattleStyleClass.hp_bar_frame("BOSS"), true, Vector2(BOSS_BAR_WIDTH, BOSS_BAR_HEIGHT), BOSS_BAR_FRAME_PX)
				_rows[unit.unit_id] = bar
			bar.position = Vector2(BOSS_BAR_WIDTH * 0.5, row_y + BOSS_BAR_HEIGHT * 0.5)
			bar.set_progress(hp_frac, shield_frac)
			meta = {
				"unit_id": unit.unit_id, "unit": unit, "style": style,
				"row_y": row_y, "row_height": ROW_HEIGHT,
				"frame_height": BOSS_BAR_HEIGHT,
				"baseline": row_y + BOSS_BAR_HEIGHT + TEXT_TOP_GAP + 16.0,
				"font": ThemeDB.fallback_font, "font_path": "",
				"font_size": TEXT_FONT_SIZE, "outline_size": DEFAULT_OUTLINE_SIZE,
				"outline_color": DEFAULT_OUTLINE_COLOR, "gap": TEXT_GAP,
				"hp_color": HpTextLayoutClass.HP_TEXT_COLOR, "shield_color": HpTextLayoutClass.SHIELD_TEXT_COLOR,
			}
			row_y += ROW_HEIGHT
		else:
			var stale_bar: Variant = _rows.get(unit.unit_id, null)
			if stale_bar != null and is_instance_valid(stale_bar):
				(stale_bar as Node).queue_free()
			_rows.erase(unit.unit_id)
			var visual_width: float = maxf(float(style.get("frame_width", BOSS_BAR_WIDTH)), 1.0)
			var frame_view: BossBarFrameView = _frame_views.get(unit.unit_id, null) as BossBarFrameView
			if frame_view == null or not is_instance_valid(frame_view):
				frame_view = BossBarFrameViewClass.new()
				frame_view.name = "BossFrame_%d" % unit.unit_id
				add_child(frame_view)
				frame_view.configure(style, visual_width)
				_frame_views[unit.unit_id] = frame_view
			# 专属条可比 Control 基准宽度更宽（用户口径放大），围绕顶栏中心向两侧对称展开
			frame_view.position = Vector2((BOSS_BAR_WIDTH - visual_width) * 0.5, row_y)
			frame_view.set_progress(hp_frac, shield_frac)
			var frame_height: float = frame_view.frame_height()
			var row_height: float = frame_height + float(style.get("row_gap", ROW_GAP))
			var font: Font = _font_for_style(style)
			var font_size: int = int(style.get("font_size", TEXT_FONT_SIZE))
			var baseline: float = row_y + float(style.get("text_baseline", frame_height * 0.78))
			meta = {
				"unit_id": unit.unit_id, "unit": unit, "style": style,
				"row_y": row_y, "row_height": row_height,
				"frame_height": frame_height, "baseline": baseline,
				"font": font, "font_path": str(style.get("font_path", "")),
				"font_size": font_size,
				"outline_size": int(style.get("text_outline_size", DEFAULT_OUTLINE_SIZE)),
				"outline_color": _color_of(style.get("text_outline_color", ""), DEFAULT_OUTLINE_COLOR),
				"gap": float(style.get("text_gap", TEXT_GAP)),
				"hp_color": _color_of(style.get("hp_text_color", ""), HpTextLayoutClass.HP_TEXT_COLOR),
				"shield_color": _color_of(style.get("shield_text_color", ""), HpTextLayoutClass.SHIELD_TEXT_COLOR),
			}
			row_y += row_height
		_row_meta.append(meta)
	visible = not _units.is_empty()
	offset_bottom = offset_top + maxf(1.0, row_y)
	queue_redraw()


func _font_for_style(style: Dictionary) -> Font:
	var font_path: String = str(style.get("font_path", ""))
	if font_path.is_empty():
		return ThemeDB.fallback_font
	if _font_cache.has(font_path):
		return _font_cache[font_path] as Font
	var loaded: Font = load(font_path) as Font
	if loaded == null:
		push_error("BossHealthBars: BOSS 数字字体加载失败：%s（回退默认字体）" % font_path)
		loaded = ThemeDB.fallback_font
	_font_cache[font_path] = loaded
	return loaded


func _color_of(raw: Variant, fallback: Color) -> Color:
	var text: String = str(raw)
	if text.is_empty():
		return fallback
	if not Color.html_is_valid(text):
		push_error("BossHealthBars: BOSS 数字颜色非法：%s（回退默认色）" % text)
		return fallback
	return Color.html(text)


func _meta_for(unit_id: int) -> Dictionary:
	for meta: Dictionary in _row_meta:
		if int(meta.get("unit_id", -1)) == unit_id:
			return meta
	return {}


func _live_bosses() -> Array[UnitState]:
	var out: Array[UnitState] = []
	if scenario == null:
		return out
	for unit: UnitState in scenario.units:
		if unit == null or unit.side != UnitState.Side.ENEMY:
			continue
		if str(unit.rank) != UnitViewClass.BOSS_RANK:
			continue
		if unit.is_dead() or unit.is_gone() or unit.is_retreating():
			continue
		if unit.get_hp() <= 0:
			continue
		out.append(unit)
	out.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
	return out


## 数字在顶栏血条下方的基线（居中）；绘制与测试共用。
func text_baseline_y(row_index: int) -> float:
	if row_index >= 0 and row_index < _row_meta.size():
		return float((_row_meta[row_index] as Dictionary).get("baseline", 0.0))
	return float(row_index) * ROW_HEIGHT + BOSS_BAR_HEIGHT + TEXT_TOP_GAP + 16.0


func _draw() -> void:
	if _row_meta.is_empty():
		return
	for meta: Dictionary in _row_meta:
		var unit: UnitState = meta.get("unit", null) as UnitState
		if unit == null:
			continue
		var font: Font = meta.get("font", null) as Font
		if font == null:
			continue
		var font_size: int = int(meta.get("font_size", TEXT_FONT_SIZE))
		var parts: Array[Dictionary] = HpTextLayoutClass.parts_for(unit,
			meta.get("hp_color", HpTextLayoutClass.HP_TEXT_COLOR),
			meta.get("shield_color", HpTextLayoutClass.SHIELD_TEXT_COLOR))
		var layout: Dictionary = HpTextLayoutClass.layout_for(parts, font, font_size, float(meta.get("gap", TEXT_GAP)))
		var baseline: float = float(meta.get("baseline", 0.0))
		var outline_size: int = int(meta.get("outline_size", DEFAULT_OUTLINE_SIZE))
		var outline_color: Color = meta.get("outline_color", DEFAULT_OUTLINE_COLOR)
		for entry: Dictionary in (layout.get("entries", []) as Array):
			var pos: Vector2 = Vector2(BOSS_BAR_WIDTH * 0.5 + float(entry.get("x", 0.0)), baseline)
			var label: String = str(entry.get("text", ""))
			if outline_size > 0:
				draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
					font_size, outline_size, outline_color)
			draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, entry.get("color", HpTextLayoutClass.HP_TEXT_COLOR))
