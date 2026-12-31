class_name AiDebugLogPanel
extends Control
signal closed
## 2026-12-31：Vesna's Operation Room 全屏 AI 决策日志（表现层，只读；不暂停战斗）。
## 背景/标题底图来自 game_material 已通过候选；标题为黑金渐变蒙版艺术字（fill 底图 + 字形蒙版 shader）。
## 数据只读 BattleScenario.ai_decision_log（含 actor_cell/path/candidates/score_items）；
## 时间轴最新在上、点击查看候选/评分；小棋盘实时读取当前战场 + 选中决策的路径/目标/落点。

const Explainer = preload("res://scripts/core/ai/ai_decision_explainer.gd")
const MiniBoardClass = preload("res://scripts/ui/battle/ai_log_mini_board.gd")
const BG_PATH: String = "res://assets/ui/button/ai_log_background.png"
const TITLE_FILL_PATH: String = "res://assets/ui/button/ai_log_title_fill.png"
const TITLE_MASK_PATH: String = "res://data/ui/ai_log_title_mask.png"
const TITLE_SHADER_PATH: String = "res://shaders/ai_log_title_mask.gdshader"
const TITLE_TEXT: String = "Vesna's Operation Room"
const FONT_BODY: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"
const FONT_SERIF: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const FONT_DISPLAY: String = "res://assets/fonts/BebasNeue-Regular.ttf"

const GOLD: Color = Color(0.98, 0.83, 0.30, 1.0)
const GOLD_BRIGHT: Color = Color(1.0, 0.91, 0.62, 1.0)
const TEXT: Color = Color(0.93, 0.95, 0.97, 1.0)
const MUTED: Color = Color(0.68, 0.74, 0.80, 1.0)
const DIM: Color = Color(0.50, 0.56, 0.62, 1.0)
const GREEN: Color = Color(0.56, 0.88, 0.70, 1.0)
const PANEL_BG: Color = Color(0.018, 0.022, 0.028, 0.80)
const PANEL_BORDER: Color = Color(0.80, 0.63, 0.28, 0.55)

var _host: Node = null
var _tick: int = 0
var _last_signature: String = ""
var _selected_seq: int = -1
var _follow_latest: bool = true
var _last_detail_key: String = ""
var _font_cache: Dictionary = {}
var _entries_cache: Array = []

## 背景 / 标题
var background_rect: TextureRect = null
var background_fallback: ColorRect = null
var title_texture: TextureRect = null
var title_mask_material: ShaderMaterial = null
var title_fallback_label: Label = null
var close_button: Button = null
var live_label: Label = null
var meta_label: Label = null
## 时间轴
var timeline_scroll: ScrollContainer = null
var timeline_box: VBoxContainer = null
var timeline_count_label: Label = null
var empty_label: Label = null
## 详情 / 候选
var detail_title: Label = null
var detail_action: Label = null
var detail_reason: Label = null
var detail_meta: Label = null
var score_box: VBoxContainer = null
var candidate_title: Label = null
var candidate_box: VBoxContainer = null
## 小棋盘
var board_view: AiLogMiniBoard = null
## 每行：{seq:int, entry:Dictionary, button:Button}
var rows: Array = []


func _init() -> void:
	name = "AiDebugLogPanel"
	visible = false
	z_index = 200
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _font(path: String) -> Font:
	if _font_cache.has(path):
		return _font_cache[path] as Font
	var f: Font = load(path) as Font if ResourceLoader.exists(path) else null
	if f == null:
		f = ThemeDB.fallback_font
	_font_cache[path] = f
	return f


func _label(text: String, color: Color = TEXT, size: int = 13, font_path: String = FONT_BODY, wrap: bool = true) -> Label:
	var label: Label = Label.new()
	label.text = Explainer.sanitize_for_ui(text)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font", _font(font_path))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _panel_style(bg: Color = PANEL_BG, border: Color = PANEL_BORDER, border_left: int = 1) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_left
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	return sb


