extends Control
## 存档加载页骨架：按 data/ui/saves.json 生成固定数量的空槽位。
## 目前不读写磁盘存档，只提供可导航的页面框架与返回路径。

const CONFIG_PATH: String = "res://data/ui/saves.json"

@onready var _grid: GridContainer = %SlotGrid
@onready var _back_button: Button = %BackButton

var _config: Dictionary = {}


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_grid.columns = int(_config.get("columns", 5))
	_build_slots()
	_back_button.pressed.connect(_on_back_pressed)


func _build_slots() -> void:
	for child: Node in _grid.get_children():
		child.queue_free()
	var slot_count: int = int(_config.get("slot_count", 50))
	for index in slot_count:
		var button: Button = Button.new()
		button.text = "存档 %02d\n（空）" % (index + 1)
		button.custom_minimum_size = Vector2(150.0, 64.0)
		button.disabled = true
		_grid.add_child(button)


func _on_back_pressed() -> void:
	var target: String = String(_config.get("home_scene", ""))
	if not target.is_empty():
		get_tree().change_scene_to_file(target)