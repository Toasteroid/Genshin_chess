extends Control
## 欢迎页表现层编排：按 data/ui/welcome.json 的时间轴播放开场白、雪花消融与标题。
## 字体/渐变取自 data/ui/typography.json，分辨率偏好取自 data/ui/settings.json。
## 不持有全局状态，不等待任何其他系统的流程。

const CONFIG_PATH: String = "res://data/ui/welcome.json"
const TYPOGRAPHY_PATH: String = "res://data/ui/typography.json"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

@onready var _background: TextureRect = %Background
@onready var _fx_layer: Control = %FxLayer
@onready var _line_1: Label = %Line1
@onready var _line_2: Label = %Line2
@onready var _line_3: Label = %Line3
@onready var _line_4: Label = %Line4
@onready var _title_en: Label = %TitleEn
@onready var _zh_primary: Label = %ZhPrimary
@onready var _zh_secondary: Label = %ZhSecondary
@onready var _zh_column: VBoxContainer = %ZhColumn
@onready var _band: ColorRect = %SubtitleBand
@onready var _skip_button: Button = %SkipButton

var _config: Dictionary = {}
var _typography: Dictionary = {}
var _lines: Array[Label] = []
var _zh_slots: Array[Label] = []
var _flake: Texture2D = null
var _start_msec: int = 0
var _leaving: bool = false
var _debug: bool = false
var _timeline: TimelineRunner = null


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_typography = ConfigLoader.read_json(TYPOGRAPHY_PATH)
	_lines = [_line_1, _line_2, _line_3, _line_4]
	_zh_slots = [_zh_primary, _zh_secondary]
	_flake = _load_flake()
	_apply_display_after_ready()
	_apply_style()
	_style_skip_button()
	_apply_texts()
	_start_background()
	_play_music()
	_skip_button.pressed.connect(_leave)
	_debug = bool(_config.get("debug_timeline", false))
	_start_msec = Time.get_ticks_msec()
	_start_timeline()


func _apply_display_after_ready() -> void:
	# 引擎在 _ready 之后还会按项目设置调整一次主窗口，因此延后一帧再应用玩家偏好。
	await get_tree().create_timer(0.1).timeout
	DisplaySettings.apply_saved(get_window())


func _load_flake() -> Texture2D:
	var flake_path: String = String(_config.get("snow_burst", {}).get("flake", ""))
	if flake_path.is_empty():
		return null
	return load(flake_path) as Texture2D


func _apply_style() -> void:
	var english_font: Font = TextStyle.build_english_font(_typography)
	var chinese_font: Font = TextStyle.build_chinese_font(_typography)
	for line: Label in _lines:
		TextStyle.style_english(line, english_font, _typography)
	TextStyle.style_english(_title_en, english_font, _typography, "title")
	for zh: Label in _zh_slots:
		TextStyle.style_chinese(zh, chinese_font, _typography)
	var band_height: float = _measure_subtitle_height(TextStyle.chinese_font_size(_typography))
	_band.offset_top = -band_height
	_band.offset_bottom = 0.0


func _measure_subtitle_height(font_size_zh: int) -> float:
	# 中文字幕最多两行（第 3、4 句上下排列），先按真实字体度量量高，再留一点内边距。
	var subtitle: Dictionary = _config.get("subtitle", {})
	var was_primary: bool = _zh_primary.visible
	var was_secondary: bool = _zh_secondary.visible
	_zh_primary.visible = true
	_zh_secondary.visible = true
	var measured: float = _zh_column.get_combined_minimum_size().y
	_zh_primary.visible = was_primary
	_zh_secondary.visible = was_secondary
	var fallback: float = float(subtitle.get("band_height_chars", 2.0)) * float(font_size_zh)
	return maxf(measured, fallback) + float(subtitle.get("padding", 6.0))


func _apply_texts() -> void:
	var specs: Array = _config.get("opening_lines", [])
	for index in mini(specs.size(), _lines.size()):
		var spec: Dictionary = specs[index]
		_lines[index].text = String(spec.get("en", ""))
	_title_en.text = String(_config.get("title", {}).get("en", ""))
	for label_node: Label in _all_labels():
		_reset_label(label_node)


func _all_labels() -> Array[Label]:
	var all: Array[Label] = []
	all.append_array(_lines)
	all.append(_title_en)
	all.append_array(_zh_slots)
	return all


func _reset_label(label_node: Label) -> void:
	label_node.visible = false
	label_node.modulate = Color(1.0, 1.0, 1.0, 0.0)


## SKIP 按钮底图来自集中 UI 素材清单（button.ice_skip_ornate），不在场景 sub_resource 里写贴图路径。
func _style_skip_button() -> void:
	var texture: Texture2D = UiStyleClass.ui_texture("button.ice_skip_ornate")
	if texture == null:
		return
	for spec: Array in [
		["normal", Color(0.94, 0.98, 1, 1)],
		["hover", Color(1, 1, 1, 1)],
		["focus", Color(1, 1, 1, 1)],
		["pressed", Color(0.82, 0.9, 0.98, 1)],
	]:
		var style: StyleBoxTexture = StyleBoxTexture.new()
		style.texture = texture
		style.modulate_color = spec[1] as Color
		_skip_button.add_theme_stylebox_override(str(spec[0]), style)


func _start_background() -> void:
	var background: Dictionary = _config.get("background", {})
	var texture_key: String = String(background.get("texture_key", ""))
	var texture: Texture2D = UiStyleClass.ui_texture(texture_key) if not texture_key.is_empty() else null
	if texture != null:
		_background.texture = texture
	_background.play("", float(background.get("scroll_seconds", 24.0)))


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


