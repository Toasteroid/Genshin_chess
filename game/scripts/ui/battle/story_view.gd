class_name StoryView
extends Control
## 剧本表现层：剧情背景 + 对话框（下 1/5）+ 说话人 + 头像框 + 「要求」提示 + SKIP。
##
## 只被场景调用、只发信号；不读战斗状态、不判规则（AGENTS §8.1）。
## 交互：点击对话区 / 空格 / 回车 = 推进；右上 SKIP（或 Esc）= 跳过当前一句。

signal busy_changed(busy: bool)
signal advance_requested()
signal skip_requested()
## 目标提示的「完成」按钮：由玩家确认自己已完成主观目标（例如找到合适掩体）。
signal objective_completed
## 对话期间非左键的鼠标事件（右键拖动/滚轮）：转给相机，不影响对话推进
signal camera_input(event: InputEvent)

## 对话底板/剧情头像框/圆形头像经 BattleStyle 统一取图（素材登记在集中清单里）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const CHAT_HEIGHT_RATIO: float = 0.2
## 目标提示：宽度与波次条对齐；高度按文字行数动态增长，不写死。
const OBJECTIVE_WIDTH: float = 252.0
const OBJECTIVE_TOP: float = 196.0
const OBJECTIVE_PAD_X: float = 14.0
const OBJECTIVE_PAD_TOP: float = 14.0
const OBJECTIVE_GAP: float = 8.0
const OBJECTIVE_BUTTON_H: float = 30.0
const OBJECTIVE_BUTTON_BOTTOM: float = 14.0
const OBJECTIVE_FONT_SIZE: int = 18
## 烘培后的圆形头像（tools/bake_story_art.py 生成）路径由 BattleStyle.circle_avatar_path 解析。
## 说话人 → 头像键（没有的角色只显示头像框，等美术补）
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const SPEAKER_ART: Dictionary = {
	"沃雅妮莎": "Vodyanitsa-support",
	"薇斯纳": "Vesna-strike",
	"阿廖莎": "Alyosha",
	"维萨戈·彼得罗夫三世": "Visage",
	"帕拉萨提·诺维亚六世": "Prasatige",
	"马克西姆·科兹耶夫十世": "Maxim",
	"安妮西娅·戈布诺夫五世": "Anisya",
}

var _background: TextureRect = null
var _chat: NinePatchRect = null
var _speaker: Label = null
var _text: Label = null
var _avatar: TextureRect = null
## 头像框里的圆形头像（没有对应角色的图时留空）
var _portrait: TextureRect = null
var _skip: Button = null
var _objective_panel: Panel = null
var _objective: Label = null
var _objective_done: Button = null
var _busy: bool = false
## 开场红框（纯表现；数据来自剧本 title_card/title_card_hide）
var _title_card: Control = null
var _title_card_panel: Panel = null
var _title_card_label: Label = null
var _title_card_active: bool = false


func _ready() -> void:
	name = "StoryView"
	# 必须连 offset 一起设：只设 anchors 会把 size 归零，子节点按 0 宽排版（曾把对话框挤成一条竖线）
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 根节点不吃鼠标：无对话时地图点击要落到 BattleScene；有对话时聊天框自己接
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_background()
	_build_chat()
	_build_objective()
	_build_skip()
	_build_title_card()
	_layout_chat()
	resized.connect(_layout_chat)
	hide_all()


## 头像框按「对话框高度的 1.4 倍」缩放，嵌在对话框左侧；文字从头像右侧开始排
func _layout_chat() -> void:
	if _chat == null or _avatar == null:
		return
	var viewport_h: float = get_viewport_rect().size.y
	var chat_h: float = maxf(80.0, viewport_h * CHAT_HEIGHT_RATIO - 12.0)
	# 用户口径（2026-11-29 截图）：头像框更大、整体再往右上提，圆心上移约到对话框顶边上方
	var diameter: float = chat_h * 1.6
	var center: Vector2 = Vector2(diameter * 0.5 + 18.0, chat_h * 0.09)
	_avatar.size = Vector2(diameter, diameter)
	_avatar.position = center - Vector2(diameter * 0.5, diameter * 0.5)
	var inner: float = diameter * 0.82
	_portrait.size = Vector2(inner, inner)
	_portrait.position = _avatar.position + Vector2((diameter - inner) * 0.5, (diameter - inner) * 0.5)
	var text_left: float = diameter + 44.0
	_speaker.position = Vector2(text_left, 26.0)
	_text.offset_left = text_left
	_text.offset_top = 66.0
	_text.offset_right = -28.0
	_text.offset_bottom = -16.0


