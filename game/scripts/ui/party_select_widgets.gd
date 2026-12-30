class_name PartySelectWidgets
extends RefCounted
## 选人/出击准备页的名单构件与配装数据助手。
## 名单卡/空槽只负责画（表现层，全部数据来自 PartyBuilder.unit_summary / 关卡数据）；
## 右侧档案内容由 party_select_detail.gd 负责。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")
const PawnPreviewClass = preload("res://scripts/ui/pawn_preview.gd")
const EmptySlotScript = preload("res://scripts/ui/party_select_empty_slot.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")

const TILE_SIZE: Vector2 = StyleClass.TILE_SIZE


static func fit_preview(preview, stage: Control) -> void:
	var rect: Rect2 = preview.pawn.canvas_rect() if preview.pawn != null else Rect2()
	var scale_factor: float = StyleClass.PREVIEW_HEIGHT / maxf(rect.size.y, 1.0)
	preview.scale = Vector2(scale_factor, scale_factor)
	preview.position = Vector2(stage.custom_minimum_size.x * 0.5, stage.custom_minimum_size.y - 4.0)


## 名单卡：右上切角淡玻璃 Button（整卡可点）+ 元素胶囊 + 旋转按钮 + 自由选人对勾位 + 小人/英文名/中文名/role。
## 返回 {tile: Button, preview: Node2D|null, rotate: Button|null, check: PanelContainer}。
static func build_tile(summary: Dictionary, config: String, on_select: Callable) -> Dictionary:
	var tile: Button = Button.new()
	tile.name = "UnitCard_" + config
	tile.set_meta("unit_config", config)
	tile.text = ""
	tile.focus_mode = Control.FOCUS_NONE
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.custom_minimum_size = TILE_SIZE
	tile.size = TILE_SIZE
	tile.add_theme_stylebox_override("normal", StyleClass.card_style(false))
	tile.add_theme_stylebox_override("hover", StyleClass.card_style(false, true))
	tile.add_theme_stylebox_override("pressed", StyleClass.card_style(true))
	tile.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	tile.pressed.connect(func() -> void: on_select.call(config))

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	tile.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body: VBoxContainer = VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 3)
	margin.add_child(body)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	body.add_child(top)
	var element: String = str(summary.get("element", ""))
	var pill: PanelContainer = UiStyleClass.kit_pill(UiStyleClass.element_name(element), Color.WHITE,
		UiStyleClass.element_icon_key(element), UiStyleClass.element_color(element))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(pill)
	var fill: Control = Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fill)

	var stage: Control = Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.custom_minimum_size = Vector2(TILE_SIZE.x - 20.0, StyleClass.STAGE_HEIGHT)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(stage)
	var preview = null
	var rotate: Button = null
	var pawn: Dictionary = summary.get("pawn", {}) as Dictionary
	if not pawn.is_empty():
		preview = PawnPreviewClass.new()
		preview.setup(pawn)
		stage.add_child(preview)
		fit_preview(preview, stage)
		rotate = _make_rotate_button()
		rotate.pressed.connect(func() -> void:
			(preview as Node2D).rotate_next()
			fit_preview(preview, stage))
		top.add_child(rotate)
	else:
		var initial: Label = StyleClass.label(unit_display_name(summary, config).substr(0, 1), 40,
			UiStyleClass.element_color(element), true)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		stage.add_child(initial)
		initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var check: PanelContainer = _make_check_badge()
	top.add_child(check)

	var en: Label = _caption(str(summary.get("name_en", config)), 9, StyleClass.KIT_INK_DIM)
	body.add_child(en)
	var cn: Label = _caption(unit_display_name(summary, config), 15, StyleClass.KIT_INK)
	cn.clip_text = true
	cn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(cn)
	var cell: Vector2i = _cell_of(summary)
	body.add_child(_caption("%s   出生 %d, %d" % [str(summary.get("role", "")), cell.x, cell.y], 10,
		StyleClass.KIT_INK_DIM))
	return {"tile": tile, "preview": preview, "rotate": rotate, "check": check}


