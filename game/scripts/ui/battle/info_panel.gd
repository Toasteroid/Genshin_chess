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
	SECTION_HEDIFF: false,
	SECTION_SOURCES: true,
}
## 每个可点分段的标题区域（用于点击展开/收起），由 _draw() 填充
var _header_hits: Array = []


func configure(scenario: BattleScenario) -> void:
	_scenario = scenario
	_refresh_ui()


## 当前操控角色（永远显示）。
func set_current(unit: UnitState) -> void:
	_current = unit
	_refresh_ui()


## 当前选中敌人（没有就传 null）。
func set_target(unit: UnitState) -> void:
	_target = unit
	if unit == null:
		_preview = null
	_refresh_ui()


## 开火预判（选中敌人时由场景传入）。
func set_preview(preview: AttackPreview) -> void:
	_preview = preview
	_refresh_ui()


func is_collapsed(section: String) -> bool:
	return bool(_collapsed.get(section, true))


## 展开/收起某个分段（点击标题或测试直接调用）。
func toggle_section(section: String) -> void:
	if not _collapsed.has(section):
		return
	_collapsed[section] = not bool(_collapsed[section])
	_refresh_ui()


## 面板要显示的全部文本行（供绘制与断言）。
## 顶部栏迁移过来的信息（模式等）；放进信息栏最上面的「战斗信息」。
func set_battle_info(info: PackedStringArray) -> void:
	_battle_info = info.duplicate()
	_refresh_ui()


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
	# 文本版保留给 lines()/测试；实际卡片由 _add_hediff_table 画表格。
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
	if not unit.get_hediffs().is_empty():
		out.append("【命名】【效果】【持续时间】")
	for hediff: HediffInstance in unit.get_hediffs():
		var definition: HediffDefinition = hediff.definition
		var name_text: String = definition.display_name if definition != null else "?"
		if hediff.stacks > 1:
			name_text += " ×%d" % hediff.stacks
		var effect_text: String = definition.description if definition != null else ""
		if effect_text.is_empty():
			effect_text = "—"
		var unit_text: String = definition.duration_unit if definition != null else "回合"
		var remain: int = maxi(0, hediff.remaining_turns)
		out.append("【%s】【%s】【剩余 %d %s】" % [name_text, effect_text, remain, unit_text])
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


## 旧的逐行自绘已停用：信息栏改为卡片式（用户 2026-11-25 要求，与选人界面同一套排版）。
func _draw() -> void:
	pass


## 可点分段的标题区域（测试可据此断言「标题能被点到」）。
func header_hit_count() -> int:
	return _header_hits.size()


## 从「  ▸ 武器（2）」这类行里取回分段 id。
func _section_of(line: String) -> String:
	for section: String in SECTION_LABELS:
		if line.contains(str(SECTION_LABELS[section])):
			return section
	return ""


# ---------------------------------------------------------------- 卡片式 UI

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const CARD_BG: Color = Color(0.11, 0.15, 0.20)
const CARD_BORDER: Color = Color(0.18, 0.24, 0.31)

var _root: VBoxContainer = null
var _scroll: ScrollContainer = null
var _frame: Control = null
var _last_formula: String = ""


## 公式（BBCode）：先总公式，每一项不同颜色；下面再拉出怎么算。
func formula_text() -> String:
	return _last_formula


func _refresh_ui() -> void:
	_ensure_root()
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_build_battle_info_card()
	_build_unit_card(_current, false)
	_build_unit_card(_target, true)
	_build_preview_card()
	_fit_scroll_to_content()
	# 卡片刚重建，最小尺寸要到本帧末尾才稳定 —— 再贴一次
	_fit_scroll_to_content.call_deferred()


## 说明（用户 2026-12-06 报障）：以前这里用满屏 MarginContainer + 满屏 ScrollContainer，
## 结果「右侧整条竖带」都是 STOP，卡片下方的棋盘格点不进去、悬停白框也进不去。
## 现在改成：容器全部 IGNORE，只有**滚动区**（= 内容实际高度）是 STOP —— 点哪儿挡哪儿。
func _ensure_root() -> void:
	if _root != null:
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# 透明根：不吃点击（内容由滚动区与卡片自己接）
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = Control.new()
	_frame.name = "InfoFrame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_scroll = ScrollContainer.new()
	_scroll.name = "InfoScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_child(_scroll)
	_root = VBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ScrollContainer 的子节点按最小宽度收缩；Hediff 三列表格需要稳定展开宽度。
	_root.custom_minimum_size = Vector2(430, 0)
	_root.add_theme_constant_override("separation", 8)
	_scroll.add_child(_root)
	resized.connect(_fit_scroll_to_content)
	_fit_scroll_to_content()