func _build_background() -> void:
	_background = TextureRect.new()
	_background.name = "Background"
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.visible = false
	add_child(_background)


func _build_chat() -> void:
	# 九宫格：493×293 的边框直接拉满 1920 会把角撑变形，必须保留角
	_chat = NinePatchRect.new()
	_chat.name = "ChatFrame"
	_chat.texture = BattleStyleClass.chat_frame_texture()
	var chat_slice: Dictionary = BattleStyleClass.chat_frame_slice()
	_chat.patch_margin_left = int(float(chat_slice.get("left", 0.0)))
	_chat.patch_margin_right = int(float(chat_slice.get("right", 0.0)))
	_chat.patch_margin_top = int(float(chat_slice.get("top", 0.0)))
	_chat.patch_margin_bottom = int(float(chat_slice.get("bottom", 0.0)))
	_chat.anchor_left = 0.0
	_chat.anchor_top = 1.0 - CHAT_HEIGHT_RATIO
	_chat.anchor_right = 1.0
	_chat.anchor_bottom = 1.0
	_chat.offset_left = 24.0
	_chat.offset_right = -24.0
	_chat.offset_top = 0.0
	_chat.offset_bottom = -12.0
	_chat.mouse_filter = Control.MOUSE_FILTER_STOP
	_chat.gui_input.connect(_on_chat_gui_input)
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
	_text.offset_top = 66.0
	_text.offset_bottom = -20.0
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 20)
	_chat.add_child(_text)

	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.position = Vector2(28.0, 12.0)
	_portrait.size = Vector2(126.0, 126.0)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat.add_child(_portrait)

	_avatar = TextureRect.new()
	_avatar.name = "AvatarFrame"
	_avatar.texture = BattleStyleClass.story_avatar_frame_texture()
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar.position = Vector2(16.0, 0.0)
	_avatar.size = Vector2(150.0, 150.0)
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat.add_child(_avatar)


