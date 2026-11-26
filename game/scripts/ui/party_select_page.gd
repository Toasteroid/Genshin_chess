extends Control
## P2 选人界面（妖精村第一关）：阿廖莎自动锁定 + 沃雅妮莎必选，两人都展示技能与武器。
## 样式全部用 StyleBoxFlat 画（圆角、深色半透明、元素色描边），不使用默认灰色边框。

const PartyBuilderClass = preload("res://scripts/core/party_builder.gd")
const SaveDataClass = preload("res://scripts/core/save_data.gd")
const SaveStoreClass = preload("res://scripts/core/save_store.gd")
const BattleRequestClass = preload("res://scripts/core/battle_request.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

const LEVEL_PATH: String = "res://data/battles/fairy_village_01.json"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const PAGE_BG_TOP: Color = Color("0b1219")
const PAGE_BG_BOTTOM: Color = Color("102028")
const CARD_BG: Color = Color("141d27")

var _builder = PartyBuilderClass.new()
var _weapons: Dictionary = {}
var _status: Label = null
var _launch_button: Button = null


func _ready() -> void:
	_build_background()
	if not _builder.prepare_from_file(LEVEL_PATH):
		_show_fatal("关卡数据有问题：" + "; ".join(_builder.errors))
		return
	_build_layout()


func _build_background() -> void:
	var backdrop: GradientTexture2D = GradientTexture2D.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, PAGE_BG_TOP)
	gradient.set_color(1, PAGE_BG_BOTTOM)
	backdrop.gradient = gradient
	var rect: TextureRect = TextureRect.new()
	rect.texture = backdrop
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(rect)


func _build_layout() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(_make_header())
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(top_spacer)
	var cards: HBoxContainer = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 20)
	var selector := HBoxContainer.new()
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.alignment = BoxContainer.ALIGNMENT_CENTER
	selector.add_theme_constant_override("separation", 20)
	cards.add_child(selector)
	for config: String in _builder.required_units:
		selector.add_child(_make_unit_card(config))
	column.add_child(cards)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	column.add_child(_make_footer())


func _make_header() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var text_column: VBoxContainer = VBoxContainer.new()
	text_column.add_theme_constant_override("separation", 4)
	text_column.add_child(UiStyleClass.label("妖精村 出击准备", 34, UiStyleClass.TEXT_MAIN, true))
	text_column.add_child(UiStyleClass.label("第 1 关 新手关   击退三波愚人众", 14, UiStyleClass.TEXT_DIM))
	row.add_child(text_column)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var chip: PanelContainer = UiStyleClass.pill("两人均已锁定", Color("2a3a4a"))
	row.add_child(chip)
	return row


func _make_unit_card(config: String) -> Control:
	var summary: Dictionary = _builder.unit_summary(config)
	var element: String = str(summary.get("element", ""))
	var accent: Color = UiStyleClass.element_color(element)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(470, 600)
	panel.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, accent))
	panel.set_meta("unit_config", config)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var element_chip: PanelContainer = UiStyleClass.pill(UiStyleClass.element_name(element), UiStyleClass.with_alpha(accent, 0.18), accent)
	header.add_child(element_chip)
	header.add_child(UiStyleClass.label(str(summary.get("name", config)), 22, UiStyleClass.TEXT_MAIN, true))
	var role: Label = UiStyleClass.label(str(summary.get("role", "")), 12, UiStyleClass.TEXT_DIM)
	role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(role)
	body.add_child(header)

	body.add_child(_make_stats(summary))
	body.add_child(_make_weapon_row(config))
	var skills_title: Label = UiStyleClass.label("技能", 12, UiStyleClass.TEXT_DIM)
	body.add_child(skills_title)
	for skill: Dictionary in summary.get("skills", []):
		body.add_child(_make_skill_row(skill, accent))
	var cell: Vector2i = summary.get("cell", Vector2i.ZERO)
	body.add_child(UiStyleClass.label("出生位置 %d, %d" % [cell.x, cell.y], 12, UiStyleClass.TEXT_DIM))
	if _builder.auto_units.has(config):
		body.add_child(UiStyleClass.pill("系统自动加入", UiStyleClass.with_alpha(accent, 0.14), accent))
	return panel


func _make_stats(summary: Dictionary) -> Control:
	var level1: Dictionary = summary.get("level1", {})
	var level2: Dictionary = summary.get("level2", {})
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	for entry: Array in [["HP", level1.get("HP", 0)], ["SPEED", level1.get("SPEED", 0)], ["SHOOT", level1.get("SHOOT", 0)],
		["STRIKE", level1.get("STRIKE", 0)], ["WILL", level1.get("WILL", 0)], ["MOTIVE", level1.get("MOTIVE", 0)],
		["DEF", level2.get("DEF", 0)]]:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		cell.add_child(UiStyleClass.label(str(entry[0]), 10, UiStyleClass.TEXT_DIM))
		cell.add_child(UiStyleClass.label(str(entry[1]), 16, UiStyleClass.TEXT_MAIN))
		grid.add_child(cell)
	return grid


