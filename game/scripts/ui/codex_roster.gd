class_name CodexRoster
extends Control
## 图鉴底部圆形头像索引：横向可滚动，整图复用 kit.codex_token 三态。
## 只负责条目显示与单击选择；当前选中属于页面状态。

signal unit_selected(unit_id: String)

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const AVATAR_DIR: String = "res://assets/ui/avatar/avatar_circle/"
const VIEW_WIDTH: float = 1448.0
const TOKEN_SIZE: float = 72.0
const TOKEN_GAP: float = 12.0
const AVATAR_SIZE: float = 38.0

var _scroll: ScrollContainer = null
var _center: CenterContainer = null
var _row: HBoxContainer = null
var _selected_id: String = ""
var _entries: Array[Dictionary] = []
var _buttons: Dictionary = {}
var _rings: Dictionary = {}


func _ready() -> void:
	if _scroll != null:
		return
	custom_minimum_size = Vector2(VIEW_WIDTH, 84.0)
	size = Vector2(VIEW_WIDTH, 84.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll = ScrollContainer.new()
	_scroll.name = "RosterScroll"
	_scroll.position = Vector2.ZERO
	_scroll.size = Vector2(VIEW_WIDTH, 84.0)
	_scroll.custom_minimum_size = Vector2(VIEW_WIDTH, 84.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_scroll)
	_center = CenterContainer.new()
	_center.name = "RosterCenter"
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.custom_minimum_size = Vector2(VIEW_WIDTH, 72.0)
	_scroll.add_child(_center)
	_row = HBoxContainer.new()
	_row.name = "RosterRow"
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", int(TOKEN_GAP))
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_row)
	call_deferred("_style_scrollbar")


## 头像文件存在性校验（2026-12-27 从逻辑层 CodexCatalog 迁来：头像目录是 UI 资产约定）。
## 返回缺失/空 avatar 的条目说明（空数组 = 全部存在）；由 CodexPage 在加载时逐条 push_error，避免静默缺图。
static func missing_avatar_entries(tabs: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for tab: String in ["characters", "npcs", "enemies"]:
		for summary: Dictionary in (tabs.get(tab, []) as Array):
			var avatar_key: String = str(summary.get("avatar", ""))
			if avatar_key.is_empty() or not ResourceLoader.exists(AVATAR_DIR + avatar_key + ".png"):
				out.append("%s（avatar=%s）" % [str(summary.get("id", "")), avatar_key])
	return out


func set_entries(entries: Array[Dictionary], selected_id: String) -> void:
	_entries = entries.duplicate()
	_selected_id = selected_id
	if _scroll == null:
		_ready()
	_clear_row()
	var required: float = float(_entries.size()) * TOKEN_SIZE \
		+ float(maxi(0, _entries.size() - 1)) * TOKEN_GAP
	_center.custom_minimum_size.x = maxf(VIEW_WIDTH, required)
	for summary: Dictionary in _entries:
		var id: String = str(summary.get("id", ""))
		var button: Button = _make_token(summary)
		_row.add_child(button)
		_buttons[id] = button
	_refresh_rings()


func selected_id() -> String:
	return _selected_id


func token_button(unit_id: String) -> Button:
	return _buttons.get(unit_id, null) as Button


func token_buttons() -> Dictionary:
	return _buttons


func scroll_node() -> ScrollContainer:
	return _scroll


func set_selected(unit_id: String) -> void:
	_selected_id = unit_id
	_refresh_rings()


func _clear_row() -> void:
	if _row == null:
		return
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_rings.clear()


func _make_token(summary: Dictionary) -> Button:
	var id: String = str(summary.get("id", ""))
	var button: Button = Button.new()
	button.name = "RosterToken_" + id
	button.custom_minimum_size = Vector2(TOKEN_SIZE, TOKEN_SIZE)
	button.size = Vector2(TOKEN_SIZE, TOKEN_SIZE)
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.tooltip_text = str(summary.get("display_name", summary.get("name", id)))
	button.set_meta("unit_id", id)
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("hover", empty)
	button.add_theme_stylebox_override("pressed", empty)
	button.add_theme_stylebox_override("focus", empty)
	var avatar_key: String = str(summary.get("avatar", ""))
	var avatar_path: String = AVATAR_DIR + avatar_key + ".png"
	if not avatar_key.is_empty() and ResourceLoader.exists(avatar_path):
		var avatar: TextureRect = TextureRect.new()
		avatar.name = "Avatar"
		avatar.texture = load(avatar_path) as Texture2D
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(avatar)
		avatar.position = Vector2((TOKEN_SIZE - AVATAR_SIZE) * 0.5, (TOKEN_SIZE - AVATAR_SIZE) * 0.5)
		avatar.size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	var ring: TextureRect = TextureRect.new()
	ring.name = "TokenRing"
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(ring)
	ring.position = Vector2.ZERO
	ring.size = Vector2(TOKEN_SIZE, TOKEN_SIZE)
	button.mouse_entered.connect(_on_token_hover.bind(id, true))
	button.mouse_exited.connect(_on_token_hover.bind(id, false))
	button.pressed.connect(_on_token_pressed.bind(id))
	_rings[id] = ring
	return button


func _refresh_rings() -> void:
	for id: Variant in _rings.keys():
		_update_ring(str(id), false)


func _update_ring(unit_id: String, hovered: bool) -> void:
	var ring: TextureRect = _rings.get(unit_id, null) as TextureRect
	if ring == null:
		return
	var state: String = "normal"
	if unit_id == _selected_id:
		state = "selected"
	elif hovered:
		state = "hover"
	ring.texture = UiStyleClass.ui_texture("kit.codex_token", state)


func _on_token_hover(unit_id: String, hovered: bool) -> void:
	_update_ring(unit_id, hovered)


func _on_token_pressed(unit_id: String) -> void:
	if unit_id == _selected_id:
		return
	_selected_id = unit_id
	_refresh_rings()
	unit_selected.emit(unit_id)


func _style_scrollbar() -> void:
	if _scroll == null:
		return
	var bar: HScrollBar = _scroll.get_h_scroll_bar()
	if bar == null:
		return
	bar.custom_minimum_size.y = 8.0
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(0.06, 0.17, 0.27, 0.16)
	track.corner_radius_top_left = 4
	track.corner_radius_top_right = 4
	track.corner_radius_bottom_left = 4
	track.corner_radius_bottom_right = 4
	var grab: StyleBoxFlat = StyleBoxFlat.new()
	grab.bg_color = Color(0.18, 0.52, 0.70, 0.72)
	grab.corner_radius_top_left = 4
	grab.corner_radius_top_right = 4
	grab.corner_radius_bottom_left = 4
	grab.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab)
	bar.add_theme_stylebox_override("grabber_pressed", grab)