func _build_objective() -> void:
	# 用真正的圆角面板，而不是把 hints.png 的装饰线拉长：
	# 面板主体随内容动态变化，按钮自然被包在蓝色边框里面。
	_objective_panel = Panel.new()
	_objective_panel.name = "ObjectivePanel"
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.09, 0.16, 0.93)
	panel_style.border_color = Color(0.30, 0.66, 0.98, 0.98)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.shadow_color = Color(0.12, 0.42, 0.86, 0.20)
	panel_style.shadow_size = 8
	_objective_panel.add_theme_stylebox_override("panel", panel_style)
	_objective_panel.anchor_left = 1.0
	_objective_panel.anchor_top = 0.0
	_objective_panel.anchor_right = 1.0
	_objective_panel.anchor_bottom = 0.0
	# 与上方波次条同宽（-276..-24 = 252px），并在它正下方；高度在 show 时按内容算。
	_objective_panel.offset_left = -276.0
	_objective_panel.offset_right = -24.0
	_objective_panel.offset_top = OBJECTIVE_TOP
	_objective_panel.offset_bottom = OBJECTIVE_TOP + 96.0
	_objective_panel.modulate = Color(1, 1, 1, 1.0)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_objective_panel)

	_objective = Label.new()
	_objective.name = "Objective"
	_objective.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_objective.offset_left = OBJECTIVE_PAD_X
	_objective.offset_right = -OBJECTIVE_PAD_X
	_objective.offset_top = OBJECTIVE_PAD_TOP
	_objective.offset_bottom = -(OBJECTIVE_BUTTON_H + OBJECTIVE_BUTTON_BOTTOM + OBJECTIVE_GAP)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_objective.add_theme_font_size_override("font_size", OBJECTIVE_FONT_SIZE)
	_objective.add_theme_color_override("font_color", Color.WHITE)
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.add_child(_objective)

	_objective_done = Button.new()
	_objective_done.name = "ObjectiveDone"
	_objective_done.text = "完成"
	_objective_done.anchor_left = 1.0
	_objective_done.anchor_top = 1.0
	_objective_done.anchor_right = 1.0
	_objective_done.anchor_bottom = 1.0
	_objective_done.offset_left = -78.0
	_objective_done.offset_top = -(OBJECTIVE_BUTTON_H + OBJECTIVE_BUTTON_BOTTOM)
	_objective_done.offset_right = -12.0
	_objective_done.offset_bottom = -OBJECTIVE_BUTTON_BOTTOM
	_objective_done.focus_mode = Control.FOCUS_NONE
	_objective_done.add_theme_font_size_override("font_size", 16)
	_objective_done.add_theme_color_override("font_color", Color.WHITE)
	var normal: StyleBoxFlat = _soft_button_box(Color(0.10, 0.22, 0.36, 0.88), Color(0.42, 0.72, 0.98, 0.9))
	var hover: StyleBoxFlat = _soft_button_box(Color(0.16, 0.33, 0.52, 0.95), Color(0.56, 0.84, 1.0, 1.0))
	var pressed: StyleBoxFlat = _soft_button_box(Color(0.08, 0.18, 0.30, 0.98), Color(0.36, 0.62, 0.88, 1.0))
	_objective_done.add_theme_stylebox_override("normal", normal)
	_objective_done.add_theme_stylebox_override("hover", hover)
	_objective_done.add_theme_stylebox_override("pressed", pressed)
	_objective_done.add_theme_stylebox_override("focus", normal)
	_objective_done.pressed.connect(_on_objective_done_pressed)
	_objective_panel.add_child(_objective_done)


func _soft_button_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	return box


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
	_skip.pressed.connect(skip)
	_skip.visible = false   # 默认隐藏：只有开发者模式才出现（见 refresh_skip_visibility）
	add_child(_skip)
	refresh_skip_visibility()


## 开场红框：暗红描边的居中窗口（纯表现，父节点 IGNORE；点击由 _input/busy 拦截）。
func _build_title_card() -> void:
	_title_card = Control.new()
	_title_card.name = "TitleCard"
	_title_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_card)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.015, 0.008, 0.008, 0.90)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_card.add_child(backdrop)
	_title_card_panel = Panel.new()
	_title_card_panel.name = "RedFrame"
	_title_card_panel.anchor_left = 0.5
	_title_card_panel.anchor_top = 0.5
	_title_card_panel.anchor_right = 0.5
	_title_card_panel.anchor_bottom = 0.5
	_title_card_panel.offset_left = -470.0
	_title_card_panel.offset_top = -130.0
	_title_card_panel.offset_right = 470.0
	_title_card_panel.offset_bottom = 130.0
	_title_card_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.012, 0.012, 0.97)
	box.border_color = Color(0.86, 0.12, 0.10, 1.0)
	box.set_border_width_all(4)
	box.set_corner_radius_all(4)
	box.shadow_color = Color(0.85, 0.08, 0.05, 0.48)
	box.shadow_size = 24
	_title_card_panel.add_theme_stylebox_override("panel", box)
	_title_card.add_child(_title_card_panel)
	_title_card_label = Label.new()
	_title_card_label.name = "TitleCardText"
	_title_card_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_card_label.offset_left = 54.0
	_title_card_label.offset_right = -54.0
	_title_card_label.offset_top = 36.0
	_title_card_label.offset_bottom = -36.0
	_title_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_card_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_card_label.add_theme_font_size_override("font_size", 30)
	_title_card_label.add_theme_color_override("font_color", Color(0.97, 0.92, 0.88, 1.0))
	_title_card_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_card_panel.add_child(_title_card_label)
	_title_card.visible = false


