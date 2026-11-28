extends Control
## 设置页表现层：列出 settings.json 里的分辨率选项，点击即应用并写入 user:// 偏好。
## 不做任何窗口以外的全局改动。

const CONFIG_PATH: String = "res://data/ui/settings.json"

@onready var _option_column: VBoxContainer = %OptionColumn
@onready var _hint_label: Label = %HintLabel
@onready var _back_button: Button = %BackButton

var _config: Dictionary = {}


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_build_options()
	_back_button.pressed.connect(_on_back_pressed)


func _build_options() -> void:
	for child: Node in _option_column.get_children():
		_option_column.remove_child(child)
		child.queue_free()
	var current_id: String = DisplaySettings.get_saved_id()
	for raw_entry: Variant in _config.get("resolutions", []):
		var entry: Dictionary = raw_entry
		var resolution_id: String = String(entry.get("id", ""))
		var button: Button = Button.new()
		var suffix: String = "　（当前）" if resolution_id == current_id else ""
		button.text = "%s%s" % [String(entry.get("label", resolution_id)), suffix]
		button.custom_minimum_size = Vector2(360.0, 52.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(_on_resolution_pressed.bind(resolution_id))
		_option_column.add_child(button)


func _on_resolution_pressed(resolution_id: String) -> void:
	DisplaySettings.save_choice(resolution_id)
	var applied: bool = DisplaySettings.apply(get_window(), resolution_id)
	if applied:
		var note: String = DisplaySettings.last_error   # 夹到屏幕可用区时这里会写明原因
		_hint_label.text = "已切换到 %s%s" % [resolution_id, "" if note.is_empty() else "（%s）" % note]
	else:
		# 不静默：控制台（DisplaySettings 里已 push_warning）+ 界面两处都要写
		_hint_label.text = "切换失败：%s" % DisplaySettings.last_error
		Reject.warn("设置:分辨率", DisplaySettings.last_error)
	_build_options()


func _on_back_pressed() -> void:
	var target: String = String(_config.get("home_scene", ""))
	if not target.is_empty():
		get_tree().change_scene_to_file(target)