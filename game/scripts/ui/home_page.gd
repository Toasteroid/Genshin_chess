extends Control
## 首页表现层：按 data/ui/home.json 生成菜单条，按 data/ui/typography.json 设定字体。
## 不持有全局状态，菜单去向完全由配置决定。

const CONFIG_PATH: String = "res://data/ui/home.json"
const TYPOGRAPHY_PATH: String = "res://data/ui/typography.json"
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const MENU_BAR_SCENE: PackedScene = preload("res://scenes/ui/menu_bar.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const CodexNavClass = preload("res://scripts/ui/codex_nav.gd")

@onready var _background: TextureRect = %Background
@onready var _title_en: Label = %TitleEn
@onready var _title_zh: Label = %TitleZh
@onready var _button_column: Control = %ButtonColumn
@onready var _dev_mode_check: CheckBox = %DevModeCheck

var _config: Dictionary = {}
var _typography: Dictionary = {}


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_typography = ConfigLoader.read_json(TYPOGRAPHY_PATH)
	_apply_background()
	_apply_titles()
	_build_menu()
	_setup_dev_mode()
	_play_music()


## 开发者模式复选框（右下角）：唯一所有者是 DevMode；主页只负责显示与转发。
## 只有勾选它，才允许「非剧情中」用 SKIP 跳章节（剧情里的 SKIP 不受限）。
func _setup_dev_mode() -> void:
	if _dev_mode_check == null:
		return
	# 复选框图标来自集中 UI 素材清单，不在场景里写贴图路径。
	for pair: Array in [
		["checked", "button.ice_check_on"],
		["checked_disabled", "button.ice_check_on"],
		["unchecked", "button.ice_check_off"],
		["unchecked_disabled", "button.ice_check_off"],
	]:
		var icon: Texture2D = UiStyleClass.ui_texture(str(pair[1]))
		if icon != null:
			_dev_mode_check.add_theme_icon_override(str(pair[0]), icon)
	DevModeClass.reload()   # 以磁盘为准：进程内旧缓存不许盖住文件
	_dev_mode_check.button_pressed = DevModeClass.is_enabled()
	if not _dev_mode_check.toggled.is_connected(_on_dev_mode_toggled):
		_dev_mode_check.toggled.connect(_on_dev_mode_toggled)


func _on_dev_mode_toggled(enabled: bool) -> void:
	DevModeClass.set_enabled(enabled)


func _apply_background() -> void:
	var key: String = String(_config.get("background_key", ""))
	if key.is_empty():
		push_error("home: 配置缺少 background_key（data/ui/home.json）")
		return
	var loaded: Texture2D = UiStyleClass.ui_texture(key)
	if loaded != null:
		_background.texture = loaded
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func _apply_titles() -> void:
	_title_en.text = String(_config.get("title_en", ""))
	_title_zh.text = String(_config.get("title_zh", ""))
	TextStyle.style_english(_title_en, TextStyle.build_english_font(_typography), _typography, "home_title")
	TextStyle.style_plain_chinese(_title_zh, TextStyle.build_chinese_font(_typography, "home_title_zh"), _typography, "home_title_zh")
	_center_chinese_title_under_english()


## 中文标题以英文标题的实际文字宽度为容器宽度居中；英文仍从原左边界开始。
## 只调整自己持有的 TitleBlock / 两个 Label 的宽度与对齐，不影响其他节点。
func _center_chinese_title_under_english() -> void:
	var block: Control = _title_en.get_parent() as Control
	if block == null:
		push_warning("home: 找不到标题容器，中文标题无法对齐英文标题")
		return
	var font: Font = _title_en.get_theme_font("font")
	if font == null or _title_en.text.is_empty():
		push_warning("home: 英文标题字体或文本缺失，中文标题无法对齐英文标题")
		return
	var font_size: int = _title_en.get_theme_font_size("font_size")
	var english_width: float = ceilf(font.get_string_size(_title_en.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	if english_width <= 0.0:
		push_warning("home: 英文标题测量宽度为 0，中文标题无法对齐英文标题")
		return
	block.offset_right = block.offset_left + english_width
	_title_en.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_zh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## 左侧菜单：逐级右移的斜向列（斜式布局）。按钮内容与去向往仍来自 home.json，
## 摆放参数与外观来自 typography.json；本函数只创建与摆放自己创建的菜单条。
func _build_menu() -> void:
	for child: Node in _button_column.get_children():
		_button_column.remove_child(child)
		child.queue_free()
	var menu: Dictionary = _typography.get("menu", {})
	var bar_key: String = String(menu.get("bar_asset_key", ""))
	if bar_key.is_empty():
		push_error("home: 菜单缺少 bar_asset_key（data/ui/typography.json）")
	var bar_texture: Texture2D = UiStyleClass.ui_texture(bar_key) if not bar_key.is_empty() else null
	var menu_font_path: String = String(menu.get("font", ""))
	var menu_font: Font = TextStyle.load_font(menu_font_path)
	if not menu_font_path.is_empty() and menu_font == null:
		push_warning("home: 菜单字体加载失败：%s（回退默认字体）" % menu_font_path)
	var bar_size: Vector2 = Vector2(float(menu.get("bar_width", 420)), float(menu.get("bar_height", 98)))
	var base_x: float = float(menu.get("base_x", 128.0))
	var base_y: float = float(menu.get("base_y", 404.0))
	var step_x: float = float(menu.get("step_x", 20.0))
	var spacing: float = float(menu.get("spacing", 10.0))
	var index: int = 0
	for raw_spec: Variant in _config.get("buttons", []):
		var spec: Dictionary = raw_spec
		var bar: MenuBarItem = MENU_BAR_SCENE.instantiate() as MenuBarItem
		bar.bar_texture = bar_texture
		bar.label_font = menu_font
		bar.label_font_size = int(menu.get("font_size", 48))
		bar.label_color = Color.from_string(String(menu.get("label_color", "#102b45")), Color(0.06, 0.17, 0.27))
		bar.tint = Color.from_string(String(menu.get("tint", "#eaf6ff")), Color(0.92, 0.96, 1.0))
		bar.tint_hover = Color.from_string(String(menu.get("tint_hover", "")), Color.TRANSPARENT)
		bar.tint_pressed = Color.from_string(String(menu.get("tint_pressed", "")), Color.TRANSPARENT)
		bar.tint_disabled = Color.from_string(String(menu.get("tint_disabled", "#9fb3c5")), Color(0.62, 0.70, 0.77))
		bar.slice_margin = int(menu.get("slice_margin_x", 14))
		bar.slice_margin_vertical = int(menu.get("slice_margin_y", 6))
		bar.frost_overlay = bool(menu.get("frost_overlay", true))
		bar.custom_minimum_size = bar_size
		_button_column.add_child(bar)
		bar.setup(String(spec.get("label", "")), bool(spec.get("enabled", true)))
		bar.position = Vector2(base_x + float(index) * step_x, base_y + float(index) * (bar_size.y + spacing))
		bar.size = bar_size
		bar.pressed.connect(_on_menu_pressed.bind(String(spec.get("id", ""))))
		index += 1


func _on_menu_pressed(action_id: String) -> void:
	match action_id:
		"continue":
			# 口径（用户 2026-12-06）：继续游戏 = **存档页面**，由玩家自己挑档；
			# 不再「有存档就直接读最近一次」（那是未经确认的越权行为，已撤销）。
			_open_scene(String(_config.get("continue_scene", "")))
		"new_game":
			_open_scene(String(_config.get("new_game_scene", "")))
		"settings":
			_open_scene(String(_config.get("settings_scene", "")))
		"codex":
			# 主页直接进图鉴：清空可能残留的「返回敌情简报」导航上下文（不显示该按钮）
			CodexNavClass.clear()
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