func _make_weapon_row(config: String) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiStyleClass.label("主武器", 12, UiStyleClass.TEXT_DIM))
	var picker: OptionButton = OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("0f1a24"), Color("3a4a5c"), 8, 10))
	picker.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("122231"), UiStyleClass.ACCENT, 8, 10))
	picker.add_theme_color_override("font_color", UiStyleClass.TEXT_MAIN)
	var selected_weapon: String = _builder.default_weapon_of(config)
	var index: int = 0
	for weapon: String in _weapon_ids():
		picker.add_item(_weapon_display(weapon))
		picker.set_item_metadata(index, weapon)
		if weapon == selected_weapon:
			picker.select(index)
		index += 1
	_weapons[config] = selected_weapon
	picker.item_selected.connect(func(selected_index: int) -> void:
		var weapon: String = str(picker.get_item_metadata(selected_index))
		_weapons[config] = weapon
		_refresh_status())
	row.add_child(picker)
	return row


func _make_skill_row(skill: Dictionary, accent: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var icon_path: String = str(skill.get("icon", ""))
	if icon_path.begins_with("res://") and ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	row.add_child(icon)
	var text_column: VBoxContainer = VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 2)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.add_child(UiStyleClass.label(str(skill.get("name", "")), 14, UiStyleClass.TEXT_MAIN, true))
	var cd: Variant = skill.get("cd", "PASSIVE")
	var ap: Variant = skill.get("ap", 0)
	title_row.add_child(UiStyleClass.pill("CD " + str(cd), UiStyleClass.with_alpha(accent, 0.12), accent))
	title_row.add_child(UiStyleClass.pill(_ap_text(ap), Color("1b2735"), UiStyleClass.TEXT_DIM))
	text_column.add_child(title_row)
	var description: Label = UiStyleClass.label(str(skill.get("description", "")), 11, UiStyleClass.TEXT_DIM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(320, 0)
	text_column.add_child(description)
	row.add_child(text_column)
	return row


func _make_footer() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_status = UiStyleClass.label("", 13, UiStyleClass.TEXT_DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	var back: Button = Button.new()
	back.text = "返回"
	back.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	back.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), UiStyleClass.ACCENT, 10, 14))
	back.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	row.add_child(back)
	_launch_button = Button.new()
	_launch_button.text = "出击"
	_launch_button.custom_minimum_size = Vector2(180, 52)
	_launch_button.add_theme_stylebox_override("normal", UiStyleClass.panel_style(UiStyleClass.ACCENT, UiStyleClass.ACCENT, 12, 16))
	_launch_button.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("4a90ff"), Color("7fb4ff"), 12, 16))
	_launch_button.add_theme_color_override("font_color", Color.WHITE)
	_launch_button.add_theme_font_size_override("font_size", 20)
	_launch_button.pressed.connect(_on_launch_pressed)
	row.add_child(_launch_button)
	_refresh_status()
	return row


func _on_launch_pressed() -> void:
	var result: Dictionary = _write_save_and_request()
	if not bool(result.get("ok", false)):
		_set_status(str(result.get("reason", "")), Color("ff8a8a"))
		return
	get_tree().change_scene_to_file(BATTLE_SCENE)


## 写存档 + 设置战斗请求；成功返回 {ok: true}，失败返回 {ok: false, reason}。
func _write_save_and_request() -> Dictionary:
	var party: Array[Dictionary] = _builder.build_party(_weapons)
	if not _builder.errors.is_empty():
		return {"ok": false, "reason": "不能出击：" + "; ".join(_builder.errors)}
	var save = SaveDataClass.new()
	save.slot = 1
	save.level_id = _builder.level.id
	save.map_path = _builder.level.map_res
	save.seed = _builder.level.seed
	for member: Dictionary in party:
		if not save.add_party_member(str(member["config"]), str(member["main_weapon"]), member["cell"]):
			return {"ok": false, "reason": "存档写入失败：" + save.last_error()}
	var store = SaveStoreClass.new()
	var result: Dictionary = store.save(save)
	if not bool(result.get("ok", false)):
		return {"ok": false, "reason": "存档写入失败：" + str(result.get("reason", ""))}
	BattleRequestClass.set_pending(_builder.level.id, _builder.level.map_res, party)
	return {"ok": true, "reason": ""}


func _ap_text(ap: Variant) -> String:
	if ap is Array:
		var parts: PackedStringArray = []
		for value: Variant in ap:
			parts.append(str(value))
		return "AP " + " 或 ".join(parts)
	return "AP " + str(ap)


func _refresh_status() -> void:
	_set_status("队伍 2 人   武器已就绪", UiStyleClass.TEXT_DIM)


func _set_status(text: String, color: Color) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", color)


func _show_fatal(message: String) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER)
	add_child(column)
	column.add_child(UiStyleClass.label(message, 16, Color("ff8a8a")))


func _weapon_ids() -> Array[String]:
	var ids: Array[String] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons/_index.json"))
	if parsed is Dictionary:
		for file: Variant in parsed.get("files", []):
			ids.append(str(file).trim_suffix(".json"))
	ids.sort()
	return ids


func _weapon_display(id: String) -> String:
	var path: String = "res://data/weapons/%s.json" % id
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var name: String = str(parsed.get("display_name", parsed.get("name", "")))
			if not name.is_empty():
				return name
	return id