func _start_timeline() -> void:
	_timeline = TimelineRunner.new()
	_timeline.name = "Timeline"
	add_child(_timeline)
	_timeline.event_reached.connect(_handle_event)
	_timeline.start(_build_events(), _start_msec)


func _build_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var specs: Array = _config.get("opening_lines", [])
	for index in specs.size():
		var spec: Dictionary = specs[index]
		var kind: String = "join" if spec.get("joins_with", null) != null else "show"
		events.append({"at": float(spec.get("appear_at", 0.0)), "kind": kind, "index": index})
		if spec.get("fade_out_at", null) != null:
			events.append({"at": float(spec["fade_out_at"]), "kind": "hide", "index": index})
	var final_at: float = float(_config.get("final_fade_out_at", 30.0))
	events.append({"at": final_at, "kind": "hide_all", "index": -1})
	var title: Dictionary = _config.get("title", {})
	if not title.is_empty():
		var title_at: float = final_at + float(_config.get("final_fade_out_seconds", 2.5)) + float(title.get("delay_after_lines", 1.2))
		events.append({"at": title_at, "kind": "show_title", "index": -1})
	return events


func _handle_event(event: Dictionary) -> void:
	var kind: String = String(event.get("kind", ""))
	var index: int = int(event.get("index", 0))
	if _debug:
		print("[welcome] handle %s index=%d" % [kind, index])
	match kind:
		"show":
			_show_line(index)
		"join":
			_join_final_lines(index)
		"hide":
			_hide_line(index)
		"hide_all":
			_hide_all()
		"show_title":
			_show_title()
		_:
			push_warning("welcome: 未知事件类型 %s" % kind)


func _show_line(index: int) -> void:
	var spec: Dictionary = _opening_spec(index)
	if spec.is_empty():
		return
	var fade_in: float = float(spec.get("fade_in", 1.2))
	_fade_in_label(_lines[index], fade_in)
	var zh: Label = _zh_slots[int(spec.get("zh_slot", 0))]
	zh.text = String(spec.get("zh", ""))
	_fade_in_label(zh, fade_in)


func _join_final_lines(index: int) -> void:
	# 第 4 句入场：第 3 句先短暂淡出消失（带雪花），随后第 3、4 句一起淡入。
	var spec: Dictionary = _opening_spec(index)
	if spec.is_empty():
		return
	var previous_index: int = int(spec.get("joins_with", index - 1))
	var previous_spec: Dictionary = _opening_spec(previous_index)
	if previous_spec.is_empty():
		return
	var handoff: Dictionary = _config.get("handoff", {})
	var out_time: float = float(handoff.get("fade_out", 0.5))
	var gap: float = float(handoff.get("gap", 0.3))
	var in_time: float = float(handoff.get("fade_in", 1.1))
	var previous_line: Label = _lines[previous_index]
	var previous_zh: Label = _zh_slots[int(previous_spec.get("zh_slot", 0))]
	if bool(previous_spec.get("snow_burst_on_join", false)):
		_spawn_snow_burst(previous_line)
	_fade_out_label(previous_line, out_time)
	_fade_out_label(previous_zh, out_time)
	await get_tree().create_timer(out_time + gap).timeout
	if _leaving:
		return
	_fade_in_label(previous_line, in_time)
	_fade_in_label(previous_zh, in_time)
	var zh: Label = _zh_slots[int(spec.get("zh_slot", 1))]
	zh.text = String(spec.get("zh", ""))
	_fade_in_label(_lines[index], in_time)
	_fade_in_label(zh, in_time)


func _hide_line(index: int) -> void:
	var spec: Dictionary = _opening_spec(index)
	if spec.is_empty():
		return
	var fade_out: float = float(spec.get("fade_out", 1.5))
	var line: Label = _lines[index]
	_fade_out_label(line, fade_out)
	_fade_out_label(_zh_slots[int(spec.get("zh_slot", 0))], fade_out)
	if bool(spec.get("snow_burst", false)):
		_spawn_snow_burst(line)


func _hide_all() -> void:
	var fade: float = float(_config.get("final_fade_out_seconds", 2.5))
	for index in _lines.size():
		var line: Label = _lines[index]
		var spec: Dictionary = _opening_spec(index)
		if line.visible and bool(spec.get("snow_burst_on_final", false)):
			_spawn_snow_burst(line)
		_fade_out_label(line, fade)
	for zh: Label in _zh_slots:
		_fade_out_label(zh, fade)


func _show_title() -> void:
	var title: Dictionary = _config.get("title", {})
	var fade_in: float = float(title.get("fade_in", 1.6))
	_fade_in_label(_title_en, fade_in)
	_zh_primary.text = String(title.get("zh", ""))
	_fade_in_label(_zh_primary, fade_in)


func _fade_in_label(label_node: Label, duration: float) -> void:
	label_node.visible = true
	label_node.modulate = Color(1.0, 1.0, 1.0, 0.0)
	create_tween().tween_property(label_node, "modulate:a", 1.0, duration)


func _fade_out_label(label_node: Label, duration: float) -> void:
	if not label_node.visible:
		return
	var tween: Tween = create_tween()
	tween.tween_property(label_node, "modulate:a", 0.0, duration)
	tween.tween_callback(func() -> void: label_node.visible = false)


func _opening_spec(index: int) -> Dictionary:
	var specs: Array = _config.get("opening_lines", [])
	if index < 0 or index >= mini(specs.size(), _lines.size()):
		return {}
	return specs[index]


func _spawn_snow_burst(source: Label) -> void:
	if _flake == null:
		return
	var burst: TextSnowBurst = TextSnowBurst.new()
	_fx_layer.add_child(burst)
	burst.emit_for(source, _flake, _config.get("snow_burst", {}))


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	if _timeline != null:
		_timeline.cancel()
	get_tree().change_scene_to_file(HOME_SCENE)