static func _make_rotate_button() -> Button:
	var rotate: Button = Button.new()
	rotate.name = "Rotate"
	rotate.text = "↻"
	rotate.tooltip_text = "旋转 前 右 后 左"
	rotate.focus_mode = Control.FOCUS_NONE
	rotate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rotate.custom_minimum_size = Vector2(24.0, 24.0)
	rotate.size = Vector2(24.0, 24.0)
	rotate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rotate.add_theme_font_size_override("font_size", 14)
	rotate.add_theme_color_override("font_color", StyleClass.KIT_INK)
	rotate.add_theme_color_override("font_hover_color", StyleClass.GEO_ACCENT)
	rotate.add_theme_color_override("font_pressed_color", StyleClass.GEO_ACCENT)
	rotate.add_theme_stylebox_override("normal", StyleClass.rotate_style(false))
	rotate.add_theme_stylebox_override("hover", StyleClass.rotate_style(true))
	rotate.add_theme_stylebox_override("pressed", StyleClass.rotate_style(true))
	rotate.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return rotate


## 自由选人接口的对勾徽标：默认隐藏；选中后在卡片右上角显示对勾图标（kit.icon.check）。
static func _make_check_badge() -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.name = "FreeSelectCheck"
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.set_meta("free_select_check", true)
	badge.custom_minimum_size = Vector2(24.0, 24.0)
	badge.size = Vector2(24.0, 24.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", StyleClass.check_badge_style())
	var icon: TextureRect = TextureRect.new()
	icon.name = "CheckIcon"
	icon.texture = UiStyleClass.ui_texture("kit.icon.check")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = StyleClass.GEO_ACCENT
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)
	return badge


static func _caption(text: String, size: int, color: Color) -> Label:
	var label: Label = StyleClass.label(text, size, color)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size = Vector2(1.0, 0.0)
	return label


## 空槽：方角 + 右上切角虚线轮廓（人数不足整行时补齐；用户 2026-11-25 要求保留「空位」）。
static func build_empty_slot() -> Control:
	return EmptySlotScript.new()


static func unit_display_name(summary: Dictionary, config: String) -> String:
	var codex_raw: Variant = summary.get("codex", null)
	if codex_raw is Dictionary:
		var display: String = str((codex_raw as Dictionary).get("display_name", ""))
		if not display.is_empty():
			return display
	var name: String = str(summary.get("name", ""))
	return name if not name.is_empty() else config


static func _cell_of(summary: Dictionary) -> Vector2i:
	var raw: Variant = summary.get("cell", Vector2i.ZERO)
	if raw is Vector2i:
		return raw as Vector2i
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i.ZERO


# ---------------------------------------------------------------- 配装数据助手（读数据/决定可见性，不改状态）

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
		if str(grants.get("kind", "")) == "heal":
			lines.append("技能：%s    治疗 %s    次数 %s    消耗 %s AP" % [
				str(grants.get("label", grants.get("skill", ""))),
				str(grants.get("amount", "-")), str(grants.get("uses_per_battle", "-")),
				str(grants.get("ap_cost", "-"))])
		else:
			lines.append("技能：%s    次数 %s    消耗 %s AP" % [
				str(grants.get("label", grants.get("skill", ""))),
				str(grants.get("uses_per_battle", "-")), str(grants.get("ap_cost", "-"))])
			var desc: String = str(grants.get("description", ""))
			if not desc.is_empty():
				lines.append(desc)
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


## 技能条目统一成字典：字典原样返回，字符串当成 id 包一层（旧数据兼容）。
static func _normalize_skill(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw as Dictionary
	if raw is String or raw is StringName:
		var skill_id: String = str(raw)
		push_warning("PartySelectWidgets: 技能条目是 id 字符串（%s），请在数据层展开" % skill_id)
		return {"id": skill_id, "name": skill_id, "description": "", "cd": "PASSIVE", "ap": 0}
	return {}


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