# ---------------------------------------------------------------- 对外

## 开场红框：显示/隐藏由剧本 title_card / title_card_hide 控制；停留时长由剧本 wait time 控制。
func show_title_card(text: String) -> void:
	if _title_card == null:
		return
	_title_card_label.text = text
	_title_card.visible = true
	_title_card_active = true
	_hide_chat()
	_set_busy(true)


func hide_title_card() -> void:
	if _title_card != null:
		_title_card.visible = false
	if not _title_card_active:
		return
	_title_card_active = false
	if not _chat.visible:
		_set_busy(false)


func has_title_card() -> bool:
	return _title_card != null and _title_card.visible


func title_card_text() -> String:
	return _title_card_label.text if _title_card_label != null else ""


func title_card_border_color() -> Color:
	if _title_card_panel == null:
		return Color(0, 0, 0, 0)
	var box: StyleBoxFlat = _title_card_panel.get_theme_stylebox("panel") as StyleBoxFlat
	return box.border_color if box != null else Color(0, 0, 0, 0)


## portrait_key 可显式指定（say.portrait）；缺省按说话人表查；没有对应图的角色只显示框。
func show_line(speaker: String, text: String, portrait_key: String = "") -> void:
	_chat.visible = true
	_speaker.text = speaker
	_speaker.visible = not speaker.is_empty()
	_avatar.visible = not speaker.is_empty()
	var key: String = portrait_key if not portrait_key.is_empty() else str(SPEAKER_ART.get(speaker, ""))
	_apply_portrait(key)
	_text.text = text
	_set_busy(true)


func _apply_portrait(key: String) -> void:
	if key.is_empty():
		_portrait.texture = null
		_portrait.visible = false
		return
	var circle_path: String = BattleStyleClass.circle_avatar_path(key)
	var circle: Texture2D = load(circle_path) as Texture2D if ResourceLoader.exists(circle_path) else null
	_portrait.texture = circle
	_portrait.visible = circle != null


func advance() -> void:
	if _title_card_active:
		return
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


## 任务面板有两个**互不覆盖**的来源（一份面板，各写各的那一半）：
##   · 主文案 ← 剧本 objective_set（章节写的任务）
##   · 进度后缀 ← MissionObjectives（数据档位，见 show_objective_progress）
## 以前两者都写 _objective.text，谁后写谁赢 —— 会在营救章把剧本任务吞掉（2026-12-13 查平行系统）。
var _objective_base: String = ""
var _objective_suffix: String = ""
## 「完成」按钮只给主观任务（剧本声明 manual_done 的那些）
var _manual_done: bool = false


func show_objective(text: String, manual_done: bool = false) -> void:
	_objective_base = text
	_manual_done = manual_done
	_apply_objective_text()


func _apply_objective_text() -> void:
	var text: String = _objective_base
	if not _objective_suffix.is_empty():
		text = _objective_suffix if text.is_empty() else "%s（%s）" % [text, _objective_suffix]
	_objective.text = text
	var visible_now: bool = not text.is_empty()
	_layout_objective(text, _manual_done)
	_objective_panel.visible = visible_now
	# 「完成」只给“玩家主观判断完成”的任务加；普通 objective_set 不显示按钮。
	_objective_done.visible = visible_now and _manual_done


