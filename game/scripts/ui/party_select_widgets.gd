class_name PartySelectWidgets
extends RefCounted
## 选人界面的两个构件：左侧小人卡（可旋转）、右侧详情面板。
## 数据全部来自 PartyBuilder 的 unit_summary()，这里只负责画。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const PawnPreviewClass = preload("res://scripts/ui/pawn_preview.gd")
const DashedFrameScript = preload("res://scripts/ui/dashed_frame.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")

const CARD_BG: Color = Color("141d27")
const TILE_SIZE: Vector2 = Vector2(208, 248)
const PREVIEW_HEIGHT: float = 132.0


static func fit_preview(preview, stage: Control) -> void:
	var rect: Rect2 = preview.pawn.canvas_rect() if preview.pawn != null else Rect2()
	var scale_factor: float = PREVIEW_HEIGHT / maxf(rect.size.y, 1.0)
	preview.scale = Vector2(scale_factor, scale_factor)
	preview.position = Vector2(stage.custom_minimum_size.x * 0.5, stage.custom_minimum_size.y - 8)


## 小人卡：小人 + 英文名 + 中文名 + 右上角旋转按钮。返回 {tile, preview, rotate}。
static func build_tile(
	summary: Dictionary,
	config: String,
	on_select: Callable,
	show_spawn: bool = true,
	force_avatar: bool = false
) -> Dictionary:
	var accent: Color = UiStyleClass.element_color(str(summary.get("element", "")))
	var tile: PanelContainer = PanelContainer.new()
	tile.custom_minimum_size = TILE_SIZE
	tile.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, Color("2a3a4a"), 16, 12))
	tile.set_meta("unit_config", config)
	# 用一层全尺寸透明 Button 接点击：卡片里 VBox/Stage/Label 会吃掉鼠标事件，
	# 直接连 PanelContainer.gui_input 在真实鼠标下收不到（用户报了三次的「点小人没反应」）。
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hit.pressed.connect(func() -> void: on_select.call(config))
	tile.add_child(hit)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(body)
	var stage: Control = Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.custom_minimum_size = Vector2(TILE_SIZE.x - 24, PREVIEW_HEIGHT + 20)
	body.add_child(stage)
	var preview = null
	var rotate: Button = null
	var pawn: Dictionary = summary.get("pawn", {}) as Dictionary
	if not force_avatar and not pawn.is_empty():
		preview = PawnPreviewClass.new()
		preview.setup(pawn)
		stage.add_child(preview)
		fit_preview(preview, stage)
		rotate = Button.new()
		rotate.text = "↻"
		rotate.tooltip_text = "旋转 前 右 后 左"
		rotate.custom_minimum_size = Vector2(30, 30)
		rotate.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("0f1a24"), accent, 999, 4))
		rotate.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("152435"), accent, 999, 4))
		rotate.add_theme_color_override("font_color", UiStyleClass.TEXT_MAIN)
		rotate.position = Vector2(stage.custom_minimum_size.x - 34, 0)
		stage.add_child(rotate)
	else:
		_build_avatar_fallback(stage, summary, accent)
	body.add_child(UiStyleClass.label(str(summary.get("name_en", config)), 11, UiStyleClass.TEXT_DIM))
	body.add_child(UiStyleClass.label(str(summary.get("name", config)), 15, UiStyleClass.TEXT_MAIN, true))
	var cell_raw: Variant = summary.get("cell", Vector2i.ZERO)
	var cell: Vector2i = Vector2i.ZERO
	if cell_raw is Vector2i:
		cell = cell_raw
	elif cell_raw is Array and (cell_raw as Array).size() == 2:
		cell = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
	if show_spawn:
		body.add_child(UiStyleClass.label("%s   出生 %d, %d" % [str(summary.get("role", "")), cell.x, cell.y], 10, UiStyleClass.TEXT_DIM))
	else:
		body.add_child(UiStyleClass.label(str(summary.get("role", "")), 10, UiStyleClass.TEXT_DIM))
	return {"tile": tile, "preview": preview, "rotate": rotate}


