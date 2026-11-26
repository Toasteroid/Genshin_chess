extends Control
## 主页 → 选关：列出 data/campaign/levels.json 的关卡，点卡片进入选人界面（与选人界面同一套深色圆角样式）。

const LevelPickClass = preload("res://scripts/core/level_pick.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

const LEVELS_PATH: String = "res://data/campaign/levels.json"
const PARTY_SCENE: String = "res://scenes/ui/party_select.tscn"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const PAGE_BG_TOP: Color = Color("0b1219")
const PAGE_BG_BOTTOM: Color = Color("102028")
const CARD_BG: Color = Color("141d27")
const ACCENT: Color = Color("2f7bff")

var _levels: Array = []


func _ready() -> void:
	_build_background()
	_load_levels()
	_build_layout()


func _build_background() -> void:
	var backdrop: GradientTexture2D = GradientTexture2D.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, PAGE_BG_TOP)
	gradient.set_color(1, PAGE_BG_BOTTOM)
	backdrop.gradient = gradient
	var rect: TextureRect = TextureRect.new()
	rect.texture = backdrop
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(rect)


func _load_levels() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEVELS_PATH))
	if parsed is Dictionary:
		for entry: Variant in parsed.get("levels", []):
			if entry is Dictionary:
				_levels.append(entry)


func _build_layout() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(UiStyleClass.label("寂静的春天", 36, UiStyleClass.TEXT_MAIN, true))
	column.add_child(UiStyleClass.label("选择关卡", 16, UiStyleClass.TEXT_DIM))
	var card_row: HBoxContainer = HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 18)
	column.add_child(card_row)
	if _levels.is_empty():
		column.add_child(UiStyleClass.label("还没有关卡数据", 14, Color("ff8a8a")))
	for level: Dictionary in _levels:
		card_row.add_child(_make_level_card(level))
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	var back: Button = Button.new()
	back.text = "返回主页"
	back.custom_minimum_size = Vector2(140, 44)
	back.add_theme_stylebox_override("normal", UiStyleClass.panel_style(Color("14202b"), Color("33475c"), 10, 14))
	back.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("1a2a38"), ACCENT, 10, 14))
	back.add_theme_color_override("font_color", UiStyleClass.TEXT_DIM)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(HOME_SCENE))
	column.add_child(back)


func _make_level_card(level: Dictionary) -> Control:
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 260)
	card.add_theme_stylebox_override("panel", UiStyleClass.panel_style(CARD_BG, ACCENT, 18, 20))
	card.set_meta("level_id", str(level.get("id", "")))
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			enter_level(level))
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	card.add_child(body)
	body.add_child(UiStyleClass.label(str(level.get("title", "未命名关卡")), 24, UiStyleClass.TEXT_MAIN, true))
	body.add_child(UiStyleClass.label(str(level.get("subtitle", "")), 13, UiStyleClass.TEXT_DIM))
	var fill: Control = Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(fill)
	var enter: Button = Button.new()
	enter.text = "进入关卡"
	enter.custom_minimum_size = Vector2(140, 44)
	enter.add_theme_stylebox_override("normal", UiStyleClass.panel_style(ACCENT, ACCENT, 10, 14))
	enter.add_theme_stylebox_override("hover", UiStyleClass.panel_style(Color("4a90ff"), Color("7fb4ff"), 10, 14))
	enter.add_theme_color_override("font_color", Color.WHITE)
	enter.pressed.connect(func() -> void: enter_level(level))
	body.add_child(enter)
	return card


## 选中关卡 → 记住选择 → 进选人界面。返回 false 表示关卡文件不存在（会给控制台报错）。
func enter_level(level: Dictionary) -> bool:
	var path: String = str(level.get("level_path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("LevelSelect: 关卡文件不存在：%s" % path)
		return false
	LevelPickClass.set_pick(str(level.get("id", "")), path)
	get_tree().change_scene_to_file(PARTY_SCENE)
	return true

