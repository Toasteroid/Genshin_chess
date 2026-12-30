class_name CharacterSkillPanel
extends Panel
## 左下角角色技能面板：只显示当前单位的角色技能（名称/AP/CD/描述）。
## 点技能图标只发 skill_pressed；能不能放由 BattleIntents 用实时状态判定（A-45）。

signal skill_pressed(id: StringName)

const ROW_MIN_WIDTH: float = 360.0
const ICON_SIZE: float = 46.0
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")

var _rows: Dictionary = {}
var _buttons: Dictionary = {}
var _entries: Array[SkillCatalog.Entry] = []
var _body: VBoxContainer = null
var _title: Label = null
var _hint: Label = null
var _glass_backdrop: ColorRect = null
var _read_only: bool = false
var _empty_label: Label = null


func _ready() -> void:
	_build_shell()


func _build_shell() -> void:
	if _body != null:
		return
	add_theme_stylebox_override("panel", BattleStyleClass.character_panel_style())
	# 2026-12-27 动态大面板：透明花边 + BattleGlass 动态模糊（与底部技能条同法；固定 500×520 与 mask 1:1）
	if _glass_backdrop == null:
		var gt: Array = BattleStyleClass.dynamic_glass_textures("button.panel_character_skill")
		_glass_backdrop = BattleGlassClass.attach(self, gt[0] as Texture2D, gt[1] as Texture2D, "card", BattleStyleClass.dynamic_glass_overrides("button.panel_character_skill", "card"))
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 2026-12-27 第 6 批：装饰面板九宫格边饰带 35px → 内容再内缩（左右 34 保持 ROW_MIN_WIDTH 360 可容），文字落在玻璃内区
	margin.add_theme_constant_override("margin_left", 70)
	margin.add_theme_constant_override("margin_right", 70)
	margin.add_theme_constant_override("margin_top", 60)
	margin.add_theme_constant_override("margin_bottom", 54)
	add_child(margin)
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	_title = Label.new()
	_title.text = "角色技能"
	BattleStyleClass.apply_character_panel_title(_title)
	root.add_child(_title)
	_hint = Label.new()
	BattleStyleClass.apply_character_panel_hint(_hint)
	root.add_child(_hint)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)


func refresh(actor: UnitState, entries: Array[SkillCatalog.Entry],
		main_weapon: WeaponState, side_weapon: WeaponState,
		allies: Array = [], door_adjacent: bool = false, door_open: bool = false) -> void:
	_read_only = false
	_prepare("角色技能", "当前单位的角色技能", entries)
	if actor == null:
		_hint.text = "没有可操作单位"
		return
	if _entries.is_empty():
		_add_empty("该角色没有角色技能")
		return
	for entry: SkillCatalog.Entry in _entries:
		var row: PanelContainer = _build_row(entry, actor, main_weapon, side_weapon,
			allies, door_adjacent, door_open)
		_body.add_child(row)
		_rows[entry.id] = row


## 查看单位模式：只读展示被查看单位的技能（按钮全部禁用、不发射 skill_pressed）。
## 无技能时显示空态「该单位没有可查看的技能」并保留单位名在标题里。
func show_inspect(actor: UnitState, entries: Array[SkillCatalog.Entry], display_name: String = "") -> void:
	_read_only = true
	var title_text: String = "查看单位" if display_name.is_empty() else "查看单位：%s" % display_name
	_prepare(title_text, "只读查看（不可施放）", entries)
	if _entries.is_empty():
		_add_empty("该单位没有可查看的技能")
		return
	for entry: SkillCatalog.Entry in _entries:
		var row: PanelContainer = _build_row(entry, actor, null, null, [], false, false)
		_body.add_child(row)
		_rows[entry.id] = row


## 查看单位模式：已进入查看模式但尚未点选单位时的占位空态。
func show_inspect_placeholder() -> void:
	_read_only = true
	var none: Array[SkillCatalog.Entry] = []
	_prepare("查看单位", "只读查看（不可施放）", none)
	_add_empty("尚未选择查看单位：点击棋盘上的任意单位")


func _prepare(title_text: String, hint_text: String, entries: Array[SkillCatalog.Entry]) -> void:
	_build_shell()
	_entries = entries.duplicate()
	_rows.clear()
	_buttons.clear()
	_empty_label = null
	for child: Node in _body.get_children():
		child.queue_free()
	_title.text = title_text
	_hint.text = hint_text