## 没有小人素材的图鉴条目（NPC 文档条目/敌方单位）：用圆形头像或名字首字占位。
static func _build_avatar_fallback(stage: Control, summary: Dictionary, accent: Color) -> void:
	var avatar_key: String = str(summary.get("avatar", ""))
	var avatar_path: String = "res://assets/ui/avatar/avatar_circle/%s.png" % avatar_key
	if not avatar_key.is_empty() and ResourceLoader.exists(avatar_path):
		var tex: TextureRect = TextureRect.new()
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.texture = load(avatar_path) as Texture2D
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(tex)
		return
	var initial: Label = UiStyleClass.label(str(summary.get("name", "?")).substr(0, 1), 54, accent, true)
	initial.set_anchors_preset(Control.PRESET_FULL_RECT)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(initial)


## 空槽位（本关人数不足 4 的倍数时补到整行；用户 2026-11-25 要求）
static func build_empty_slot() -> Control:
	var slot: PanelContainer = PanelContainer.new()
	slot.custom_minimum_size = TILE_SIZE
	slot.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	slot.set_meta("empty_slot", true)
	var frame = DashedFrameScript.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(frame)
	var center: CenterContainer = CenterContainer.new()
	slot.add_child(center)
	center.add_child(UiStyleClass.label("空位", 12, Color(0.35, 0.43, 0.52)))
	return slot


## 详情面板内容（会先清空 container 自己的子节点）
static func fill_detail(
	container: VBoxContainer,
	summary: Dictionary,
	builder,
	config: String,
	on_weapon_changed: Callable,
	show_loadout: bool = true,
	loadout: Dictionary = {}
) -> void:
	# 立即摘下并释放：queue_free 是延迟的，快速切换页签时旧面板还挂在树上会堆积、卡顿
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var accent: Color = UiStyleClass.element_color(str(summary.get("element", "")))
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(UiStyleClass.pill(UiStyleClass.element_name(str(summary.get("element", ""))), UiStyleClass.with_alpha(accent, 0.18), accent))
	header.add_child(UiStyleClass.label(str(summary.get("name", config)), 24, UiStyleClass.TEXT_MAIN, true))
	container.add_child(header)
	container.add_child(UiStyleClass.label(str(summary.get("name_en", "")), 12, UiStyleClass.TEXT_DIM))
	container.add_child(_make_stats(summary))
	var picked: Dictionary = loadout if not loadout.is_empty() else (summary.get("loadout", {}) as Dictionary)
	if show_loadout and builder != null:
		container.add_child(_make_loadout_rows(builder, config, picked, on_weapon_changed))
	container.add_child(UiStyleClass.label("技能", 12, UiStyleClass.TEXT_DIM))
	var skills: Array = summary.get("skills", []) as Array
	if skills.is_empty():
		container.add_child(UiStyleClass.label("（暂无技能）", 12, UiStyleClass.TEXT_DIM))
	else:
		for raw_skill: Variant in skills:
			# 技能条目正常是字典；万一数据退回「技能 id 字符串」也不能把整个页面炸掉
			# （真机：fill_detail: Trying to assign value of type 'String' to type 'Dictionary'）
			var skill: Dictionary = _normalize_skill(raw_skill)
			if skill.is_empty():
				continue
			container.add_child(_make_skill_row(skill, accent))
	if show_loadout:
		container.add_child(_make_loadout_tabs(picked))
		var cell: Vector2i = summary.get("cell", Vector2i.ZERO)
		container.add_child(UiStyleClass.label("出生位置 %d, %d" % [cell.x, cell.y], 12, UiStyleClass.TEXT_DIM))
		if builder != null and builder.auto_units.has(config):
			container.add_child(UiStyleClass.pill("系统自动加入", UiStyleClass.with_alpha(accent, 0.14), accent))


