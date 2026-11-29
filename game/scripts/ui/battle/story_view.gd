class_name StoryView
extends Control
## 剧本表现层：剧情背景 + 对话框（下 1/5）+ 说话人 + 头像框 + 「要求」提示 + SKIP。
##
## 只被场景调用、只发信号；不读战斗状态、不判规则（AGENTS §8.1）。
## 交互：点击对话区 / 空格 / 回车 = 推进；右上 SKIP（或 Esc）= 跳过当前一句。

signal busy_changed(busy: bool)
signal advance_requested()
signal skip_requested()

const CHAT_TEXTURE: String = "res://assets/ui/button/chat_frame.png"
const HINTS_TEXTURE: String = "res://assets/ui/button/hints.png"
const AVATAR_TEXTURE: String = "res://assets/ui/button/avatar_frame_inscene.png"
const CHAT_HEIGHT_RATIO: float = 0.2

var _background: TextureRect = null
var _chat: TextureRect = null
var _speaker: Label = null
var _text: Label = null
var _avatar: TextureRect = null
var _skip: Button = null
var _objective_panel: TextureRect = null
var _objective: Label = null
var _busy: bool = false


func _ready() -> void:
	name = "StoryView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_background()
	_build_chat()
	_build_objective()
	_build_skip()
	hide_all()


func _build_background() -> void:
	_background = TextureRect.new()
	_background.name = "Background"
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.visible = false
	add_child(_background)


func _build_chat() -> void:
	_chat = TextureRect.new()
	_chat.name = "ChatFrame"
	_chat.texture = load(CHAT_TEXTURE) as Texture2D
	_chat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chat.stretch_mode = TextureRect.STRETCH_SCALE
	_chat.anchor_left = 0.0
	_chat.anchor_top = 1.0 - CHAT_HEIGHT_RATIO
	_chat.anchor_right = 1.0
	_chat.anchor_bottom = 1.0
	_chat.offset_left = 24.0
	_chat.offset_right = -24.0
	_chat.offset_top = 0.0
	_chat.offset_bottom = -12.0
	_chat.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_chat)

	_speaker = Label.new()
	_speaker.name = "Speaker"
	_speaker.position = Vector2(180.0, 18.0)
	_speaker.add_theme_font_size_override("font_size", 22)
	_speaker.modulate = Color(1.0, 0.88, 0.62)
	_chat.add_child(_speaker)

	_text = Label.new()
	_text.name = "Text"
	_text.anchor_left = 0.0
	_text.anchor_top = 0.0
	_text.anchor_right = 1.0
	_text.anchor_bottom = 1.0
	_text.offset_left = 180.0
	_text.offset_right = -32.0
	_text.offset_top = 52.0
	_text.offset_bottom = -20.0
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 20)
	_chat.add_child(_text)

	_avatar = TextureRect.new()
	_avatar.name = "Avatar"
	_avatar.texture = load(AVATAR_TEXTURE) as Texture2D
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar.position = Vector2(16.0, -6.0)
	_avatar.size = Vector2(150.0, 150.0)
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat.add_child(_avatar)


func _build_objective() -> void:
	_objective_panel = TextureRect.new()
	_objective_panel.name = "ObjectivePanel"
	_objective_panel.texture = load(HINTS_TEXTURE) as Texture2D
	_objective_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_objective_panel.stretch_mode = TextureRect.STRETCH_SCALE
	_objective_panel.anchor_left = 1.0
	_objective_panel.anchor_top = 0.0
	_objective_panel.anchor_right = 1.0
	_objective_panel.anchor_bottom = 0.0
	_objective_panel.offset_left = -360.0
	_objective_panel.offset_right = -24.0
	_objective_panel.offset_top = 120.0
	_objective_panel.offset_bottom = 260.0
	_objective_panel.modulate = Color(1, 1, 1, 0.92)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_objective_panel)

	_objective = Label.new()
	_objective.name = "Objective"
	_objective.set_anchors_preset(Control.PRESET_FULL_RECT)
	_objective.offset_left = 18.0
	_objective.offset_right = -18.0
	_objective.offset_top = 16.0
	_objective.offset_bottom = -16.0
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_objective.add_theme_font_size_override("font_size", 20)
	_objective.add_theme_color_override("font_color", Color(0.98, 0.9, 0.7))
	_objective_panel.add_child(_objective)


func _build_skip() -> void:
	_skip = Button.new()
	_skip.name = "SkipButton"
	_skip.text = "SKIP ▶▶"
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -140.0
	_skip.offset_right = -24.0
	_skip.offset_top = 18.0
	_skip.offset_bottom = 56.0
	_skip.pressed.connect(_on_skip_pressed)
	add_child(_skip)


# ---------------------------------------------------------------- 对外

func show_line(speaker: String, text: String) -> void:
	_chat.visible = true
	_speaker.text = speaker
	_speaker.visible = not speaker.is_empty()
	_avatar.visible = not speaker.is_empty()
	_text.text = text
	_set_busy(true)


func advance() -> void:
	if not _busy:
		return
	_hide_chat()
	_set_busy(false)
	advance_requested.emit()


func is_busy() -> bool:
	return _busy


# ---------------------------------------------------------------- 只读查询（测试/调试用）

func current_text() -> String:
	return _text.text if _text != null else ""


func current_speaker() -> String:
	return _speaker.text if _speaker != null else ""


func objective_text() -> String:
	return _objective.text if _objective != null else ""


func has_objective() -> bool:
	return _objective_panel != null and _objective_panel.visible


func has_background() -> bool:
	return _background != null and _background.visible


func show_objective(text: String) -> void:
	_objective.text = text
	_objective_panel.visible = not text.is_empty()


func hide_objective() -> void:
	_objective_panel.visible = false


func show_background(path: String) -> void:
	if path.is_empty():
		hide_background()
		return
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		push_error("StoryView: 剧情背景加载失败 %s" % path)
		return
	_background.texture = texture
	_background.visible = true


func hide_background() -> void:
	_background.visible = false
	_background.texture = null


func hide_all() -> void:
	_hide_chat()
	hide_objective()
	hide_background()
	_set_busy(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: int = (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			_on_skip_pressed()
		elif key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and _busy:
			advance()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and _busy:
		advance()


func _on_skip_pressed() -> void:
	_hide_chat()
	_set_busy(false)
	skip_requested.emit()


func _hide_chat() -> void:
	_chat.visible = false


func _set_busy(busy: bool) -> void:
	if _busy == busy:
		return
	_busy = busy
	busy_changed.emit(busy)
