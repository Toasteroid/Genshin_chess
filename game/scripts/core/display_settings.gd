class_name DisplaySettings
extends RefCounted
## 配置层：读写分辨率偏好并应用到 Window。只碰配置与窗口，不含任何 UI 节点。

const CONFIG_PATH: String = "res://data/ui/settings.json"
const SAVE_PATH: String = "user://display.cfg"
const SAVE_SECTION: String = "display"
const SAVE_KEY: String = "resolution_id"


static func load_config() -> Dictionary:
	return ConfigLoader.read_json(CONFIG_PATH)


static func get_resolutions() -> Array:
	return load_config().get("resolutions", [])


static func find_resolution(resolution_id: String) -> Dictionary:
	for raw_entry: Variant in get_resolutions():
		var entry: Dictionary = raw_entry
		if String(entry.get("id", "")) == resolution_id:
			return entry
	return {}


static func get_default_id() -> String:
	return String(load_config().get("default_id", ""))


static func get_saved_id() -> String:
	var config: ConfigFile = ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return get_default_id()
	return String(config.get_value(SAVE_SECTION, SAVE_KEY, get_default_id()))


static func save_choice(resolution_id: String) -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value(SAVE_SECTION, SAVE_KEY, resolution_id)
	config.save(SAVE_PATH)


static func apply(window: Window, resolution_id: String) -> bool:
	var entry: Dictionary = find_resolution(resolution_id)
	if entry.is_empty() or window == null:
		return false
	var width: int = int(entry.get("width", 1920))
	var height: int = int(entry.get("height", 1080))
	DisplayServer.window_set_size(Vector2i(width, height))
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var target: Vector2i = usable.position + (usable.size - Vector2i(width, height)) / 2
	DisplayServer.window_set_position(target)
	return true


static func apply_saved(window: Window) -> String:
	var resolution_id: String = get_saved_id()
	apply(window, resolution_id)
	return resolution_id