class_name BattleInfoPanel
extends Control
## 表现层：右方信息辅助栏（UI-10）。
##
## 依据《玩家操控UI.md》1.3：显示「当前操控角色」与「当前选中敌人」两块，
## 每块含 HP/WILL、武器、装备、Hediff；武器/装备/Hediff **默认收缩**，点标题展开。
## 选中敌人时额外显示**开火预判**（命中率 / 发数 / 每发伤害 / 探身方向）。
##
## 只读：UnitState 与 AttackPreview 都由场景推过来，本类不改任何战斗状态（A-17）。
## 文本用 `lines()` 统一产出，`_draw()` 逐行画 —— 这样布局与内容都能被 headless 断言。

const PADDING: float = 12.0
const LINE_HEIGHT: float = 18.0
const TITLE_SIZE: int = 15
const TEXT_SIZE: int = 13
const HEADER_SIZE: int = 14
const TITLE_COLOR: Color = Color(0.95, 0.93, 0.82, 1.0)
const TEXT_COLOR: Color = Color(0.86, 0.89, 0.94, 1.0)
const DIM_COLOR: Color = Color(0.62, 0.66, 0.72, 1.0)
const HP_COLOR: Color = Color(0.35, 0.80, 0.40)
const WILL_COLOR: Color = Color(0.95, 0.80, 0.30)
const BACK_COLOR: Color = Color(0.10, 0.11, 0.13, 0.9)
## 公式分色（用户 2026-11-25：公式先列总式，每一项用不同颜色，底下拉出怎么算）
const FORMULA_HIT: Color = Color(0.45, 0.72, 1.0)
const FORMULA_RANGE: Color = Color(0.43, 0.88, 0.70)
const FORMULA_EVADE: Color = Color(1.0, 0.62, 0.44)
const FORMULA_DAMAGE: Color = Color(1.0, 0.83, 0.47)
const FORMULA_EQ: Color = Color(0.55, 0.60, 0.68)

## 可折叠的分段（默认全部收缩）
const SECTION_WEAPON: String = "weapon"
const SECTION_EQUIP: String = "equipment"
const SECTION_HEDIFF: String = "hediffs"
## UI-11：数值来源（只在有开火预判时出现）
const SECTION_SOURCES: String = "sources"
const SECTION_LABELS: Dictionary = {
	SECTION_WEAPON: "武器",
	SECTION_EQUIP: "装备",
	SECTION_HEDIFF: "状态(Hediff)",
	SECTION_SOURCES: "每一项怎么算",
}

var _scenario: BattleScenario = null
var _current: UnitState = null
var _target: UnitState = null
var _preview: AttackPreview = null
## 从顶级 HUD 迁移来的战斗信息（模式等）
var _battle_info: PackedStringArray = []

var _collapsed: Dictionary = {
	SECTION_WEAPON: true,
	SECTION_EQUIP: true,
	SECTION_HEDIFF: true,
	SECTION_SOURCES: true,
}
## 每个可点分段的标题区域（用于点击展开/收起），由 _draw() 填充
var _header_hits: Array = []


func configure(scenario: BattleScenario) -> void:
	_scenario = scenario
	queue_redraw()


## 当前操控角色（永远显示）。
func set_current(unit: UnitState) -> void:
	_current = unit
	queue_redraw()


## 当前选中敌人（没有就传 null）。
func set_target(unit: UnitState) -> void:
	_target = unit
	if unit == null:
		_preview = null
	queue_redraw()


## 开火预判（选中敌人时由场景传入）。
func set_preview(preview: AttackPreview) -> void:
	_preview = preview
	queue_redraw()


func is_collapsed(section: String) -> bool:
	return bool(_collapsed.get(section, true))


## 展开/收起某个分段（点击标题或测试直接调用）。
func toggle_section(section: String) -> void:
	if not _collapsed.has(section):
		return
	_collapsed[section] = not bool(_collapsed[section])
	queue_redraw()


## 面板要显示的全部文本行（供绘制与断言）。
## 顶部栏迁移过来的信息（模式等）；放进信息栏最上面的「战斗信息」。
func set_battle_info(info: PackedStringArray) -> void:
	_battle_info = info.duplicate()
	queue_redraw()