## 滚动区贴住内容：宽 = 面板宽 - 左右留白（右侧让出 INFO 按钮），高 = 内容高度（不超过可用高度）。
func _fit_scroll_to_content() -> void:
	if _scroll == null or _frame == null or _root == null:
		return
	var frame_size: Vector2 = _frame.size
	if frame_size.x <= 0.0:
		frame_size = size
	var inner_width: float = maxf(200.0, frame_size.x - 10.0 - 90.0)
	var needed: float = _root.get_combined_minimum_size().y + 20.0
	var available: float = maxf(80.0, frame_size.y - 20.0)
	_scroll.position = Vector2(10.0, 10.0)
	_scroll.size = Vector2(inner_width, minf(maxf(needed, 80.0), available))


## 内容的**实际**矩形（滚轮守卫 / 测试用）：只有这块地方算「压在面板上」。
func content_global_rect() -> Rect2:
	if _scroll != null and is_instance_valid(_scroll):
		return _scroll.get_global_rect()
	return get_global_rect()


func _card(border: Color) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, border, 14, 12))
	return card


func _chip_row(texts: Array[String], colors: Array[Color]) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for index: int in texts.size():
		row.add_child(UiStyleClass.pill(texts[index], Color(0.07, 0.10, 0.14), colors[index]))
	return row


func _build_battle_info_card() -> void:
	if _battle_info.is_empty():
		return
	var card: PanelContainer = _card(CARD_BORDER)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	card.add_child(body)
	body.add_child(UiStyleClass.label("战斗信息", 13, Color(0.78, 0.85, 0.93), true))
	for line: String in _battle_info:
		body.add_child(UiStyleClass.label(line, 12, UiStyleClass.TEXT_DIM))
	_root.add_child(card)


func _build_unit_card(unit: UnitState, is_target: bool) -> void:
	if unit == null:
		return
	var accent: Color = Color("ff9d6f") if is_target else Color("73b8ff")
	var card: PanelContainer = _card(accent)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	card.add_child(body)
	body.add_child(UiStyleClass.label("选中目标" if is_target else "当前角色", 12, accent, true))
	body.add_child(UiStyleClass.label(_display_name(unit), 18, UiStyleClass.TEXT_MAIN, true))
	body.add_child(_chip_row(
		["HP %d/%d" % [unit.get_hp(), unit.get_max_hp()],
		 "WILL %d" % int(round(unit.get_will())),
		 "AP %d" % unit.get_ap(),
		 "闪避 %.0f%%" % (unit.attributes.get_final(AttributeSet.DEF) / 40.0 * 100.0),
		 "护甲 %.0f" % unit.attributes.get_final(AttributeSet.ARMOR)],
		[Color("6fe0b0"), Color("ffd479"), Color("73b8ff"), Color("ff9d6f"), Color("b9c4d4")]))
	if not is_target:
		var combos: int = unit.pending_combo_shots()
		if combos > 0:
			body.add_child(UiStyleClass.label("连击：可额外追击 %d 次（0 AP）" % combos, 11, Color("ffd479")))
	_add_section(body, SECTION_WEAPON, _weapon_lines(unit))
	_add_section(body, SECTION_EQUIP, _equipment_lines(unit))
	_add_hediff_table(body, unit)
	if _scenario != null:
		var main_weapon: WeaponState = _scenario.main_weapon_of(unit.unit_id)
		if main_weapon != null and main_weapon.definition != null and main_weapon.definition.has_effect("combo"):
			body.add_child(UiStyleClass.label("武器特效：连击（命中后可额外追击 1 次，0 AP）", 11, Color("ffd479")))
	_root.add_child(card)


func _add_section(body: VBoxContainer, section: String, lines_body: PackedStringArray) -> void:
	if lines_body.is_empty():
		return
	var collapsed: bool = is_collapsed(section)
	var header: Button = Button.new()
	header.text = "%s %s（%d）" % ["▸" if collapsed else "▾", str(SECTION_LABELS[section]), lines_body.size()]
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(0.68, 0.76, 0.86))
	header.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	header.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	header.pressed.connect(func() -> void: toggle_section(section))
	body.add_child(header)
	if collapsed:
		return
	for line: String in lines_body:
		body.add_child(UiStyleClass.label(line, 11, UiStyleClass.TEXT_DIM))