static func _make_stats(summary: Dictionary) -> Control:
	var level1: Dictionary = summary.get("level1", {})
	var level2: Dictionary = summary.get("level2", {})
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 6)
	for entry: Array in [["HP", level1.get("HP", 0)], ["SPEED", level1.get("SPEED", 0)], ["SHOOT", level1.get("SHOOT", 0)],
		["STRIKE", level1.get("STRIKE", 0)], ["WILL", level1.get("WILL", 0)], ["MOTIVE", level1.get("MOTIVE", 0)],
		["DEF", level2.get("DEF", 0)]]:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		cell.add_child(UiStyleClass.label(str(entry[0]), 10, UiStyleClass.TEXT_DIM))
		cell.add_child(UiStyleClass.label(str(entry[1]), 17, UiStyleClass.TEXT_MAIN))
		grid.add_child(cell)
	return grid


static func _make_weapon_row(builder, config: String, on_weapon_changed: Callable) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiStyleClass.label("主武器", 12, UiStyleClass.TEXT_DIM))
	var picker: OptionButton = OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("0f1a24"), Color("3a4a5c"), 8, 10))
	picker.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("122231"), UiStyleClass.ACCENT, 8, 10))
	picker.add_theme_color_override("font_color", UiStyleClass.TEXT_MAIN)
	picker.add_theme_stylebox_override("pressed", UiStyleClass.panel_style(Color("122231"), UiStyleClass.ACCENT, 8, 10))
	picker.add_theme_stylebox_override("focus", UiStyleClass.panel_style(Color.TRANSPARENT, UiStyleClass.ACCENT, 8, 0))
	picker.add_theme_stylebox_override("disabled", UiStyleClass.panel_style(Color("0f1a24"), Color("2a3a4a"), 8, 10))
	var popup: PopupMenu = picker.get_popup()
	var popup_theme: Theme = Theme.new()
	popup_theme.set_stylebox("panel", "PopupMenu", UiStyleClass.panel_style(Color("101c28"), UiStyleClass.ACCENT, 10, 8))
	popup_theme.set_color("font_color", "PopupMenu", UiStyleClass.TEXT_MAIN)
	popup_theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	popup_theme.set_color("font_accelerator_color", "PopupMenu", UiStyleClass.TEXT_DIM)
	popup_theme.set_stylebox("hover", "PopupMenu", UiStyleClass.panel_style(Color("1b3350"), Color.TRANSPARENT, 8, 8))
	popup_theme.set_constant("v_separation", "PopupMenu", 6)
	popup.theme = popup_theme
	var selected_weapon: String = builder.default_weapon_of(config)
	var index: int = 0
	for weapon: String in weapon_ids():
		picker.add_item(weapon_display(weapon))
		picker.set_item_metadata(index, weapon)
		if weapon == selected_weapon:
			picker.select(index)
		index += 1
	picker.item_selected.connect(func(selected_index: int) -> void:
		on_weapon_changed.call(config, str(picker.get_item_metadata(selected_index))))
	row.add_child(picker)
	return row


## 四个下拉框：主武器 / 副武器 / 护甲 / 小道具（后三者允许“无”）。
static func _make_loadout_rows(builder, config: String, loadout: Dictionary, on_changed: Callable) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(UiStyleClass.label("装备", 12, UiStyleClass.TEXT_DIM))
	var specs: Array = [
		["main", "主武器", weapon_ids()],
		["side", "副武器", [""] + weapon_ids()],
		["armor", "护甲", [""] + equipment_ids("armor")],
		["gear", "小道具", [""] + equipment_ids("gear")],
	]
	for spec: Array in specs:
		var slot: String = str(spec[0])
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var label: Label = UiStyleClass.label(str(spec[1]), 12, UiStyleClass.TEXT_DIM)
		label.custom_minimum_size = Vector2(64, 0)
		row.add_child(label)
		var picker: OptionButton = OptionButton.new()
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_picker(picker)
		var ids: Array = spec[2] as Array
		var selected_id: String = str(loadout.get(slot, ""))
		var selected_index: int = 0
		for index: int in ids.size():
			var id: String = str(ids[index])
			picker.add_item("无" if id.is_empty() else display_name_of(slot, id))
			picker.set_item_metadata(index, id)
			if id == selected_id:
				selected_index = index
		if ids.size() > 0:
			picker.select(selected_index)
		picker.item_selected.connect(func(index: int) -> void:
			on_changed.call(config, slot, str(picker.get_item_metadata(index))))
		row.add_child(picker)
		box.add_child(row)
	return box


