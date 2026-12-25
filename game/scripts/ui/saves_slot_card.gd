extends Button
class_name SavesSlotCard

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

## 继续游戏页的存档槽卡（纯表现；不读 store、不发请求）。
##
## 一个按钮 = 一张槽位卡：背景由 kit.save_slot 四态整图提供；槽号、名字、章节、时间
## 由本类用 Label 叠在卡面上（文字不烘焙进图片，方便中文与缩放）。
## 空槽使用 empty_disabled 态并禁用；已用槽的点击信号由页面绑定到 resume_slot。

const SLOT_SIZE: Vector2 = Vector2(148.0, 64.0)

var slot_number: int = 0
var is_filled: bool = false

var _name: String = ""
var _chapter: String = ""
var _stamp: String = ""

var _slot_label: Label = null
var _time_label: Label = null
var _name_label: Label = null
var _chapter_label: Label = null
var _empty_label: Label = null


## 由页面在加入场景树前调用。row 为空字典 = 空槽。
func setup(p_slot: int, row: Dictionary, level_title: String, serif_font: Font) -> void:
	slot_number = p_slot
	is_filled = not row.is_empty()
	var custom: String = str(row.get("name", ""))
	_name = custom if not custom.is_empty() else level_title
	_chapter = str(row.get("chapter", ""))
	_stamp = short_stamp(str(row.get("updated_at", "")))
	_build_ui(serif_font)
	_refresh()


func _build_ui(serif_font: Font) -> void:
	name = "Slot%02d" % slot_number
	custom_minimum_size = SLOT_SIZE
	size = SLOT_SIZE
	clip_contents = true
	flat = false
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_filled else Control.CURSOR_ARROW
	disabled = not is_filled
	focus_mode = Control.FOCUS_ALL if is_filled else Control.FOCUS_NONE
	text = ""
	UiStyleClass.apply_save_slot_button(self, is_filled)

	_slot_label = _make_label("SlotNo", 9, UiStyleClass.KIT_INK_DIM)
	_slot_label.position = Vector2(10.0, 5.0)
	_slot_label.size = Vector2(52.0, 12.0)
	add_child(_slot_label)

	_time_label = _make_label("Time", 9, UiStyleClass.KIT_INK_DIM)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.position = Vector2(62.0, 5.0)
	_time_label.size = Vector2(76.0, 12.0)
	_time_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_time_label)

	_name_label = _make_label("Name", 15, UiStyleClass.KIT_INK)
	if serif_font != null:
		_name_label.add_theme_font_override("font", serif_font)
	_name_label.position = Vector2(10.0, 17.0)
	_name_label.size = Vector2(128.0, 22.0)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_name_label)

	_chapter_label = _make_label("Chapter", 9, UiStyleClass.KIT_INK_DIM)
	_chapter_label.position = Vector2(10.0, 42.0)
	_chapter_label.size = Vector2(128.0, 13.0)
	_chapter_label.clip_text = true
	_chapter_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_chapter_label)

	_empty_label = _make_label("Empty", 11, UiStyleClass.KIT_INK_FAINT)
	_empty_label.text = "空槽"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.position = Vector2(0.0, 30.0)
	_empty_label.size = Vector2(148.0, 16.0)
	add_child(_empty_label)


func _refresh() -> void:
	_slot_label.text = "存档 %02d" % slot_number
	_time_label.visible = is_filled
	_name_label.visible = is_filled
	_chapter_label.visible = is_filled
	_empty_label.visible = not is_filled
	if is_filled:
		_time_label.text = _stamp
		_name_label.text = _name
		_chapter_label.text = _chapter
	else:
		_time_label.text = ""
		_name_label.text = ""
		_chapter_label.text = ""


func _make_label(node_name: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 旧数据里是 ISO 时间（2026-12-06T09:15:00）；卡片空间有限，只显示「月-日 时:分」。
## 非 ISO 文本原样返回，由 Label 的 ellipsis 截断；不改写存档字段。
static func short_stamp(stamp: String) -> String:
	var text: String = stamp.strip_edges()
	if text.length() >= 16 and text.find("T") == 10:
		return text.substr(5, 5) + " " + text.substr(11, 5)
	return text


## 测试/可访问性用：整张卡的可见文字摘要。
func display_text() -> String:
	if not is_filled:
		return "存档 %02d\n空槽" % slot_number
	var lines: Array[String] = ["存档 %02d" % slot_number, _name]
	if not _chapter.is_empty():
		lines.append(_chapter)
	if not _stamp.is_empty():
		lines.append(_stamp)
	return "\n".join(lines)


func name_label() -> Label:
	return _name_label


func chapter_label() -> Label:
	return _chapter_label


func time_label() -> Label:
	return _time_label