func lines() -> PackedStringArray:
	var out: PackedStringArray = []
	if not _battle_info.is_empty():
		out.append("战斗信息")
		for line: String in _battle_info:
			out.append("  " + line)
	if _current != null:
		out.append("当前角色")
		_append_unit_block(out, _current)
		# 连击来自**武器效果**（bow_01 的 combo）：命中且还有弹药时授予一次 0 AP 追击（R-10）。
		# 这是「AP 耗尽但回合没结束」的唯一原因，必须在面板上写明；切人/打完后自动消失。
		var combos: int = _current.pending_combo_shots()
		if combos > 0:
			out.append("  %s：可额外追击敌人 %d 次" % [_display_name(_current), combos])
	if _target != null:
		out.append("")
		out.append("选中目标")
		_append_unit_block(out, _target)
		if _preview != null:
			out.append("")
			out.append("开火预判")
			for line: String in _preview.describe():
				out.append("  " + line)
			_append_section(out, SECTION_SOURCES, _preview.sources_lines())
	if out.is_empty():
		out.append("（暂无单位）")
	return out


func title_text() -> String:
	if _current == null:
		return ""
	return _display_name(_current)


func _append_unit_block(out: PackedStringArray, unit: UnitState) -> void:
	out.append("  " + _display_name(unit))
	out.append("  HP %d/%d   WILL %d/%d   AP %d" % [
		unit.get_hp(), unit.get_max_hp(),
		int(round(unit.get_will())), int(round(unit.get_will_max())), unit.get_ap()])
	out.append("  闪避 %.0f%%   护甲 %.0f" % [
		unit.attributes.get_final(AttributeSet.DEF) / 40.0 * 100.0,
		unit.attributes.get_final(AttributeSet.ARMOR)])
	_append_section(out, SECTION_WEAPON, _weapon_lines(unit))
	var main_weapon: WeaponState = _scenario.main_weapon_of(unit.unit_id) if _scenario != null else null
	if main_weapon != null and main_weapon.definition != null and main_weapon.definition.has_effect("combo"):
		out.append("  武器特效：连击（命中后可额外追击 1 次，0 AP）")
	_append_section(out, SECTION_EQUIP, _equipment_lines(unit))
	_append_section(out, SECTION_HEDIFF, _hediff_lines(unit))


func _append_section(out: PackedStringArray, section: String, body: PackedStringArray) -> void:
	var mark: String = "▸" if is_collapsed(section) else "▾"
	out.append("  %s %s（%d）" % [mark, str(SECTION_LABELS[section]), body.size()])
	if not is_collapsed(section):
		for line: String in body:
			out.append("    " + line)


func _weapon_lines(unit: UnitState) -> PackedStringArray:
	var out: PackedStringArray = []
	for slot: int in [0, 1]:
		var weapon_id: String = unit.main_weapon_id() if slot == 0 else unit.side_weapon_id()
		var label: String = "主武器" if slot == 0 else "副武器"
		if weapon_id.is_empty():
			out.append("%s：无" % label)
			continue
		var weapon: WeaponState = _weapon_of(unit, slot)
		if weapon == null or weapon.definition == null:
			out.append("%s：%s" % [label, weapon_id])
			continue
		var ammo_text: String = "∞" if weapon.has_infinite_ammo() else "%d/%d" % [weapon.ammo, weapon.definition.ammo_cap]
		var range_text: String = "近战 1 格" if weapon.definition.is_melee() else "%d 格" % weapon.definition.max_range
		out.append("%s：%s（%s，弹药 %s）" % [label, weapon.definition.display_name, range_text, ammo_text])
	return out


func _equipment_lines(unit: UnitState) -> PackedStringArray:
	var out: PackedStringArray = []
	var armor: String = unit.armor_id()
	out.append("护甲：%s" % (armor if not armor.is_empty() else "无"))
	return out


func _hediff_lines(unit: UnitState) -> PackedStringArray:
	var out: PackedStringArray = []
	for hediff: HediffInstance in unit.get_hediffs():
		var name_text: String = hediff.definition.display_name if hediff.definition != null else "?"
		out.append(name_text)
	if out.is_empty():
		out.append("无")
	return out


func _weapon_of(unit: UnitState, slot: int) -> WeaponState:
	if _scenario == null:
		return null
	return _scenario.main_weapon_of(unit.unit_id) if slot == 0 else _scenario.side_weapon_of(unit.unit_id)


func _display_name(unit: UnitState) -> String:
	var base: String = _scenario.name_of(unit.unit_id) if _scenario != null else "u%d" % unit.unit_id
	return "%s（u%d）" % [base, unit.unit_id]