func _build_ui() -> void:
	# 背景图 + 轻微暗化，保证前景文本可读
	background_fallback = ColorRect.new()
	background_fallback.name = "BackgroundFallback"
	background_fallback.color = Color(0.020, 0.024, 0.030, 1.0)
	background_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background_fallback)
	background_rect = TextureRect.new()
	background_rect.name = "BackgroundArt"
	background_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_tex: Texture2D = load(BG_PATH) as Texture2D if ResourceLoader.exists(BG_PATH) else null
	if bg_tex != null:
		background_rect.texture = bg_tex
	else:
		push_warning("AiDebugLogPanel: 缺少 AI 日志背景图 %s，使用纯色回退" % BG_PATH)
	add_child(background_rect)
	var dim: ColorRect = ColorRect.new()
	dim.name = "ReadabilityDim"
	dim.color = Color(0.010, 0.012, 0.016, 0.26)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "OuterMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)
	var main: VBoxContainer = VBoxContainer.new()
	main.name = "Main"
	main.add_theme_constant_override("separation", 12)
	margin.add_child(main)

	# ---------------- Header ----------------
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 16)
	main.add_child(header)
	var title_box: VBoxContainer = VBoxContainer.new()
	title_box.name = "TitleBox"
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 4)
	header.add_child(title_box)
	title_texture = TextureRect.new()
	title_texture.name = "TitleArt"
	title_texture.custom_minimum_size = Vector2(768, 120)
	title_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_texture.stretch_mode = TextureRect.STRETCH_SCALE
	title_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_texture.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fill_tex: Texture2D = load(TITLE_FILL_PATH) as Texture2D if ResourceLoader.exists(TITLE_FILL_PATH) else null
	var mask_tex: Texture2D = load(TITLE_MASK_PATH) as Texture2D if ResourceLoader.exists(TITLE_MASK_PATH) else null
	var title_shader: Shader = load(TITLE_SHADER_PATH) as Shader if ResourceLoader.exists(TITLE_SHADER_PATH) else null
	if fill_tex != null and mask_tex != null and title_shader != null:
		title_mask_material = ShaderMaterial.new()
		title_mask_material.shader = title_shader
		title_mask_material.set_shader_parameter("mask_tex", mask_tex)
		title_texture.texture = fill_tex
		title_texture.material = title_mask_material
		title_box.add_child(title_texture)
	else:
		push_warning("AiDebugLogPanel: 标题蒙版资源缺失（fill=%s mask=%s shader=%s），使用文字回退" % [
			str(fill_tex != null), str(mask_tex != null), str(title_shader != null)])
		title_texture.visible = false
		title_fallback_label = _label(TITLE_TEXT, GOLD_BRIGHT, 48, FONT_SERIF, false)
		title_box.add_child(title_fallback_label)
	var subtitle: Label = _label("AI 决策日志，实时监控，不暂停战斗", MUTED, 13, FONT_BODY, false)
	subtitle.name = "Subtitle"
	title_box.add_child(subtitle)

	var right_box: VBoxContainer = VBoxContainer.new()
	right_box.name = "HeaderRight"
	right_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	right_box.add_theme_constant_override("separation", 6)
	header.add_child(right_box)
	live_label = _label("实时监视中", GREEN, 14, FONT_BODY, false)
	live_label.name = "LiveLabel"
	live_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_box.add_child(live_label)
	meta_label = _label("", GOLD, 13, FONT_BODY, false)
	meta_label.name = "MetaLabel"
	meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_box.add_child(meta_label)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "返回战场（ESC）"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_button.custom_minimum_size = Vector2(164, 36)
	close_button.add_theme_font_override("font", _font(FONT_BODY))
	close_button.add_theme_font_size_override("font_size", 13)
	close_button.add_theme_color_override("font_color", GOLD_BRIGHT)
	close_button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	close_button.add_theme_stylebox_override("normal", _panel_style(Color(0.08, 0.065, 0.035, 0.92), Color(0.92, 0.75, 0.36, 0.80), 2))
	close_button.add_theme_stylebox_override("hover", _panel_style(Color(0.14, 0.11, 0.055, 0.96), Color(1.0, 0.86, 0.50, 0.95), 2))
	close_button.add_theme_stylebox_override("pressed", _panel_style(Color(0.05, 0.04, 0.02, 0.96), Color(0.98, 0.83, 0.30, 1.0), 2))
	close_button.pressed.connect(_on_close_pressed)
	right_box.add_child(close_button)

	# ---------------- Body 三栏 ----------------
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main.add_child(body)

	# 左：时间轴
	var timeline_panel: PanelContainer = PanelContainer.new()
	timeline_panel.name = "TimelinePanel"
	timeline_panel.add_theme_stylebox_override("panel", _panel_style())
	timeline_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	timeline_panel.size_flags_stretch_ratio = 0.32
	timeline_panel.custom_minimum_size = Vector2(360, 0)
	body.add_child(timeline_panel)
	var tl_box: VBoxContainer = VBoxContainer.new()
	tl_box.name = "TimelineInner"
	tl_box.add_theme_constant_override("separation", 8)
	timeline_panel.add_child(tl_box)
	var tl_head: HBoxContainer = HBoxContainer.new()
	tl_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_box.add_child(tl_head)
	var tl_title: Label = _label("行动时间轴", GOLD_BRIGHT, 18, FONT_SERIF, false)
	tl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl_head.add_child(tl_title)
	timeline_count_label = _label("0 条", MUTED, 12, FONT_BODY, false)
	timeline_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tl_head.add_child(timeline_count_label)
	empty_label = _label("暂无 AI 决策记录，等待 AI 行动…", MUTED, 13, FONT_BODY, true)
	empty_label.name = "EmptyHint"
	tl_box.add_child(empty_label)
	timeline_scroll = ScrollContainer.new()
	timeline_scroll.name = "TimelineScroll"
	timeline_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	timeline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tl_box.add_child(timeline_scroll)
	timeline_box = VBoxContainer.new()
	timeline_box.name = "TimelineBox"
	timeline_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline_box.add_theme_constant_override("separation", 5)
	timeline_scroll.add_child(timeline_box)

	# 中：小棋盘
	var board_panel: PanelContainer = PanelContainer.new()
	board_panel.name = "BoardPanel"
	board_panel.add_theme_stylebox_override("panel", _panel_style())
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_stretch_ratio = 0.40
	board_panel.custom_minimum_size = Vector2(440, 0)
	body.add_child(board_panel)
	var bd_box: VBoxContainer = VBoxContainer.new()
	bd_box.name = "BoardInner"
	bd_box.add_theme_constant_override("separation", 8)
	board_panel.add_child(bd_box)
	var bd_head: HBoxContainer = HBoxContainer.new()
	bd_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bd_box.add_child(bd_head)
	var bd_title: Label = _label("战场态势", GOLD_BRIGHT, 18, FONT_SERIF, false)
	bd_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bd_head.add_child(bd_title)
	bd_head.add_child(_label("实时 MINI BOARD", MUTED, 12, FONT_DISPLAY, false))
	board_view = MiniBoardClass.new()
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bd_box.add_child(board_view)

	# 右：决策详情与候选
	var detail_panel: PanelContainer = PanelContainer.new()
	detail_panel.name = "DetailPanel"
	detail_panel.add_theme_stylebox_override("panel", _panel_style())
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_stretch_ratio = 0.32
	detail_panel.custom_minimum_size = Vector2(380, 0)
	body.add_child(detail_panel)
	var detail_scroll: ScrollContainer = ScrollContainer.new()
	detail_scroll.name = "DetailScroll"
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(detail_scroll)
	var detail_inner: VBoxContainer = VBoxContainer.new()
	detail_inner.name = "DetailInner"
	detail_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_inner.add_theme_constant_override("separation", 7)
	detail_scroll.add_child(detail_inner)
	detail_title = _label("决策详情", GOLD_BRIGHT, 18, FONT_SERIF, false)
	detail_inner.add_child(detail_title)
	detail_action = _label("等待选择一条决策记录", GOLD, 15, FONT_BODY, true)
	detail_inner.add_child(detail_action)
	detail_reason = _label("", MUTED, 12, FONT_BODY, true)
	detail_inner.add_child(detail_reason)
	detail_meta = _label("", TEXT, 12, FONT_BODY, true)
	detail_inner.add_child(detail_meta)
	var score_title: Label = _label("评分构成", GOLD_BRIGHT, 14, FONT_SERIF, false)
	detail_inner.add_child(score_title)
	score_box = VBoxContainer.new()
	score_box.name = "ScoreBox"
	score_box.add_theme_constant_override("separation", 3)
	detail_inner.add_child(score_box)
	candidate_title = _label("候选排名", GOLD_BRIGHT, 14, FONT_SERIF, false)
	detail_inner.add_child(candidate_title)
	candidate_box = VBoxContainer.new()
	candidate_box.name = "CandidateBox"
	candidate_box.add_theme_constant_override("separation", 5)
	detail_inner.add_child(candidate_box)

	var footer: Label = _label("数据源：BattleScenario.ai_decision_log（只读）；时间轴最新在上；点击条目查看候选与小棋盘；背景与标题底图来自 game_material 已通过候选。", DIM, 11, FONT_BODY, false)
	footer.name = "FooterHint"
	main.add_child(footer)