static func _make_loadout_tabs(loadout: Dictionary) -> Control:
	var tabs: TabContainer = TabContainer.new()
	tabs.custom_minimum_size = Vector2(0, 150)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var specs: Array = [
		["main", "主武器"],
		["side", "副武器"],
		["armor", "护甲"],
		["gear", "小道具"],
	]
	for spec: Array in specs:
		var slot: String = str(spec[0])
		var panel: VBoxContainer = VBoxContainer.new()
		panel.name = str(spec[1])
		panel.add_theme_constant_override("separation", 4)
		var id: String = str(loadout.get(slot, ""))
		var text: String = "无" if id.is_empty() else (
			weapon_info_text(id) if slot in ["main", "side"] else equipment_info_text(id))
		var label: Label = UiStyleClass.label(text, 11, UiStyleClass.TEXT_DIM)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.add_child(label)
		tabs.add_child(panel)
		tabs.set_tab_title(tabs.get_tab_count() - 1, str(spec[1]))
	return tabs


static func _style_picker(picker: OptionButton) -> void:
	picker.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("0f1a24"), Color("3a4a5c"), 8, 10))
	picker.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("122231"), UiStyleClass.ACCENT, 8, 10))
	picker.add_theme_color_override("font_color", UiStyleClass.TEXT_MAIN)
	picker.add_theme_stylebox_override("pressed", UiStyleClass.panel_style(Color("122231"), UiStyleClass.ACCENT, 8, 10))
	picker.add_theme_stylebox_override("focus", UiStyleClass.panel_style(Color.TRANSPARENT, UiStyleClass.ACCENT, 8, 0))
	picker.add_theme_stylebox_override("disabled", UiStyleClass.panel_style(Color("0f1a24"), Color("2a3a4a"), 8, 10))
	var popup: PopupMenu = picker.get_popup()
	var popup_theme: Theme = Theme.new()
	popup_theme.set_stylebox("panel", "PopupMenu", UiStyleClass.panel_style(Color("101c28"), UiStyleClass.ACCENT, 10, 8))
	popup_theme.set_color("font_color", "PopupMenu", UiStyleClass.TEXT_MAIN)
	popup_theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	popup_theme.set_stylebox("hover", "PopupMenu", UiStyleClass.panel_style(Color("1b3350"), Color.TRANSPARENT, 8, 8))
	popup.theme = popup_theme


static func display_name_of(slot: String, id: String) -> String:
	if slot in ["main", "side"]:
		return weapon_display(id)
	var data: Dictionary = _read_json("res://data/equipments/%s.json" % id)
	return str(data.get("label", id))


static func weapon_info_text(id: String) -> String:
	var data: Dictionary = _read_json("res://data/weapons/%s.json" % id)
	if data.is_empty():
		return "（未找到武器 %s）" % id
	var lines: PackedStringArray = []
	lines.append("%s（%s）" % [str(data.get("name", id)), str(data.get("kind", ""))])
	lines.append("伤害 %s    射程 %s    弹匣 %s    连发 %s" % [
		str(data.get("attack", "-")), str(data.get("max_range", "-")),
		str(data.get("ammo_cap", "-")), str(data.get("burst", "-"))])
	if "def_pen" in data:
		lines.append("穿甲 %.0f%%" % (float(data.get("def_pen", 0.0)) * 100.0))
	return "\n".join(lines)