## 按文字实际行数算高度：蓝框随内容向下延伸，文字顶部留出 PAD_TOP。
func _layout_objective(text: String, manual_done: bool = false) -> void:
	var font: Font = _objective.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var inner_width: float = OBJECTIVE_WIDTH - 2.0 * OBJECTIVE_PAD_X
	var text_h: float = 22.0
	if font != null and not text.is_empty():
		text_h = font.get_multiline_string_size(
			text, HORIZONTAL_ALIGNMENT_CENTER, inner_width, OBJECTIVE_FONT_SIZE).y
	var panel_h: float = 0.0
	if manual_done:
		panel_h = OBJECTIVE_PAD_TOP + text_h + OBJECTIVE_GAP + OBJECTIVE_BUTTON_H + OBJECTIVE_BUTTON_BOTTOM
		_objective.offset_bottom = -(OBJECTIVE_BUTTON_H + OBJECTIVE_BUTTON_BOTTOM + OBJECTIVE_GAP)
	else:
		panel_h = OBJECTIVE_PAD_TOP + text_h + OBJECTIVE_PAD_TOP
		_objective.offset_bottom = -OBJECTIVE_PAD_TOP
	panel_h = maxf(panel_h, 72.0)
	_objective_panel.offset_top = OBJECTIVE_TOP
	_objective_panel.offset_bottom = OBJECTIVE_TOP + panel_h
	_objective.offset_top = OBJECTIVE_PAD_TOP


## 救援关的任务栏实时计数：已救 X + 三档阈值（达成打勾）。
## 与 objective_set 共用同一块面板与排版 —— 不新建第二套 HUD（AGENTS §8.6）。
func show_objective_progress(objectives: Dictionary, rescued: int) -> void:
	if objectives.is_empty():
		return
	_objective_suffix = MissionObjectives.progress_text(objectives, rescued)
	_apply_objective_text()


func hide_objective() -> void:
	_objective_panel.visible = false
	_objective_done.visible = false
	_objective_suffix = ""


func objective_done_button() -> Button:
	return _objective_done


func _on_objective_done_pressed() -> void:
	hide_objective()
	objective_completed.emit()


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
	hide_title_card()
	_hide_chat()
	hide_objective()
	hide_background()
	_portrait.visible = false
	_portrait.texture = null
	_set_busy(false)


## 聊天框本身接点击：根节点已设为 IGNORE，不能只靠 _unhandled_input
func _on_chat_gui_input(event: InputEvent) -> void:
	if not _busy:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		advance()


## 对话期间全局接管左键：在 GUI 分发之前吃掉，地图/HUD 都收不到；
## 只处理左键，右键/中键/滚轮的拖动和缩放完全不碰。
func _input(event: InputEvent) -> void:
	if not _busy:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
			camera_input.emit(event)
			return
		# 右上 SKIP 仍要能点；其余任何左键都只推进对话
		if _skip != null and _skip.visible and _skip.get_global_rect().has_point(mb.position):
			return
		get_viewport().set_input_as_handled()
		advance()
	elif event is InputEventMouseMotion:
		camera_input.emit(event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: int = (event as InputEventKey).keycode
		# ESC 不在这里处理：它归战斗场景唯一所有（暂停菜单）。
		# 以前这里 ESC=skip，和场景的 ESC 菜单抢同一颗键 —— 对话中按 ESC 会把台词跳掉。
		# 跳过仍可用右上 SKIP 按钮（_skip）或测试直接调 skip()。
		if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and _busy:
			advance()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _busy and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			advance()


## SKIP 按钮：只把请求发给 host。
## 由 host 判定语义：剧情中 = 跳过「当前连续对话段」；非剧情中 = 跳到下一章节节点（需开发者模式）。
## 不在这里先关面板/清忙 —— 否则 host 无法区分"在对话里"和"在战斗里"。
func skip() -> void:
	skip_requested.emit()


## host 确认后调用：丢掉当前这一句的表现（关面板 + 解除忙），不动剧本进度。
## SKIP 按钮可见性（用户口径 2026-12-06，回滚版）：
##   只有勾选开发者模式才显示；未勾选**一律不显示、点不到**（剧情里也一样）。
##   SKIP 的语义回到最开始：跳到下一个章节节点（StoryRunner.skip_chapter）。
func refresh_skip_visibility() -> void:
	if _skip == null:
		return
	_skip.visible = DevModeClass.is_enabled()


func _hide_chat() -> void:
	_chat.visible = false


func _set_busy(busy: bool) -> void:
	if _busy == busy:
		return
	_busy = busy
	refresh_skip_visibility()
	# 根节点始终 IGNORE：左键由 _input 全局接管，右键/滚轮留给相机。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy_changed.emit(busy)