func setup(host: Node) -> void:
	_host = host


func _on_close_pressed() -> void:
	close_panel()


func close_panel() -> void:
	hide_panel()
	closed.emit()


func _log() -> AiDecisionLog:
	if _host == null or _host.get("scenario") == null:
		return null
	return _host.scenario.ai_decision_log as AiDecisionLog


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		hide_panel()
	else:
		show_panel()


func show_panel() -> void:
	visible = true
	_follow_latest = true
	_selected_seq = -1
	_last_signature = ""
	_last_detail_key = ""
	if get_parent() != null:
		get_parent().move_child(self, get_parent().get_child_count() - 1)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


func hide_panel() -> void:
	visible = false


func tick() -> void:
	_tick += 1
	if visible and _tick % 6 == 0:
		refresh()


func _entry_by_seq(entries: Array, seq: int) -> Dictionary:
	for raw: Variant in entries:
		var e: Dictionary = raw as Dictionary
		if int(e.get("seq", -1)) == seq:
			return e
	return {}


func refresh() -> void:
	if not visible:
		return
	var log: AiDecisionLog = _log()
	var entries: Array = []
	if log != null:
		entries = log.entries()
		entries.reverse()
	_entries_cache = entries
	var top_seq: int = int((entries[0] as Dictionary).get("seq", 0)) if not entries.is_empty() else 0
	var signature: String = "%d:%d" % [entries.size(), top_seq]
	if _follow_latest or _selected_seq < 0:
		_selected_seq = top_seq
	elif _entry_by_seq(entries, _selected_seq).is_empty():
		_selected_seq = top_seq
	if signature != _last_signature:
		_last_signature = signature
		_rebuild_timeline(entries)
	var round_now: int = 0
	var session: Variant = _host.get("session") if _host != null else null
	if session != null and session.has_method("round_number"):
		round_now = int(session.round_number())
	live_label.text = "实时监视中"
	meta_label.text = Explainer.sanitize_for_ui("第 %d 回合，%d 条决策记录，最新 #%d" % [round_now, entries.size(), top_seq])
	var selected: Dictionary = _entry_by_seq(entries, _selected_seq)
	var detail_key: String = "%d:%s" % [_selected_seq, signature]
	if detail_key != _last_detail_key:
		_last_detail_key = detail_key
		_apply_detail(selected)
	_refresh_board_live(selected)