func _add_empty(text: String) -> void:
	var empty: Label = Label.new()
	empty.text = text
	BattleStyleClass.apply_character_panel_empty(empty)
	_body.add_child(empty)
	_empty_label = empty


func _build_row(entry: SkillCatalog.Entry, actor: UnitState,
		main_weapon: WeaponState, side_weapon: WeaponState,
		allies: Array, door_adjacent: bool, door_open: bool) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.add_theme_stylebox_override("panel", BattleStyleClass.character_row_style())
	row.custom_minimum_size = Vector2(ROW_MIN_WIDTH, 0)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)

	var icon_button: Button = Button.new()
	BattleStyleClass.apply_skill_row_button(icon_button)
	icon_button.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if ResourceLoader.exists(entry.icon_path):
		icon_button.icon = load(entry.icon_path)
		icon_button.expand_icon = true
	icon_button.tooltip_text = entry.label
	if _read_only:
		icon_button.disabled = true
		icon_button.focus_mode = Control.FOCUS_NONE
	else:
		icon_button.pressed.connect(func() -> void: skill_pressed.emit(entry.id))
	h.add_child(icon_button)
	_buttons[entry.id] = icon_button

	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	h.add_child(text)
	var name_label: Label = Label.new()
	name_label.text = entry.label
	BattleStyleClass.apply_skill_row_name(name_label)
	text.add_child(name_label)
	var skill: CharacterSkill = entry.character_skill
	var meta: Label = Label.new()
	var meta_text: String = ""
	if skill != null:
		meta_text = "AP %d，CD %d" % [skill.ap_cost, skill.cd]
	BattleStyleClass.apply_skill_row_meta(meta)
	text.add_child(meta)
	var is_passive: bool = entry.kind == &"passive"
	var state: Dictionary = {"enabled": false, "reason": ""}
	if is_passive:
		# 被动技能只展示、不可点击（用户 2026-12-05：帕拉萨提三个技能都是 passive，
		# 面板原来只列主动技能 -> 点开角色面板「什么都没有」）
		meta_text = "被动"
		icon_button.disabled = true
		icon_button.focus_mode = Control.FOCUS_NONE
		if skill != null:
			icon_button.tooltip_text = "%s（被动）\n%s" % [entry.label, skill.description]
	elif _read_only:
		# 查看模式：只读展示 AP/CD/描述，不计算/不显示可用性原因
		meta_text = "AP %d，CD %d" % [skill.ap_cost, skill.cd] if skill != null else ""
		if skill != null:
			icon_button.tooltip_text = "%s（只读查看）\n%s" % [entry.label, skill.description]
	else:
		state = SkillCatalog.availability_of(
			entry, actor, main_weapon, side_weapon, allies, door_adjacent, door_open)
	var enabled: bool = bool(state.get("enabled", false))
	var reason: String = str(state.get("reason", ""))
	if not reason.is_empty():
		meta.text = "%s，%s" % [meta_text, reason]
	else:
		meta.text = meta_text
	if not enabled and not is_passive and not _read_only:
		icon_button.modulate = BattleStyleClass.SKILL_ROW_DISABLED_ICON_MODULATE
		name_label.modulate = BattleStyleClass.SKILL_ROW_DISABLED_NAME_MODULATE
	var desc: Label = Label.new()
	desc.text = skill.description if skill != null else ""
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(280.0, 0)
	BattleStyleClass.apply_skill_row_desc(desc)
	text.add_child(desc)
	if skill != null and not skill.quote.is_empty():
		desc.tooltip_text = skill.quote
	return row


func entry_of(id: StringName) -> SkillCatalog.Entry:
	for entry: SkillCatalog.Entry in _entries:
		if entry.id == id:
			return entry
	return null


func row_of(id: StringName) -> PanelContainer:
	return _rows.get(id, null)


func button_of(id: StringName) -> Button:
	return _buttons.get(id, null)


func visible_entries() -> Array[SkillCatalog.Entry]:
	return _entries.duplicate()


func is_read_only() -> bool:
	return _read_only


func title_text() -> String:
	return _title.text if _title != null else ""


func hint_text() -> String:
	return _hint.text if _hint != null else ""


func empty_text() -> String:
	return _empty_label.text if _empty_label != null and is_instance_valid(_empty_label) else ""

