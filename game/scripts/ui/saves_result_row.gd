extends PanelContainer
class_name SavesResultRow

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const SavesSlotCardClass = preload("res://scripts/ui/saves_slot_card.gd")

## 存档检索结果的一行（纯表现；不读存档，不改状态）。
##
## 状态：默认显示「槽号 / 存档名 / 章节与时间 / 继续、改名、删除」；
## 点「改名」进入行内编辑，输入框 + 确定/取消替换名字与操作按钮。
## 回调（继续/改名/删除）由页面提供，本行不直接触达存档服务。

const ROW_SIZE: Vector2 = Vector2(426.0, 84.0)
const BUTTON_FONT_SIZE: int = 11

var slot: int = 0

var _custom_name: String = ""
var _display_name: String = ""
var _chapter: String = ""
var _stamp: String = ""
var _editing: bool = false
var _hovered: bool = false

var _on_resume: Callable
var _on_rename: Callable
var _on_delete: Callable

var _body: Control = null
var _slot_label: Label = null
var _name_label: Label = null
var _meta_label: Label = null
var _resume_button: Button = null
var _rename_button: Button = null
var _delete_button: Button = null
var _name_edit: LineEdit = null
var _confirm_button: Button = null
var _cancel_button: Button = null


func _init() -> void:
	name = "ResultRow"
	custom_minimum_size = ROW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiStyleClass.geo_row_style(false))
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	_build_ui()


## 由页面在加入 ResultList 前调用；四类数据只读本行局部，不直连 save store。
func setup(
	row: Dictionary,
	p_slot: int,
	level_title: String,
	serif_font: Font,
	on_resume: Callable,
	on_rename: Callable,
	on_delete: Callable
) -> void:
	slot = p_slot
	_custom_name = str(row.get("name", ""))
	_display_name = _custom_name if not _custom_name.is_empty() else level_title
	_chapter = str(row.get("chapter", ""))
	_stamp = SavesSlotCardClass.short_stamp(str(row.get("updated_at", "")))
	_on_resume = on_resume
	_on_rename = on_rename
	_on_delete = on_delete
	set_meta("slot", slot)
	name = "Result%02d" % slot

	if serif_font != null:
		_slot_label.add_theme_font_override("font", serif_font)
		_name_label.add_theme_font_override("font", serif_font)

	_slot_label.text = "%02d" % slot
	_name_label.text = _display_name
	_meta_label.text = _meta_text()
	_name_edit.text = _custom_name
	_refresh_mode()


func _build_ui() -> void:
	_body = Control.new()
	_body.name = "Body"
	_body.custom_minimum_size = ROW_SIZE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)

	_slot_label = _label("SlotNo", 28, UiStyleClass.GEO_ACCENT)
	_slot_label.position = Vector2(10.0, 5.0)
	_slot_label.size = Vector2(42.0, 36.0)
	_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body.add_child(_slot_label)

	_name_label = _label("NameLabel", 17, UiStyleClass.KIT_INK)
	_name_label.position = Vector2(58.0, 4.0)
	_name_label.size = Vector2(344.0, 25.0)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body.add_child(_name_label)

	_meta_label = _label("MetaLabel", 10, UiStyleClass.KIT_INK_DIM)
	_meta_label.position = Vector2(58.0, 30.0)
	_meta_label.size = Vector2(344.0, 15.0)
	_meta_label.clip_text = true
	_meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body.add_child(_meta_label)

	_resume_button = _small_button("Resume", "继续", "primary", Vector2(58.0, 47.0), Vector2(64.0, 28.0))
	_resume_button.pressed.connect(_on_resume_pressed)
	_body.add_child(_resume_button)

	_rename_button = _small_button("Rename", "改名", "secondary", Vector2(128.0, 47.0), Vector2(80.0, 28.0))
	UiStyleClass.apply_geo_button_icon(_rename_button, "kit.icon.edit", 12)
	_rename_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	_rename_button.pressed.connect(_begin_rename)
	_body.add_child(_rename_button)

	_delete_button = _small_button("Delete", "删除", "danger", Vector2(216.0, 47.0), Vector2(80.0, 28.0))
	UiStyleClass.apply_geo_button_icon(_delete_button, "kit.icon.delete", 12)
	_delete_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	_delete_button.pressed.connect(_on_delete_pressed)
	_body.add_child(_delete_button)

	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.position = Vector2(58.0, 3.0)
	_name_edit.size = Vector2(300.0, 34.0)
	_name_edit.max_length = 24
	_name_edit.placeholder_text = "新存档名"
	_name_edit.visible = false
	UiStyleClass.apply_kit_input(_name_edit)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _confirm_rename())
	_body.add_child(_name_edit)

	_confirm_button = _small_button("ConfirmRename", "确定", "primary", Vector2(58.0, 47.0), Vector2(76.0, 28.0))
	_confirm_button.visible = false
	_confirm_button.pressed.connect(_confirm_rename)
	_body.add_child(_confirm_button)

	_cancel_button = _small_button("CancelRename", "取消", "secondary", Vector2(140.0, 47.0), Vector2(76.0, 28.0))
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_cancel_rename)
	_body.add_child(_cancel_button)