## 状态表：三列【命名】【效果】【持续时间】，每行一张浅色底条。
func _add_hediff_table(body: VBoxContainer, unit: UnitState) -> void:
	if unit == null:
		return
	var hediffs: Array[HediffInstance] = unit.get_hediffs()
	var collapsed: bool = is_collapsed(SECTION_HEDIFF)
	var header: Button = Button.new()
	header.text = "%s %s（%d）" % ["▸" if collapsed else "▾", str(SECTION_LABELS[SECTION_HEDIFF]), hediffs.size()]
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(0.68, 0.76, 0.86))
	header.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	header.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	header.pressed.connect(func() -> void: toggle_section(SECTION_HEDIFF))
	body.add_child(header)
	if collapsed:
		return
	if hediffs.is_empty():
		body.add_child(UiStyleClass.label("无", 11, UiStyleClass.TEXT_DIM))
		return
	body.add_child(_hediff_row("【命名】", "【效果】", "【持续时间】", true))
	for hediff: HediffInstance in hediffs:
		var definition: HediffDefinition = hediff.definition
		var name_text: String = definition.display_name if definition != null else "?"
		if hediff.stacks > 1:
			name_text += " ×%d" % hediff.stacks
		var effect_text: String = definition.description if definition != null else ""
		if effect_text.is_empty():
			effect_text = "—"
		var unit_text: String = definition.duration_unit if definition != null else "回合"
		var duration_text: String = "%d %s" % [maxi(0, hediff.remaining_turns), unit_text]
		body.add_child(_hediff_row("【%s】" % name_text, "【%s】" % effect_text, "【%s】" % duration_text, false))


func _hediff_row(name_text: String, effect_text: String, duration_text: String, is_header: bool) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.17, 0.96) if is_header else Color(0.07, 0.10, 0.14, 0.82)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", style)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 2)
	panel.add_child(body)
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	body.add_child(top_row)
	var name_label: Label = UiStyleClass.label(name_text, 11,
		Color(0.82, 0.90, 1.0) if is_header else UiStyleClass.TEXT_MAIN)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(name_label)
	var duration_label: Label = UiStyleClass.label(duration_text, 11,
		Color(0.68, 0.76, 0.86) if is_header else Color(0.55, 0.78, 0.95))
	duration_label.custom_minimum_size = Vector2(92, 0)
	duration_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	duration_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(duration_label)
	# 效果单独一行，保证长描述能换行，不被第三列挤掉。
	var effect_label: Label = UiStyleClass.label(effect_text, 10,
		Color(0.68, 0.76, 0.86) if is_header else UiStyleClass.TEXT_DIM)
	effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(effect_label)
	return panel


func _build_preview_card() -> void:
	if _preview == null:
		return
	var card: PanelContainer = _card(Color("ffd479"))
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	card.add_child(body)
	body.add_child(UiStyleClass.label("开火预判", 12, Color("ffd479"), true))
	if not _preview.legal:
		_last_formula = ""
		for line: String in _preview.describe():
			body.add_child(UiStyleClass.label(line, 12, Color("ff8a8a")))
		_root.add_child(card)
		return
	_last_formula = _formula_bbcode()
	var formula: RichTextLabel = RichTextLabel.new()
	formula.bbcode_enabled = true
	formula.fit_content = true
	formula.scroll_active = false
	formula.text = _last_formula
	formula.add_theme_font_size_override("normal_font_size", 12)
	body.add_child(formula)
	for line: String in _preview.describe():
		body.add_child(UiStyleClass.label(line, 11, UiStyleClass.TEXT_DIM))
	_add_section(body, SECTION_SOURCES, _preview.sources_lines())
	_root.add_child(card)


func _formula_bbcode() -> String:
	var hit: String = "[color=#73b8ff]命中率[/color]"
	var dist: String = "[color=#6fe0b0]距离系数[/color]"
	var evade: String = "[color=#ff9d6f]闪避[/color]"
	var damage: String = "[color=#ffd479]伤害[/color]"
	var eq: String = "[color=#8c96a8]=[/color]"
	var rows: PackedStringArray = []
	rows.append("%s %s %s × (1 − %s)" % [hit, eq, dist, evade])
	rows.append("    %s × (1 − %.0f%%) = [color=#73b8ff]%.1f%%[/color]" % ["%.3f" % _preview.range_multiplier, _preview.evasion * 100.0, _preview.hit_chance * 100.0])
	rows.append("%s %s 每发 %.1f × %d 发 %s [color=#ffd479]%.1f[/color]（护甲 %.1f）" % [damage, eq, _preview.damage_per_hit, _preview.shots, eq, _preview.damage_per_hit * _preview.shots, _preview.armor_snapshot])
	return "\n".join(rows)
