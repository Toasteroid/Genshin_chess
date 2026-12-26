class_name BattlePauseMenu
extends Control
## 关卡内 ESC 菜单（用户口径：等同主页菜单 + 多一个「保存」）。
##
## 只管画与发信号，不碰战斗状态、不碰存档：谁来存、存哪个槽位由 BattleScene 决定。
## 打开期间整棵树暂停（BattleScene 负责），所以本节点 process_mode = ALWAYS。

signal resume_requested
signal action_requested(action_id: String)
signal save_requested

const MENU_BAR_SCENE: PackedScene = preload("res://scenes/ui/menu_bar.tscn")
const HOME_CONFIG: String = "res://data/ui/home.json"
## 主页菜单里「继续游戏」在关卡内没有意义，换成「返回游戏」；「保存」是新加的
const SKIP_HOME_IDS: Array[String] = ["continue"]
## 遮罩/标题字号/提示透明度统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _column: VBoxContainer = null
var _toast: Label = null
var _item_ids: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 父级是 Node2D（战场），Control 没有可继承的布局：必须自己撑满视口
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = viewport_size
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func _build() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = BattleStyleClass.PAUSE_DIM_COLOR
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var title: Label = Label.new()
	title.text = "暂停"
	BattleStyleClass.apply_pause_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-80.0, 120.0)
	title.size = Vector2(160.0, 48.0)
	add_child(title)
	_column = VBoxContainer.new()
	_column.name = "Items"
	_column.add_theme_constant_override("separation", 14)
	_column.set_anchors_preset(Control.PRESET_CENTER)
	_column.custom_minimum_size = Vector2(320.0, 0.0)
	_column.position = Vector2(-160.0, -180.0)
	add_child(_column)
	_toast = Label.new()
	_toast.name = "Toast"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-200.0, -120.0)
	_toast.size = Vector2(400.0, 32.0)
	_toast.modulate = BattleStyleClass.PAUSE_TOAST_MODULATE_HIDDEN
	add_child(_toast)
	_build_items()


## 返回游戏 + 保存 + 主页菜单项（顺序固定，测试直接断言 id 列表）
func _build_items() -> void:
	_item_ids.clear()
	_add_item("resume", "返回游戏")
	_add_item("save", "保存")
	_add_item("load_save", "读取存档")
	var config: Dictionary = ConfigLoader.read_json(HOME_CONFIG)
	for raw: Variant in (config.get("buttons", []) as Array):
		var spec: Dictionary = raw as Dictionary
		var action_id: String = str(spec.get("id", ""))
		if action_id.is_empty() or SKIP_HOME_IDS.has(action_id):
			continue
		_add_item(action_id, str(spec.get("label", action_id)), bool(spec.get("enabled", true)))


func _add_item(action_id: String, label: String, enabled: bool = true) -> void:
	var bar: MenuBarItem = MENU_BAR_SCENE.instantiate() as MenuBarItem
	bar.name = "Item_" + action_id
	bar.custom_minimum_size = Vector2(320.0, 56.0)
	# 2026-12-27 第 16 批：暂停菜单项统一为晨雪玻璃切角按钮（不再裸文字/无底）
	bar.bar_texture = null
	bar.frost_overlay = false
	bar.label_font_size = BattleStyleClass.PAUSE_ITEM_FONT_SIZE
	bar.label_color = BattleStyleClass.PAUSE_ITEM_TEXT_COLOR
	_column.add_child(bar)
	BattleStyleClass.apply_pause_menu_item(bar)
	bar.setup(label, enabled)
	bar.pressed.connect(_on_item_pressed.bind(action_id))
	_item_ids.append(action_id)


## 菜单项 id 列表（测试用）
func item_ids() -> Array[String]:
	return _item_ids.duplicate()


func toast_text() -> String:
	return _toast.text if _toast != null else ""


func show_toast(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast.modulate = BattleStyleClass.PAUSE_TOAST_MODULATE_VISIBLE


func _on_item_pressed(action_id: String) -> void:
	match action_id:
		"resume":
			resume_requested.emit()
		"save":
			save_requested.emit()
		_:
			action_requested.emit(action_id)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		resume_requested.emit()
		get_viewport().set_input_as_handled()
