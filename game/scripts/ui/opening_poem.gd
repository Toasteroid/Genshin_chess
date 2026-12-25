extends Control
## 第三段开场：十四行诗滚动（黑底白字，英文 HF-Poet 在上、中文艺术字在下，逐句对照）。
## 纯展示；全程无 BGM/音频节点；自动滚动到结尾后淡出去主页，可随时按 SKIP 或任意键/鼠标跳过。

const CONFIG_PATH: String = "res://data/ui/opening_poem.json"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const TextStyleClass = preload("res://scripts/ui/text_style.gd")

@onready var _clip: Control = $PoemClip
@onready var _column: VBoxContainer = $PoemClip/PoemColumn
@onready var _skip_button: Button = $SkipButton
@onready var _error_label: Label = $ErrorLabel

var _config: Dictionary = {}
var _lines: Array = []
var _home_scene: String = HOME_SCENE
var _english_font: Font = null
var _chinese_font: Font = null
var _english_font_size: int = 46
var _chinese_font_size: int = 30
var _chinese_skew: float = 0.18
var _text_color: Color = Color.WHITE
var _column_width: float = 1560.0
var _english_chinese_gap: float = 4.0
var _pair_gap: float = 26.0
var _stanza_gap: float = 74.0
var _start_ratio: float = 0.62
var _end_margin_ratio: float = 0.08
var _scroll_seconds: float = 42.0
var _fade_in_seconds: float = 0.5
var _fade_out_seconds: float = 0.4
var _skip_after_seconds: float = 0.4
var _skip_fade_out_seconds: float = 0.25
var _english_labels: Array[Label] = []
var _chinese_labels: Array[Label] = []
var _start_y: float = 0.0
var _end_y: float = 0.0
var _column_height: float = 0.0
var _elapsed_seconds: float = 0.0
var _scroll_elapsed_seconds: float = 0.0
var _layout_ready: bool = false
var _leaving: bool = false
var _finishing: bool = false
var _fade_tween: Tween = null
var _out_tween: Tween = null


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	if _config.is_empty():
		push_error("OpeningPoem: 配置不可用：%s" % CONFIG_PATH)
		_show_error("开场诗配置不可用")
	_apply_config_values()
	_build_poem()
	_setup_skip_button()
	_clip.modulate.a = 0.0
	_skip_button.modulate.a = 0.0
	_fade_tween = create_tween().set_parallel(true)
	_fade_tween.tween_property(_clip, "modulate:a", 1.0, _fade_in_seconds)
	_fade_tween.tween_property(_skip_button, "modulate:a", 1.0, _fade_in_seconds)
	_begin_scroll.call_deferred()


func _process(delta: float) -> void:
	_elapsed_seconds += delta
	if not _layout_ready or _leaving:
		return
	_scroll_elapsed_seconds += delta
	var progress: float = 1.0
	if _scroll_seconds > 0.0:
		progress = clampf(_scroll_elapsed_seconds / _scroll_seconds, 0.0, 1.0)
	_column.position.y = lerpf(_start_y, _end_y, progress)
	if progress >= 1.0:
		_request_skip(_fade_out_seconds)


func _input(event: InputEvent) -> void:
	if _leaving or not _is_skip_event(event):
		return
	if _elapsed_seconds < _skip_after_seconds:
		return
	_request_skip(_skip_fade_out_seconds)


func _apply_config_values() -> void:
	_lines = _config.get("lines", []) as Array
	_home_scene = str(_config.get("home_scene", HOME_SCENE))
	if _home_scene.is_empty():
		_home_scene = HOME_SCENE
	_english_font = load(str(_config.get("english_font", ""))) as Font
	_chinese_font = load(str(_config.get("chinese_font", ""))) as Font
	if _english_font == null:
		push_error("OpeningPoem: 英文字体加载失败：%s" % str(_config.get("english_font", "")))
	if _chinese_font == null:
		push_error("OpeningPoem: 中文字体加载失败：%s" % str(_config.get("chinese_font", "")))
	_english_font_size = maxi(1, int(_config.get("english_font_size", 46)))
	_chinese_font_size = maxi(1, int(_config.get("chinese_font_size", 30)))
	_chinese_skew = maxf(0.0, float(_config.get("chinese_skew", 0.18)))
	_text_color = Color.from_string(str(_config.get("text_color", "#ffffff")), Color.WHITE)
	_column_width = maxf(320.0, float(_config.get("column_width", 1560.0)))
	_english_chinese_gap = maxf(0.0, float(_config.get("english_chinese_gap", 4.0)))
	_pair_gap = maxf(0.0, float(_config.get("pair_gap", 26.0)))
	_stanza_gap = maxf(0.0, float(_config.get("stanza_gap", 74.0)))
	_start_ratio = clampf(float(_config.get("start_ratio", 0.62)), 0.0, 0.95)
	_end_margin_ratio = maxf(0.0, float(_config.get("end_margin_ratio", 0.08)))
	_scroll_seconds = maxf(0.0, float(_config.get("scroll_seconds", 42.0)))
	_fade_in_seconds = maxf(0.0, float(_config.get("fade_in_seconds", 0.5)))
	_fade_out_seconds = maxf(0.0, float(_config.get("fade_out_seconds", 0.4)))
	_skip_after_seconds = maxf(0.0, float(_config.get("skip_after_seconds", 0.4)))
	_skip_fade_out_seconds = maxf(0.0, float(_config.get("skip_fade_out_seconds", 0.25)))