## 点击标题行 = 展开/收起对应分段。
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	for hit: Dictionary in _header_hits:
		var rect: Rect2 = hit["rect"]
		if rect.has_point(event.position):
			toggle_section(str(hit["section"]))
			accept_event()
			return


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	_header_hits.clear()
	var y: float = PADDING
	var panel_width: float = self.size.x
	var skip_preview_lines: bool = false
	for line: String in lines():
		# 「开火预判」下面原本是纯文本三行；这里改成**分色公式块**（用户 2026-11-25 要求）
		if skip_preview_lines:
			if line.begins_with("  ▸") or line.begins_with("  ▾") or line.begins_with("战斗信息"):
				skip_preview_lines = false
			else:
				continue
		var is_title: bool = line == "当前角色" or line == "选中目标" or line == "开火预判"
		var font_size: int = TITLE_SIZE if is_title else TEXT_SIZE
		var color: Color = TITLE_COLOR if is_title else TEXT_COLOR
		if line.begins_with("  ▸") or line.begins_with("  ▾"):
			color = DIM_COLOR
			var section: String = _section_of(line)
			if not section.is_empty():
				_header_hits.append({
					"rect": Rect2(PADDING, y - LINE_HEIGHT + 2.0, panel_width - PADDING * 2.0, LINE_HEIGHT),
					"section": section,
				})
		draw_string(font, Vector2(PADDING, y), line,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		y += LINE_HEIGHT
		if line == "开火预判" and _preview != null and _preview.legal:
			y = _draw_formula_block(font, y)
			skip_preview_lines = true


## 可点分段的标题区域（测试可据此断言「标题能被点到」）。
func header_hit_count() -> int:
	return _header_hits.size()


## 从「  ▸ 武器（2）」这类行里取回分段 id。
func _section_of(line: String) -> String:
	for section: String in SECTION_LABELS:
		if line.contains(str(SECTION_LABELS[section])):
			return section
	return ""


## 分色公式块：总公式在上，每一项不同颜色；逐项推导由下面的「每一项怎么算」展开。
func _draw_formula_block(font: Font, start_y: float) -> float:
	var y: float = start_y
	y = _draw_segments(font, Vector2(PADDING, y), [
		{"t": "命中率", "c": FORMULA_HIT},
		{"t": " = ", "c": FORMULA_EQ},
		{"t": "距离系数", "c": FORMULA_RANGE},
		{"t": " × (1 − ", "c": FORMULA_EQ},
		{"t": "闪避", "c": FORMULA_EVADE},
		{"t": ")", "c": FORMULA_EQ},
	]) + LINE_HEIGHT
	y = _draw_segments(font, Vector2(PADDING + 12.0, y), [
		{"t": "%.3f" % _preview.range_multiplier, "c": FORMULA_RANGE},
		{"t": " × (1 − ", "c": FORMULA_EQ},
		{"t": "%.0f%%" % (_preview.evasion * 100.0), "c": FORMULA_EVADE},
		{"t": " ) = ", "c": FORMULA_EQ},
		{"t": "%.1f%%" % (_preview.hit_chance * 100.0), "c": FORMULA_HIT},
	]) + LINE_HEIGHT
	y = _draw_segments(font, Vector2(PADDING, y), [
		{"t": "伤害", "c": FORMULA_DAMAGE},
		{"t": " = ", "c": FORMULA_EQ},
		{"t": "每发 %.1f" % _preview.damage_per_hit, "c": FORMULA_DAMAGE},
		{"t": " × ", "c": FORMULA_EQ},
		{"t": "%d 发" % _preview.shots, "c": FORMULA_HIT},
		{"t": " = ", "c": FORMULA_EQ},
		{"t": "%.1f" % (_preview.damage_per_hit * _preview.shots), "c": FORMULA_DAMAGE},
		{"t": "（护甲 %.1f）" % _preview.armor_snapshot, "c": FORMULA_EQ},
	]) + LINE_HEIGHT
	return y


## 按段画一行，返回基线的 y（不换行）。
func _draw_segments(font: Font, origin: Vector2, segments: Array) -> float:
	var x: float = origin.x
	for segment: Dictionary in segments:
		var text: String = str(segment.get("t", ""))
		var color: Color = segment.get("c", TEXT_COLOR)
		draw_string(font, Vector2(x, origin.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)
		x += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	return origin.y