func _row_button_style(selected: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.095, 0.04, 0.88) if selected else Color(0.030, 0.038, 0.048, 0.72)
	sb.border_color = Color(0.96, 0.80, 0.38, 0.95) if selected else Color(0.45, 0.50, 0.56, 0.24)
	sb.border_width_left = 4 if selected else 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb


func _rebuild_timeline(entries: Array) -> void:
	for child: Node in timeline_box.get_children():
		timeline_box.remove_child(child)
		child.queue_free()
	rows.clear()
	empty_label.visible = entries.is_empty()
	timeline_scroll.visible = not entries.is_empty()
	timeline_count_label.text = Explainer.sanitize_for_ui("%d 条，最新在上" % entries.size())
	for raw: Variant in entries:
		var e: Dictionary = raw as Dictionary
		var seq: int = int(e.get("seq", 0))
		var btn: Button = Button.new()
		btn.name = "Entry%d" % seq
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.add_theme_font_override("font", _font(FONT_BODY))
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", GOLD_BRIGHT if seq == _selected_seq else TEXT)
		btn.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
		var selected: bool = seq == _selected_seq
		btn.add_theme_stylebox_override("normal", _row_button_style(selected))
		btn.add_theme_stylebox_override("hover", _row_button_style(selected))
		btn.add_theme_stylebox_override("pressed", _row_button_style(true))
		btn.text = _summary(e)
		btn.tooltip_text = Explainer.sanitize_for_ui(str(e.get("label", "")))
		btn.pressed.connect(_select_seq.bind(seq))
		timeline_box.add_child(btn)
		rows.append({"seq": seq, "entry": e, "button": btn})