func _small_button(
	node_name: String,
	text_value: String,
	kind: String,
	pos: Vector2,
	button_size: Vector2
) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text_value
	button.position = pos
	button.size = button_size
	button.custom_minimum_size = button_size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiStyleClass.apply_geo_button(button, kind)
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.add_theme_constant_override("icon_max_width", 12)
	return button


func _label(node_name: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _meta_text() -> String:
	var parts: Array[String] = []
	if not _chapter.is_empty():
		parts.append(_chapter)
	if not _stamp.is_empty():
		parts.append(_stamp)
	return "，".join(parts)


func _set_hovered(hovered: bool) -> void:
	if _hovered == hovered:
		return
	_hovered = hovered
	add_theme_stylebox_override("panel", UiStyleClass.geo_row_style(hovered))


func _refresh_mode() -> void:
	_name_edit.visible = _editing
	_confirm_button.visible = _editing
	_cancel_button.visible = _editing
	_slot_label.visible = true
	_name_label.visible = not _editing
	_meta_label.visible = not _editing
	_resume_button.visible = not _editing
	_rename_button.visible = not _editing
	_delete_button.visible = not _editing


func _begin_rename() -> void:
	if _editing:
		return
	_editing = true
	_name_edit.text = _custom_name
	_refresh_mode()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _cancel_rename() -> void:
	if not _editing:
		return
	_editing = false
	_refresh_mode()


func _confirm_rename() -> void:
	if not _editing:
		return
	if not _on_rename.is_valid():
		push_error("SavesResultRow: 缺少改名回调，槽位 %d" % slot)
		return
	var result: Variant = _on_rename.call(slot, _name_edit.text)
	if not (result is Dictionary):
		push_error("SavesResultRow: 改名回调没有返回结构化结果，槽位 %d" % slot)
		return
	if bool((result as Dictionary).get("ok", false)):
		_editing = false
	else:
		# 失败原因已由页面双通道报出；留在编辑态，让玩家能修正后重试。
		_name_edit.grab_focus()


func _on_resume_pressed() -> void:
	if _on_resume.is_valid():
		_on_resume.call(slot)
	else:
		push_error("SavesResultRow: 缺少继续回调，槽位 %d" % slot)


func _on_delete_pressed() -> void:
	if _on_delete.is_valid():
		_on_delete.call(slot)
	else:
		push_error("SavesResultRow: 缺少删除回调，槽位 %d" % slot)


func is_editing() -> bool:
	return _editing


func name_edit() -> LineEdit:
	return _name_edit


func resume_button() -> Button:
	return _resume_button


func rename_button() -> Button:
	return _rename_button


func delete_button() -> Button:
	return _delete_button


func confirm_button() -> Button:
	return _confirm_button


func cancel_button() -> Button:
	return _cancel_button


func name_label() -> Label:
	return _name_label


func meta_label() -> Label:
	return _meta_label
