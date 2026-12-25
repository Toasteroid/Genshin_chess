extends Control
## 第二张 Splash：Lunar-Flare Studios 标志 + 黑边背景。
## 全程静音（不创建音频节点、不请求 BgmPlayer）；2.0s 自动进主页，0.45s 后任意键/鼠标/手柄可跳过。
## 第一张 Splash 是 Godot 引擎 boot splash（project.godot），不在此脚本里重复绘制。

const CONFIG_PATH: String = "res://data/ui/studio_splash.json"
const NEXT_SCENE: String = "res://scenes/ui/opening_poem.tscn"
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

@onready var _background: TextureRect = $Background
@onready var _logo: TextureRect = $LogoLayer/Content/StudioLogo
@onready var _wordmark: Label = $LogoLayer/Content/Wordmark
@onready var _content: VBoxContainer = $LogoLayer/Content
@onready var _error_label: Label = $ErrorLabel

var _config: Dictionary = {}
var _next_scene: String = NEXT_SCENE
var _fade_in_seconds: float = 0.3
var _hold_seconds: float = 1.4
var _fade_out_seconds: float = 0.3
var _skip_after_seconds: float = 0.45
var _skip_fade_out_seconds: float = 0.2
var _elapsed_seconds: float = 0.0
var _tween: Tween = null
var _leaving: bool = false
var _finishing: bool = false


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	if _config.is_empty():
		push_error("StudioSplash: 配置不可用：%s" % CONFIG_PATH)
		_show_error("Splash 配置不可用")
	_apply_config_values()
	_apply_visuals()
	modulate.a = 0.0
	_apply_display_after_ready()
	_start_auto_sequence()


func _process(delta: float) -> void:
	if not _leaving:
		_elapsed_seconds += delta


func _input(event: InputEvent) -> void:
	if _leaving or not _is_skip_event(event):
		return
	if _elapsed_seconds < _skip_after_seconds:
		return
	_request_skip()


func _apply_config_values() -> void:
	_next_scene = str(_config.get("next_scene", NEXT_SCENE))
	if _next_scene.is_empty():
		_next_scene = NEXT_SCENE
	_fade_in_seconds = maxf(0.0, float(_config.get("fade_in_seconds", 0.3)))
	_hold_seconds = maxf(0.0, float(_config.get("hold_seconds", 1.4)))
	_fade_out_seconds = maxf(0.0, float(_config.get("fade_out_seconds", 0.3)))
	_skip_after_seconds = maxf(0.0, float(_config.get("skip_after_seconds", 0.45)))
	_skip_fade_out_seconds = maxf(0.0, float(_config.get("skip_fade_out_seconds", 0.2)))


func _apply_visuals() -> void:
	_wordmark.text = str(_config.get("wordmark", "Lunar-Flare Studios"))
	var serif: Font = load(SERIF_FONT_PATH) as Font
	if serif != null:
		_wordmark.add_theme_font_override("font", serif)
	var background_texture: Texture2D = UiStyleClass.ui_texture(str(_config.get("background_key", "")))
	if background_texture == null:
		push_error("StudioSplash: 背景图缺失（key=%s）" % str(_config.get("background_key", "")))
		_show_error("Splash 背景图缺失")
	else:
		_background.texture = background_texture
	var logo_texture: Texture2D = UiStyleClass.ui_texture(str(_config.get("logo_key", "")))
	if logo_texture == null:
		push_error("StudioSplash: 标志图缺失（key=%s）" % str(_config.get("logo_key", "")))
		_show_error("Splash 标志图缺失")
	else:
		_logo.texture = logo_texture


func _apply_display_after_ready() -> void:
	# 引擎会在 _ready 之后按项目设置调整一次主窗口；保留旧欢迎页“启动时应用玩家分辨率偏好”的行为。
	await get_tree().create_timer(0.1).timeout
	if not is_inside_tree():
		return
	DisplaySettings.apply_saved(get_window())


func _start_auto_sequence() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, _fade_in_seconds)
	_tween.tween_interval(_hold_seconds)
	_tween.tween_property(self, "modulate:a", 0.0, _fade_out_seconds)
	_tween.tween_callback(_finish)


func _request_skip() -> void:
	if _leaving:
		return
	_leaving = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if _skip_fade_out_seconds <= 0.0:
		_finish()
		return
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, _skip_fade_out_seconds)
	_tween.tween_callback(_finish)


func _finish() -> void:
	if _finishing:
		return
	_finishing = true
	_leaving = true
	var error: int = get_tree().change_scene_to_file(_next_scene)
	if error != OK:
		push_error("StudioSplash: 无法进入下一场景 %s（error=%d）" % [_next_scene, error])
		modulate.a = 1.0
		_show_error("无法进入下一场景，请重新启动游戏")


func _show_error(message: String) -> void:
	if _error_label == null:
		return
	_error_label.text = message
	_error_label.visible = true


func _is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		return key_event.pressed and not key_event.echo
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	return false


func background_node() -> TextureRect:
	return _background


func logo_node() -> TextureRect:
	return _logo


func wordmark_node() -> Label:
	return _wordmark


func content_node() -> VBoxContainer:
	return _content


func error_label_node() -> Label:
	return _error_label


func is_leaving() -> bool:
	return _leaving


func elapsed_seconds() -> float:
	return _elapsed_seconds