func _select_seq(seq: int) -> void:
	if seq == _selected_seq:
		_follow_latest = true
	else:
		_selected_seq = seq
		_follow_latest = false
	_last_signature = ""
	refresh()


## 测试辅助：选中当前展示顺序的第 index 行（0 = 最新）。
func toggle_row(index: int) -> void:
	if index < 0 or index >= rows.size():
		return
	var info: Dictionary = rows[index] as Dictionary
	_select_seq(int(info.get("seq", -1)))


func _summary(e: Dictionary) -> String:
	var role_id: String = str(e.get("role_id", ""))
	var dir_id: String = str(e.get("directive_id", ""))
	var role_disp: String = Explainer.role_display_name(role_id)
	var dir_disp: String = Explainer.directive_display_name(dir_id)
	var role_part: String = role_disp if not role_disp.is_empty() else "未知"
	var dir_part: String = dir_disp if not dir_disp.is_empty() else "无"
	var action: String = str(e.get("action", ""))
	var tail: String = ""
	var target_id: int = int(e.get("target_unit_id", -1))
	var dest: Vector2i = e.get("dest_cell", Vector2i(-1, -1)) as Vector2i if e.get("dest_cell", null) is Vector2i else Vector2i(-1, -1)
	if target_id >= 0:
		tail = " 目标 u%d" % target_id
	elif dest.x >= 0:
		tail = " 落点 (%d,%d)" % [dest.x, dest.y]
	return Explainer.sanitize_for_ui("#%d R%d u%d %s %s %s%s 评分 %.1f" % [
		int(e.get("seq", 0)), int(e.get("round", 0)), int(e.get("unit_id", -1)),
		role_part, dir_part, _action_zh(action), tail, float(e.get("score", 0.0))])


func _action_zh(action: String) -> String:
	match action:
		"ATTACK": return "开火"
		"COMBO": return "连击"
		"MOVE": return "移动"
		"OVERWATCH": return "监视"
		"RELOAD": return "换弹"
		"HEAL": return "治疗"
		"OPEN_DOOR": return "开门"
		"CROUCH": return "蹲伏"
		"END_TURN": return "结束回合"
		"SKILL_AIM", "SKILL_DEFENSE", "SKILL_BURN", "SKILL_AREA", "SKILL_BASH", "SKILL_ROCKET", \
		"SKILL_SHIELD", "SKILL_CONTROL", "SKILL_STORM", "SKILL_MELEE_BURST", "SKILL_ALLY_BUFF", "SKILL_SUMMON":
			return "技能"
	return action


func _unit_name(uid: int) -> String:
	if _host == null or _host.get("scenario") == null or uid < 0:
		return "u%d" % uid
	var scenario: BattleScenario = _host.scenario as BattleScenario
	var nm: String = str(scenario.name_of(uid)) if scenario.has_method("name_of") else ""
	return Explainer.sanitize_for_ui(nm if not nm.is_empty() else ("u%d" % uid))