static func equipment_info_text(id: String) -> String:
	var data: Dictionary = _read_json("res://data/equipments/%s.json" % id)
	if data.is_empty():
		return "（未找到装备 %s）" % id
	var lines: PackedStringArray = [str(data.get("label", id))]
	for section: String in ["flat", "percent", "multiply"]:
		var values: Dictionary = data.get(section, {}) as Dictionary
		if not values.is_empty():
			lines.append("%s：%s" % [section, str(values)])
	var grants: Dictionary = data.get("grants", {}) as Dictionary
	if not grants.is_empty():
		lines.append("技能：%s    治疗 %s    次数 %s    消耗 %s AP" % [
			str(grants.get("label", grants.get("skill", ""))),
			str(grants.get("amount", "-")), str(grants.get("uses_per_battle", "-")),
			str(grants.get("ap_cost", "-"))])
	return "\n".join(lines)


static func equipment_ids(slot: String) -> Array[String]:
	var out: Array[String] = []
	var index: Dictionary = _read_json("res://data/equipments/_index.json")
	for raw: Variant in (index.get("ids", []) as Array):
		var id: String = str(raw)
		var data: Dictionary = _read_json("res://data/equipments/%s.json" % id)
		if str(data.get("slot", "")) == slot and _item_available(data):
			out.append(id)
	out.sort()
	return out


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## 技能条目统一成字典：字典原样返回，字符串当成 id 包一层
static func _normalize_skill(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw as Dictionary
	if raw is String or raw is StringName:
		var skill_id: String = str(raw)
		push_warning("PartySelectWidgets: 技能条目是 id 字符串（%s），请在数据层展开" % skill_id)
		return {"id": skill_id, "name": skill_id, "description": "", "cd": "PASSIVE", "ap": 0}
	return {}


static func _make_skill_row(skill: Dictionary, accent: Color) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2(40, 40)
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
	var cd_value: String = str(skill.get("cd", "PASSIVE"))
	var cd_text: String = "被动" if cd_value.to_upper() == "PASSIVE" else "CD " + cd_value
	title_row.add_child(UiStyleClass.pill(cd_text, UiStyleClass.with_alpha(accent, 0.12), accent))
	title_row.add_child(UiStyleClass.pill(ap_text(skill.get("ap", 0)), Color("1b2735"), UiStyleClass.TEXT_DIM))
	text_column.add_child(title_row)
	var description: Label = UiStyleClass.label(str(skill.get("description", "")), 11, UiStyleClass.TEXT_DIM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(380, 0)
	text_column.add_child(description)
	row.add_child(text_column)
	return row


static func ap_text(ap: Variant) -> String:
	if str(ap).to_upper() == "PASSIVE":
		return "被动"
	if ap is Array:
		var parts: PackedStringArray = []
		for value: Variant in ap:
			parts.append(str(value))
		return "AP " + " 或 ".join(parts)
	return "AP " + str(ap)


## 开发者模式专属物品（data 里 dev_only=true）：仅 DevMode 开启时可出现在配装列表；关闭时隐藏。
static func _item_available(data: Dictionary) -> bool:
	return not bool(data.get("dev_only", false)) or DevModeClass.is_enabled()


static func weapon_ids() -> Array[String]:
	var ids: Array[String] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons/_index.json"))
	if parsed is Dictionary:
		for file: Variant in parsed.get("files", []):
			var id: String = str(file).trim_suffix(".json")
			var data: Dictionary = _read_json("res://data/weapons/%s.json" % id)
			if _item_available(data):
				ids.append(id)
	ids.sort()
	return ids


static func weapon_display(id: String) -> String:
	var path: String = "res://data/weapons/%s.json" % id
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var name: String = str(parsed.get("display_name", parsed.get("name", "")))
			if not name.is_empty():
				return name
	return id