func _build_poem() -> void:
	_english_labels.clear()
	_chinese_labels.clear()
	for raw_line: Variant in _lines:
		if not (raw_line is Dictionary):
			continue
		var line: Dictionary = raw_line as Dictionary
		var pair: VBoxContainer = VBoxContainer.new()
		pair.name = "PoemPair_%02d" % _english_labels.size()
		pair.add_theme_constant_override("separation", int(_english_chinese_gap))
		pair.custom_minimum_size.x = _column_width
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_column.add_child(pair)
		var english: Label = _make_label(str(line.get("en", "")), _english_font,
			_english_font_size, false)
		english.name = "English"
		pair.add_child(english)
		_english_labels.append(english)
		var chinese: Label = _make_label(str(line.get("zh", "")), _chinese_font,
			_chinese_font_size, true)
		chinese.name = "Chinese"
		pair.add_child(chinese)
		_chinese_labels.append(chinese)
		var next_stanza: int = -1
		if _english_labels.size() < _lines.size():
			var next_line: Variant = _lines[_english_labels.size()]
			if next_line is Dictionary:
				next_stanza = int((next_line as Dictionary).get("stanza", 0))
		var current_stanza: int = int(line.get("stanza", 0))
		if next_stanza >= 0:
			var gap: Control = Control.new()
			gap.name = "Gap"
			gap.custom_minimum_size = Vector2(_column_width,
				_stanza_gap if next_stanza != current_stanza else _pair_gap)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_column.add_child(gap)


func _make_label(text: String, font: Font, font_size: int, slant: bool) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = _column_width
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", _text_color)
	if slant and _chinese_skew > 0.0:
		TextStyleClass.apply_slant(label, _chinese_skew)
	return label


func _setup_skip_button() -> void:
	_skip_button.text = str(_config.get("skip_label", "SKIP >>"))
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _english_font != null:
		_skip_button.add_theme_font_override("font", _english_font)
	_skip_button.add_theme_font_size_override("font_size", 22)
	_skip_button.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	_skip_button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	_skip_button.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0.9))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		_skip_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_skip_button.pressed.connect(_on_skip_button_pressed)


func _begin_scroll() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or _leaving:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var minimum_size: Vector2 = _column.get_combined_minimum_size()
	_column_height = minimum_size.y
	_column.size = Vector2(_column_width, _column_height)
	var column_x: float = maxf(0.0, (viewport_size.x - _column_width) * 0.5)
	_start_y = viewport_size.y * _start_ratio
	_end_y = -_column_height - viewport_size.y * _end_margin_ratio
	_column.position = Vector2(column_x, _start_y)
	_layout_ready = true


func _on_skip_button_pressed() -> void:
	_request_skip(_skip_fade_out_seconds)


func _request_skip(fade_seconds: float) -> void:
	if _leaving:
		return
	_leaving = true
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	if _out_tween != null and _out_tween.is_valid():
		_out_tween.kill()
	if fade_seconds <= 0.0:
		_go_home()
		return
	_out_tween = create_tween().set_parallel(true)
	_out_tween.tween_property(_clip, "modulate:a", 0.0, fade_seconds)
	_out_tween.tween_property(_skip_button, "modulate:a", 0.0, fade_seconds)
	_out_tween.chain().tween_callback(_go_home)


func _go_home() -> void:
	if _finishing:
		return
	_finishing = true
	_leaving = true
	var error: int = get_tree().change_scene_to_file(_home_scene)
	if error != OK:
		push_error("OpeningPoem: 无法进入主页 %s（error=%d）" % [_home_scene, error])
		_clip.modulate.a = 1.0
		_skip_button.modulate.a = 1.0
		_show_error("无法进入主页，请重新启动游戏")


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


func column_node() -> VBoxContainer:
	return _column


func clip_node() -> Control:
	return _clip


func skip_button() -> Button:
	return _skip_button


func error_label_node() -> Label:
	return _error_label


func english_labels() -> Array[Label]:
	return _english_labels


func chinese_labels() -> Array[Label]:
	return _chinese_labels


func home_scene() -> String:
	return _home_scene


func scroll_seconds() -> float:
	return _scroll_seconds


func is_leaving() -> bool:
	return _leaving


func is_scrolling() -> bool:
	return _layout_ready and not _leaving