func _clear_box(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _cell_text(raw: Variant) -> String:
	if raw is Vector2i:
		var v: Vector2i = raw as Vector2i
		return "(%d,%d)" % [v.x, v.y] if v.x >= 0 else ""
	if raw is Array and (raw as Array).size() == 2:
		return "(%d,%d)" % [int((raw as Array)[0]), int((raw as Array)[1])]
	return ""


func _apply_detail(e: Dictionary) -> void:
	_clear_box(score_box)
	_clear_box(candidate_box)
	if e.is_empty():
		detail_title.text = "决策详情"
		detail_action.text = "等待 AI 行动记录…"
		detail_reason.text = ""
		detail_meta.text = ""
		candidate_title.text = "候选排名"
		candidate_box.add_child(_label("暂无候选数据", DIM, 12, FONT_BODY, true))
		return
	var uid: int = int(e.get("unit_id", -1))
	var action: String = str(e.get("action", ""))
	var role_disp: String = Explainer.role_display_name(str(e.get("role_id", "")))
	var dir_disp: String = Explainer.directive_display_name(str(e.get("directive_id", "")))
	detail_title.text = Explainer.sanitize_for_ui("决策详情 #%d" % int(e.get("seq", 0)))
	var act_text: String = _action_zh(action)
	var extra: PackedStringArray = PackedStringArray()
	var target_id: int = int(e.get("target_unit_id", -1))
	if target_id >= 0:
		extra.append("目标 %s (u%d)" % [_unit_name(target_id), target_id])
	var dest_raw: Variant = e.get("dest_cell", Vector2i(-1, -1))
	var dest_text: String = _cell_text(dest_raw)
	if not dest_text.is_empty():
		extra.append("落点 " + dest_text)
	var path_raw: Variant = e.get("path", [])
	if path_raw is Array and not (path_raw as Array).is_empty():
		extra.append("路径 %d 步" % (path_raw as Array).size())
	var skill_label: String = str(e.get("skill_label", ""))
	var skill_id: String = str(e.get("skill_id", ""))
	if not skill_label.is_empty():
		extra.append("技能 " + skill_label)
	elif not skill_id.is_empty():
		extra.append("技能")
	detail_action.text = Explainer.sanitize_for_ui("第 %d 回合，%s (u%d)：%s%s" % [
		int(e.get("round", 0)), _unit_name(uid), uid, act_text,
		("，" + "，".join(extra)) if not extra.is_empty() else ""])
	var reason_text: String = Explainer.reason_text_from_code(str(e.get("reason_code", "")), str(e.get("reason", "")))
	detail_reason.text = Explainer.sanitize_for_ui(("原因：" + reason_text) if not reason_text.is_empty() else "")
	detail_reason.visible = not reason_text.is_empty()
	var meta_parts: PackedStringArray = PackedStringArray()
	meta_parts.append("角色：%s" % (role_disp if not role_disp.is_empty() else "未知"))
	meta_parts.append("指令：%s" % (dir_disp if not dir_disp.is_empty() else "无"))
	meta_parts.append("评分：%.1f" % float(e.get("score", 0.0)))
	meta_parts.append("已提交：%s" % ("是" if bool(e.get("submitted", false)) else "否"))
	if bool(e.get("planned", false)):
		meta_parts.append("带后续计划")
	var kept: Dictionary = e.get("commitment_kept", {}) as Dictionary
	var kept_parts: PackedStringArray = PackedStringArray()
	if bool(kept.get("target", false)):
		kept_parts.append("保持目标")
	if bool(kept.get("position", false)):
		kept_parts.append("保持站位")
	if bool(kept.get("plan", false)):
		kept_parts.append("保持计划")
	if not kept_parts.is_empty():
		meta_parts.append("承诺：" + "、".join(kept_parts))
	detail_meta.text = Explainer.sanitize_for_ui("  ".join(meta_parts))
	var items: Array = e.get("score_items", []) as Array
	if items.is_empty():
		score_box.add_child(_label("无评分明细", DIM, 12, FONT_BODY, true))
	else:
		for raw_item: Variant in items:
			if not (raw_item is Dictionary):
				continue
			var it: Dictionary = raw_item as Dictionary
			score_box.add_child(_label("%s  %s" % [str(it.get("label", "")), str(it.get("value_text", ""))], TEXT, 12, FONT_BODY, true))
	var candidates: Array = e.get("candidates", []) as Array
	candidate_title.text = Explainer.sanitize_for_ui("候选排名（%d 个）" % candidates.size())
	if candidates.is_empty():
		candidate_box.add_child(_label("本次决策未记录多个候选（固定行动循环或旧日志条目）。", DIM, 12, FONT_BODY, true))
		return
	var best_score: float = float((candidates[0] as Dictionary).get("score", 0.0)) if candidates[0] is Dictionary else 0.0
	for i: int in candidates.size():
		var raw_c: Variant = candidates[i]
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		var selected: bool = bool(c.get("selected", i == 0))
		var card: PanelContainer = PanelContainer.new()
		card.name = "Candidate%d" % i
		var cstyle: StyleBoxFlat = StyleBoxFlat.new()
		cstyle.bg_color = Color(0.13, 0.10, 0.045, 0.86) if selected else Color(0.030, 0.038, 0.048, 0.72)
		cstyle.border_color = Color(0.96, 0.80, 0.38, 0.92) if selected else Color(0.45, 0.50, 0.56, 0.28)
		cstyle.set_border_width_all(1)
		cstyle.border_width_left = 3 if selected else 1
		cstyle.set_corner_radius_all(7)
		cstyle.content_margin_left = 9.0
		cstyle.content_margin_right = 9.0
		cstyle.content_margin_top = 6.0
		cstyle.content_margin_bottom = 6.0
		card.add_theme_stylebox_override("panel", cstyle)
		candidate_box.add_child(card)
		var cv: VBoxContainer = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		var c_action: String = str(c.get("action_text", c.get("kind_name", "")))
		if c_action.is_empty():
			c_action = str(c.get("provider", "候选"))
		var head_text: String = "#%d%s  %s  %.1f" % [i + 1, " [已选]" if selected else "", c_action, float(c.get("score", 0.0))]
		cv.add_child(_label(head_text, GOLD_BRIGHT if selected else TEXT, 13, FONT_BODY, true))
		var c_parts: PackedStringArray = PackedStringArray()
		if str(c.get("provider", "")) != "":
			c_parts.append("来源 " + str(c.get("provider", "")))
		var c_target: int = int(c.get("target_unit_id", -1))
		if c_target >= 0:
			c_parts.append("目标 u%d" % c_target)
		var c_dest: String = _cell_text(c.get("dest_cell", null))
		if not c_dest.is_empty():
			c_parts.append("落点 " + c_dest)
		if int(c.get("path_len", 0)) > 0:
			c_parts.append("路径 %d 步" % int(c.get("path_len", 0)))
		if not selected and i > 0:
			c_parts.append("落后 %.1f 分" % maxf(0.0, best_score - float(c.get("score", 0.0))))
		if not c_parts.is_empty():
			cv.add_child(_label("  ".join(c_parts), MUTED, 11, FONT_BODY, true))
		var c_items: Array = c.get("score_items", []) as Array
		if not c_items.is_empty():
			var item_parts: PackedStringArray = PackedStringArray()
			for k: int in mini(3, c_items.size()):
				if c_items[k] is Dictionary:
					var ci: Dictionary = c_items[k] as Dictionary
					item_parts.append("%s %s" % [str(ci.get("label", "")), str(ci.get("value_text", ""))])
			if not item_parts.is_empty():
				cv.add_child(_label("  ".join(item_parts), DIM, 11, FONT_BODY, true))


func _refresh_board_live(selected: Dictionary) -> void:
	if board_view == null:
		return
	var scenario: BattleScenario = null
	var grid: GridState = null
	if _host != null and _host.get("scenario") != null:
		scenario = _host.scenario as BattleScenario
		grid = scenario.grid
	board_view.set_state(scenario, grid, selected)
