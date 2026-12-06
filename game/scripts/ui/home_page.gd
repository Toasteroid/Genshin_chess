extends Control
## 首页表现层：按 data/ui/home.json 生成菜单条，按 data/ui/typography.json 设定字体。
## 不持有全局状态，菜单去向完全由配置决定。

const CONFIG_PATH: String = "res://data/ui/home.json"
const TYPOGRAPHY_PATH: String = "res://data/ui/typography.json"
const MENU_BAR_SCENE: PackedScene = preload("res://scenes/ui/menu_bar.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")

@onready var _background: TextureRect = %Background
@onready var _title_en: Label = %TitleEn
@onready var _title_zh: Label = %TitleZh
@onready var _button_column: VBoxContainer = %ButtonColumn

var _config: Dictionary = {}
var _typography: Dictionary = {}


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_typography = ConfigLoader.read_json(TYPOGRAPHY_PATH)
	_apply_background()
	_apply_titles()
	_build_menu()
	_play_music()


func _apply_background() -> void:
	var path: String = String(_config.get("background", ""))
	if path.is_empty():
		return
	var loaded: Texture2D = load(path) as Texture2D
	if loaded != null:
		_background.texture = loaded
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func _apply_titles() -> void:
	_title_en.text = String(_config.get("title_en", ""))
	_title_zh.text = String(_config.get("title_zh", ""))
	TextStyle.style_english(_title_en, TextStyle.build_english_font(_typography), _typography, "home_title")
	TextStyle.style_native_chinese(_title_zh, _typography, "home_title_zh")


func _build_menu() -> void:
	for child: Node in _button_column.get_children():
		_button_column.remove_child(child)
		child.queue_free()
	var menu: Dictionary = _typography.get("menu", {})
	_button_column.add_theme_constant_override("separation", int(menu.get("spacing", 14)))
	var bar_texture: Texture2D = load(String(menu.get("bar_texture", ""))) as Texture2D
	var bar_size: Vector2 = Vector2(float(menu.get("bar_width", 620)), float(menu.get("bar_height", 86)))
	for raw_spec: Variant in _config.get("buttons", []):
		var spec: Dictionary = raw_spec
		var bar: MenuBarItem = MENU_BAR_SCENE.instantiate() as MenuBarItem
		bar.bar_texture = bar_texture
		bar.label_font = null
		bar.label_font_size = int(menu.get("font_size", 44))
		bar.label_color = Color.from_string(String(menu.get("label_color", "#dceaf7")), Color(0.86, 0.92, 0.97))
		bar.tint = Color.from_string(String(menu.get("tint", "#d7ecff")), Color(0.84, 0.93, 1.0))
		bar.tint_disabled = Color.from_string(String(menu.get("tint_disabled", "#7e93a8")), Color(0.5, 0.58, 0.66))
		bar.custom_minimum_size = bar_size
		bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_button_column.add_child(bar)
		bar.setup(String(spec.get("label", "")), bool(spec.get("enabled", true)))
		bar.pressed.connect(_on_menu_pressed.bind(String(spec.get("id", ""))))


## 「继续游戏」的快捷入口：有存档就直接继续最近一次；没有才进存档页。
## 返回 {ok, scene, slot}；失败时 scene 为空、调用方进存档页。
func latest_continue() -> Dictionary:
	var service: Node = get_node_or_null("/root/Save")
	if service == null:
		return {"ok": false, "scene": "", "slot": 0}
	var resumed: Dictionary = service.resume_latest()
	if not bool(resumed.get("ok", false)):
		return {"ok": false, "scene": "", "slot": 0}
	BattleRequestClass.set_pending(str(resumed.get("level_id", "")), str(resumed.get("map_path", "")),
		resumed.get("party", []), resumed.get("snapshot", {}))
	return {"ok": true, "scene": str(resumed.get("scene", "")), "slot": int(resumed.get("slot", 0))}


func _on_menu_pressed(action_id: String) -> void:
	match action_id:
		"continue":
			var resumed: Dictionary = latest_continue()
			if bool(resumed.get("ok", false)):
				_open_scene(str(resumed.get("scene", "")))
			else:
				_open_scene(String(_config.get("continue_scene", "")))
		"new_game":
			_open_scene(String(_config.get("new_game_scene", "")))
		"settings":
			_open_scene(String(_config.get("settings_scene", "")))
		"codex":
			_open_scene(String(_config.get("codex_scene", "")))
		"quit":
			get_tree().quit()
		_:
			pass


func _open_scene(path: String) -> void:
	if path.is_empty():
		return
	get_tree().change_scene_to_file(path)


## BGM 走全局常驻播放器（BgmPlayer.acquire）：同一首跨场景接着播，不同曲目会淡入切换。
## 页面自己不再持有 AudioStreamPlayer —— 否则两个播放器会同时出声。
func _play_music() -> void:
	var music_path: String = String(_config.get("music", ""))
	if music_path.is_empty():
		return
	var player: BgmPlayer = BgmPlayer.acquire(get_tree())
	if player == null:
		push_warning("%s: 找不到 BGM 播放器，音乐跳过" % name)
		return
	player.play_spec({"path": music_path})