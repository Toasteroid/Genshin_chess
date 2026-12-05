class_name SaveSlotPicker
extends Control
## 关卡内「保存」的槽位选择（用户口径：点击保存可以选择存档位置）。
##
## 复用主页菜单的按钮风格；只负责「画槽位 + 报选择了哪个」，真正的写盘由 BattleScene 调 Save 完成。

signal slot_chosen(slot: int)
signal cancelled

const MENU_BAR_SCENE: PackedScene = preload("res://scenes/ui/menu_bar.tscn")
const SLOT_COUNT: int = 10

var _grid: GridContainer = null
var _info: Label = null
var _store = null
var _rows_by_slot: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 父级是 Node2D（战场），Control 没有可继承的布局：必须自己撑满视口
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = viewport_size
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var title: Label = Label.new()
	title.text = "保存到哪个存档？"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-200.0, 90.0)
	title.size = Vector2(400.0, 44.0)
	add_child(title)
	_grid = GridContainer.new()
	_grid.name = "Slots"
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.set_anchors_preset(Control.PRESET_CENTER)
	_grid.position = Vector2(-330.0, -170.0)
	add_child(_grid)
	_info = Label.new()
	_info.name = "Info"
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_info.position = Vector2(-300.0, -140.0)
	_info.size = Vector2(600.0, 32.0)
	add_child(_info)
	var cancel: Button = Button.new()
	cancel.name = "Cancel"
	cancel.text = "取消"
	cancel.custom_minimum_size = Vector2(240.0, 52.0)
	cancel.anchor_left = 0.5
	cancel.anchor_right = 0.5
	cancel.anchor_top = 1.0
	cancel.anchor_bottom = 1.0
	cancel.offset_left = -120.0
	cancel.offset_right = 120.0
	cancel.offset_top = -110.0
	cancel.offset_bottom = -58.0
	add_child(cancel)
	cancel.pressed.connect(_on_cancel)


## 打开并刷新槽位列表；store 由调用方注入（测试用独立目录）
func open(p_store) -> void:
	_store = p_store
	_rebuild()
	visible = true


func slot_count() -> int:
	return _grid.get_child_count() if _grid != null else 0


func slot_button(slot: int) -> Button:
	var index: int = slot - 1
	if _grid == null or index < 0 or index >= _grid.get_child_count():
		return null
	return _grid.get_child(index) as Button


func info_text() -> String:
	return _info.text if _info != null else ""


func _rebuild() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_rows_by_slot.clear()
	if _store != null:
		for row: Dictionary in _store.list_slots():
			_rows_by_slot[int(row.get("slot", 0))] = row
	for slot: int in range(1, SLOT_COUNT + 1):
		# 用普通 Button：MenuBarItem 是主页那种竖排条，塞进 GridContainer 会串行
		var bar: Button = Button.new()
		bar.name = "Slot%02d" % slot
		bar.custom_minimum_size = Vector2(300.0, 60.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(bar)
		var row: Dictionary = _rows_by_slot.get(slot, {})
		var label: String = "存档 %02d（空）" % slot
		if not row.is_empty():
			var chapter: String = str(row.get("chapter", ""))
			label = "存档 %02d  %s%s" % [slot, str(row.get("updated_at", "")),
				("  " + chapter) if not chapter.is_empty() else ""]
		bar.text = label
		bar.pressed.connect(_on_slot_pressed.bind(slot))


func _on_slot_pressed(slot: int) -> void:
	_info.text = "正在保存到存档 %02d …" % slot
	slot_chosen.emit(slot)


func _on_cancel() -> void:
	cancelled.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		cancelled.emit()
		get_viewport().set_input_as_handled()
