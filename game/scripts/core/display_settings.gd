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


## 最近一次 apply 失败的原因（成功时为空）。设置页/测试用它显示「为什么没生效」，不静默失败。
static var last_error: String = ""


static func apply(window: Window, resolution_id: String) -> bool:
	last_error = ""
	var entry: Dictionary = find_resolution(resolution_id)
	if entry.is_empty():
		last_error = "未知的分辨率档位：%s（检查 data/ui/settings.json）" % resolution_id
		push_warning("DisplaySettings: " + last_error)
		print("[显示] " + last_error)
		return false
	if window == null:
		last_error = "窗口不存在，无法应用分辨率 %s" % resolution_id
		push_warning("DisplaySettings: " + last_error)
		return false
	var width: int = int(entry.get("width", 1920))
	var height: int = int(entry.get("height", 1080))
	# 夹到屏幕可用区（headless 下 usable 可能为 0，此时不夹）
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x > 0 and usable.size.y > 0:
		var clamped: Vector2i = Vector2i(mini(width, usable.size.x), mini(height, usable.size.y))
		if clamped != Vector2i(width, height):
			last_error = "分辨率 %d×%d 超出屏幕可用区 %d×%d，已夹到 %d×%d" % [
				width, height, usable.size.x, usable.size.y, clamped.x, clamped.y]
			push_warning("DisplaySettings: " + last_error)
			width = clamped.x
			height = clamped.y
	DisplayServer.window_set_size(Vector2i(width, height))
	if usable.size.x > 0 and usable.size.y > 0:
		var target: Vector2i = usable.position + (usable.size - Vector2i(width, height)) / 2
		DisplayServer.window_set_position(target)
	return true


static func apply_saved(window: Window) -> String:
	var resolution_id: String = get_saved_id()
	if not apply(window, resolution_id):
		# 存档里的档位坏了（旧配置/手工改坏）：退回默认档并明确报出来，不再静默
		var fallback: String = get_default_id()
		push_warning("DisplaySettings: 保存的档位 %s 无法应用（%s），回退到 %s" % [resolution_id, last_error, fallback])
		print("[显示] 回退到默认档位 " + fallback)
		if not apply(window, fallback):
			push_error("DisplaySettings: 默认档位也无法应用（%s）" % last_error)
		return fallback
	return resolution_id