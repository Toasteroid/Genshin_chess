extends Control
## 表现层：BOSS 级敌人的血条固定显示在屏幕上方（BattleHUD CanvasLayer 内，不随相机移动）。
## 口径（用户 2026-12-21）：
##   - 只显示仍存活/在场的敌方 BOSS（rank == "BOSS"）；BOSS 不在棋盘头顶重复画血条；
##   - 固定在屏幕上方居中；多条 BOSS 时按 unit_id 顺序向下排列；
##   - 数字与头顶血条同源：HP 红色 + 护盾银灰色，整体居中；破盾后只剩血量数字自动回正；
##   - BOSS 被打死后该条从屏幕上方消失（一块消失，不留残影）。

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")
const HpBarViewClass = preload("res://scripts/ui/battle/hp_bar_view.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

const BOSS_BAR_WIDTH: float = 520.0
const BOSS_BAR_HEIGHT: float = 22.0
const BOSS_BAR_FRAME_PX: float = 2.4
const TEXT_FONT_SIZE: int = 16
const TEXT_TOP_GAP: float = 4.0
const TEXT_LINE_HEIGHT: float = 22.0
const TEXT_GAP: float = 8.0
const ROW_GAP: float = 8.0
const ROW_HEIGHT: float = BOSS_BAR_HEIGHT + TEXT_TOP_GAP + TEXT_LINE_HEIGHT + ROW_GAP

var scenario: BattleScenario = null
var _rows: Dictionary = {}
var _units: Array[UnitState] = []
var _signature: String = "<uninitialized>"


func setup(p_scenario: BattleScenario) -> void:
	scenario = p_scenario
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	for raw: Variant in _rows.values():
		if raw is Node and is_instance_valid(raw):
			(raw as Node).queue_free()
	_rows.clear()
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
	return _rows.size()


func boss_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	for unit: UnitState in _units:
		ids.append(unit.unit_id)
	return ids


## 顶栏上某个 BOSS 的文字分段（测试/展示共用唯一 HpTextLayout）。
func parts_for(unit_id: int) -> Array[Dictionary]:
	var unit: UnitState = _unit_by_id(unit_id)
	if unit == null:
		return []
	return HpTextLayoutClass.parts_for(unit)


func hp_text_for(unit_id: int) -> String:
	return HpTextLayoutClass.text_from_parts(parts_for(unit_id))


## 顶栏血条当前喂给 shader 的 (hp_frac, shield_frac)。
func progress_for(unit_id: int) -> Vector2:
	var bar: Variant = _rows.get(unit_id, null)
	if bar == null or not is_instance_valid(bar):
		return Vector2.ZERO
	return (bar as HpBarView).progress()


func bar_view_for(unit_id: int) -> HpBarView:
	var bar: Variant = _rows.get(unit_id, null)
	if bar == null or not is_instance_valid(bar):
		return null
	return bar as HpBarView


## 每帧/每次受击后收敛：只改自己创建的 HpBarView 子节点（外部挂件不碰）。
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
	for index: int in _units.size():
		var unit: UnitState = _units[index]
		var bar: HpBarView = _rows.get(unit.unit_id, null) as HpBarView
		if bar == null or not is_instance_valid(bar):
			bar = HpBarViewClass.new()
			bar.name = "BossBar_%d" % unit.unit_id
			add_child(bar)
			bar.setup(BattleStyleClass.hp_bar_frame("BOSS"), true, Vector2(BOSS_BAR_WIDTH, BOSS_BAR_HEIGHT), BOSS_BAR_FRAME_PX)
			_rows[unit.unit_id] = bar
		var row_y: float = float(index) * ROW_HEIGHT
		bar.position = Vector2(BOSS_BAR_WIDTH * 0.5, row_y + BOSS_BAR_HEIGHT * 0.5)
		var fractions: Dictionary = UnitViewClass.hp_bar_fractions(unit)
		bar.set_progress(float(fractions.get("hp_frac", 0.0)), float(fractions.get("shield_frac", 0.0)))
	visible = not _units.is_empty()
	offset_bottom = offset_top + maxf(1.0, float(_units.size()) * ROW_HEIGHT)
	queue_redraw()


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


func _unit_by_id(unit_id: int) -> UnitState:
	if scenario == null:
		return null
	for unit: UnitState in scenario.units:
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null


## 数字在顶栏血条下方的基线（居中）；绘制与测试共用。
func text_baseline_y(row_index: int) -> float:
	return float(row_index) * ROW_HEIGHT + BOSS_BAR_HEIGHT + TEXT_TOP_GAP + 16.0


func _draw() -> void:
	if _units.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	for index: int in _units.size():
		var unit: UnitState = _units[index]
		if unit == null:
			continue
		var parts: Array[Dictionary] = HpTextLayoutClass.parts_for(unit)
		var layout: Dictionary = HpTextLayoutClass.layout_for(parts, font, TEXT_FONT_SIZE, TEXT_GAP)
		var baseline: float = text_baseline_y(index)
		for entry: Dictionary in (layout.get("entries", []) as Array):
			var pos: Vector2 = Vector2(
				BOSS_BAR_WIDTH * 0.5 + float(entry.get("x", 0.0)), baseline)
			var label: String = str(entry.get("text", ""))
			draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				TEXT_FONT_SIZE, 3, Color(0.04, 0.05, 0.07, 0.9))
			draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				TEXT_FONT_SIZE, entry.get("color", HpTextLayoutClass.HP_TEXT_COLOR))
