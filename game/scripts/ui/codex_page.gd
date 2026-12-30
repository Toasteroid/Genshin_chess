extends Control
## 图鉴页：只读展示角色 / NPC / 敌人的属性与技能。
## 数据来自单位 JSON（CodexCatalog 扫描 codex 块）；表现由左书脊、舞台、右侧正面矩形卷宗、底部头像索引组成。
## 不提供出击、装备、解锁、搜索等战斗向操作。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ScreenFrostFrameClass = preload("res://scripts/ui/screen_frost_frame.gd")
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")
const CodexStageClass = preload("res://scripts/ui/codex_stage.gd")
const CodexDossierClass = preload("res://scripts/ui/codex_dossier.gd")
const CodexRosterClass = preload("res://scripts/ui/codex_roster.gd")
const CodexNavClass = preload("res://scripts/ui/codex_nav.gd")
const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SANS_FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"

const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)
const LEFT_X: float = 56.0
const STAGE_X: float = 250.0
const FRAME_TOP: float = 78.0
const STAGE_SIZE: Vector2 = Vector2(750.0, 750.0)
const DOSSIER_X: float = 1012.0
const ROSTER_POS: Vector2 = Vector2(250.0, 830.0)
const TAB_ORDER: Array[String] = ["characters", "npcs", "enemies"]
const TAB_TEXT: Dictionary = {"characters": "角色", "npcs": "NPC", "enemies": "敌人"}
const HEADER_TEXT: Dictionary = {"characters": "角色档案", "npcs": "NPC 档案", "enemies": "敌人档案"}
const BLOOD_TWEEN_SECONDS: float = 0.32
const BLOOD_FULL_STRENGTH: float = 0.98

const BLOOD_SHADER_CODE: String = """
shader_type canvas_item;

uniform float spread = 0.105;
uniform float strength = 1.0;
uniform vec3 blood_color : source_color = vec3(0.38, 0.02, 0.045);
uniform vec3 blood_glow : source_color = vec3(0.66, 0.07, 0.10);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	vec2 uv = SCREEN_UV;
	vec2 e = min(uv, vec2(1.0) - uv);
	e.x *= 16.0 / 9.0;
	float edge = min(e.x, e.y);
	float n = fbm(uv * vec2(6.2, 3.6) + vec2(2.4, 5.7));
	float threshold = spread + (n - 0.5) * 0.09;
	float mask = 1.0 - smoothstep(threshold - 0.018, threshold + 0.018, edge);
	float depth = clamp(1.0 - edge / max(spread, 0.001), 0.0, 1.0);
	vec3 red = mix(blood_color, blood_glow, depth * 0.52);
	vec3 col = mix(tex.rgb, red, mask * strength);
	COLOR = vec4(col, tex.a);
}
"""

var _tabs: Dictionary = {}
var _by_id: Dictionary = {}
var _current_tab: String = "characters"
var _selected_id: String = ""
var _view_mode: String = "art"
var _blood_strength: float = 0.0
var _tab_y_positions: Array[float] = []

var _serif: Font = null
var _sans: Font = null
var _background: TextureRect = null
var _sheet: Panel = null
var _body: Control = null
var _title_rail: Control = null
var _tab_buttons: Dictionary = {}
var _tab_labels: Dictionary = {}
var _tab_active_line: ColorRect = null
var _header_label: Label = null
var _header_accent: ColorRect = null
var _mode_buttons: Dictionary = {}
var _mode_labels: Dictionary = {}
var _mode_active_line: ColorRect = null
var _back_button: Button = null
## 从敌情简报跳转而来时才创建：在「返回主页」正上方（同款 geo secondary 按钮）
var _briefing_back_button: Button = null
var _hint_label: Label = null
var _stage: CodexStage = null
var _dossier: CodexDossier = null
var _roster: CodexRoster = null
var _base_frost: Control = null
var _blood_overlay: Control = null
var _blood_material: ShaderMaterial = null
var _blood_tween: Tween = null


func _ready() -> void:
	_serif = load(SERIF_FONT_PATH) as Font
	_sans = load(SANS_FONT_PATH) as Font
	_tabs = CodexCatalogClass.load_tabs()
	for missing: String in CodexRoster.missing_avatar_entries(_tabs):
		push_error("CodexPage: 单位头像缺失或文件不存在：%s（目录=%s）" % [missing, CodexRoster.AVATAR_DIR])
	_by_id.clear()
	for tab: String in TAB_ORDER:
		for summary: Dictionary in (_tabs.get(tab, []) as Array):
			_by_id[str(summary.get("id", ""))] = summary
	_build_background()
	_build_layout()
	_switch_tab("characters")
	_open_requested_entry()


func _build_background() -> void:
	_background = TextureRect.new()
	_background.name = "Background"
	_background.texture = UiStyleClass.ui_texture("kit.background.codex")
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_layout() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.name = "PageCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet = Panel.new()
	_sheet.name = "Sheet"
	_sheet.custom_minimum_size = SHEET_SIZE
	_sheet.size = SHEET_SIZE
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_theme_stylebox_override("panel", UiStyleClass.geo_sheet_style())
	center.add_child(_sheet)
	_body = Control.new()
	_body.name = "SheetBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_body)
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_title_rail()
	_build_header()
	_stage = CodexStageClass.new()
	_stage.name = "Stage"
	_stage.position = Vector2(STAGE_X, FRAME_TOP)
	_stage.size = STAGE_SIZE
	_body.add_child(_stage)
	_dossier = CodexDossierClass.new()
	_dossier.name = "Dossier"
	_dossier.position = Vector2(DOSSIER_X, FRAME_TOP)
	_body.add_child(_dossier)
	_roster = CodexRosterClass.new()
	_roster.name = "Roster"
	_roster.position = ROSTER_POS
	_roster.size = Vector2(CodexRosterClass.VIEW_WIDTH, 84.0)
	_roster.unit_selected.connect(_on_roster_unit_selected)
	_body.add_child(_roster)
	_build_frost_layers()


func _build_title_rail() -> void:
	_title_rail = Control.new()
	_title_rail.name = "TitleRail"
	_title_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_title_rail)
	_label(_title_rail, "C O D E X", 12, UiStyleClass.GEO_ACCENT, Vector2(LEFT_X, 51.0), Vector2(300.0, 18.0))
	var title: Label = _label(_title_rail, "图鉴", 72, UiStyleClass.KIT_INK, Vector2(LEFT_X, 78.0), Vector2(300.0, 110.0))
	_title_font(title)
	var title_height: float = _serif.get_height(72) if _serif != null else 96.0
	title.size = Vector2(300.0, title_height)
	var sub_y: float = 78.0 + title_height + 6.0
	_label(_title_rail, "A R C H I V E   I N D E X", 11, UiStyleClass.KIT_INK_DIM,
		Vector2(LEFT_X, sub_y), Vector2(300.0, 16.0))
	var rule_y: float = sub_y + 30.0
	var rule: ColorRect = _rule(Vector2(190.0, 1.0), Color(0.06, 0.17, 0.27, 0.18))
	rule.position = Vector2(LEFT_X, rule_y)
	_title_rail.add_child(rule)
	_tab_y_positions = [rule_y + 58.0, rule_y + 122.0, rule_y + 172.0]
	for index: int in TAB_ORDER.size():
		var tab: String = TAB_ORDER[index]
		var button: Button = Button.new()
		button.name = "Tab" + tab.capitalize()
		button.position = Vector2(LEFT_X, _tab_y_positions[index])
		button.size = Vector2(240.0, 52.0)
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = str(TAB_TEXT[tab])
		_empty_button_styles(button)
		button.pressed.connect(_on_tab_pressed.bind(tab))
		_title_rail.add_child(button)
		var label: Label = Label.new()
		label.name = "TabLabel"
		label.text = str(TAB_TEXT[tab])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _serif != null:
			label.add_theme_font_override("font", _serif)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_tab_buttons[tab] = button
		_tab_labels[tab] = label
	_tab_active_line = _rule(Vector2(42.0, 2.0), UiStyleClass.GEO_ACCENT)
	_title_rail.add_child(_tab_active_line)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "返回主页"
	_back_button.position = Vector2(LEFT_X, 820.0)
	_back_button.size = Vector2(176.0, 40.0)
	_back_button.focus_mode = Control.FOCUS_NONE
	UiStyleClass.apply_geo_button(_back_button, "secondary")
	UiStyleClass.apply_geo_button_icon(_back_button, "kit.icon.back", 16)
	_back_button.add_theme_font_size_override("font_size", 14)
	_back_button.pressed.connect(_on_back_pressed)
	_title_rail.add_child(_back_button)
	var hint_y: float = 782.0
	if CodexNavClass.has_briefing_return():
		# 从敌情简报跳转进入：在「返回主页」上方多一个同款按钮（直接由主页进入则没有）
		_briefing_back_button = Button.new()
		_briefing_back_button.name = "BriefingBackButton"
		_briefing_back_button.text = "返回敌情简报"
		_briefing_back_button.position = Vector2(LEFT_X, 772.0)
		_briefing_back_button.size = Vector2(176.0, 40.0)
		_briefing_back_button.focus_mode = Control.FOCUS_NONE
		_briefing_back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UiStyleClass.apply_geo_button(_briefing_back_button, "secondary")
		UiStyleClass.apply_geo_button_icon(_briefing_back_button, "kit.icon.back", 16)
		_briefing_back_button.add_theme_font_size_override("font_size", 14)
		_briefing_back_button.tooltip_text = "返回敌情简报（回到选人页并重新打开敌情简报）"
		_briefing_back_button.pressed.connect(_on_briefing_back_pressed)
		_title_rail.add_child(_briefing_back_button)
		hint_y = 734.0
	_hint_label = _label(_title_rail, "", 12, UiStyleClass.KIT_INK_DANGER,
		Vector2(LEFT_X, hint_y), Vector2(320.0, 18.0))
	_hint_label.name = "HintLabel"
	_hint_label.clip_text = true
	_hint_label.visible = false


func _build_header() -> void:
	_header_accent = _rule(Vector2(18.0, 2.0), UiStyleClass.GEO_ACCENT)
	_header_accent.position = Vector2(STAGE_X, 57.0)
	_body.add_child(_header_accent)
	_header_label = _label(_body, "", 13, UiStyleClass.KIT_INK, Vector2(STAGE_X + 28.0, 51.0),
		Vector2(320.0, 18.0))
	_header_label.name = "HeaderLabel"
	var mode_x: float = STAGE_X + STAGE_SIZE.x - 150.0
	for mode: String in ["art", "model"]:
		var button: Button = Button.new()
		button.name = "Mode" + mode.capitalize()
		button.position = Vector2(mode_x + (0.0 if mode == "art" else 50.0), 41.0)
		button.size = Vector2(40.0, 40.0)
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_empty_button_styles(button)
		button.pressed.connect(_on_mode_pressed.bind(mode))
		_body.add_child(button)
		var label: Label = Label.new()
		label.name = "ModeLabel"
		label.text = "立绘" if mode == "art" else "模型"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _sans != null:
			label.add_theme_font_override("font", _sans)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_mode_buttons[mode] = button
		_mode_labels[mode] = label
	_mode_active_line = _rule(Vector2(26.0, 2.0), UiStyleClass.GEO_ACCENT)
	_body.add_child(_mode_active_line)


func _build_frost_layers() -> void:
	_base_frost = ScreenFrostFrameClass.new()
	_base_frost.name = "BaseFrostFrame"
	_base_frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_base_frost)
	_base_frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blood_overlay = ScreenFrostFrameClass.new()
	_blood_overlay.name = "BloodFrostOverlay"
	_blood_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood_overlay.set("draw_trim", false)
	_blood_overlay.set("draw_frost", true)
	_blood_material = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = BLOOD_SHADER_CODE
	_blood_material.shader = shader
	_blood_material.set_shader_parameter("spread", 0.105)
	_blood_material.set_shader_parameter("strength", 0.0)
	_blood_overlay.material = _blood_material
	add_child(_blood_overlay)
	_blood_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _switch_tab(tab: String) -> void:
	if not _tabs.has(tab):
		return
	_current_tab = tab
	_refresh_title_rail()
	var entries: Array = _tabs.get(tab, []) as Array
	if entries.is_empty():
		_selected_id = ""
		_roster.set_entries([], "")
		_update_mode_controls()
		_set_blood_frost(tab == "enemies")
		_show_hint("该分类暂无条目")
		return
	_selected_id = str((entries[0] as Dictionary).get("id", ""))
	_apply_selected(entries[0] as Dictionary)
	_roster.set_entries(_typed_entries(entries), _selected_id)
	_update_mode_controls()
	_set_blood_frost(tab == "enemies")
	_clear_hint()


func _typed_entries(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in entries:
		if entry is Dictionary:
			out.append(entry as Dictionary)
	return out


func _apply_selected(summary: Dictionary) -> void:
	_stage.set_unit(summary, _view_mode)
	_view_mode = _stage.mode()
	_dossier.set_unit(summary)
	_update_mode_controls()


func _on_tab_pressed(tab: String) -> void:
	_switch_tab(tab)


func _on_roster_unit_selected(unit_id: String) -> void:
	var entries: Array = _tabs.get(_current_tab, []) as Array
	for entry: Variant in entries:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == unit_id:
			_selected_id = unit_id
			_apply_selected(entry as Dictionary)
			_roster.set_selected(unit_id)
			_clear_hint()
			return
	push_warning("CodexPage: 头像索引选择了不存在的条目 %s" % unit_id)


func _on_mode_pressed(mode: String) -> void:
	var ok: bool = _stage.set_mode(mode, true)
	if not ok:
		_show_hint("当前单位没有可切换的%s" % ("立绘" if mode == "art" else "模型"))
		return
	_view_mode = _stage.mode()
	_update_mode_controls()
	_clear_hint()


## 请求定位的图鉴条目（由敌情简报敌人名字超链接传入）：按条目所在页签切换并选中。
func _open_requested_entry() -> void:
	var target_id: String = CodexNavClass.take_target_unit()
	if target_id.is_empty():
		return
	var summary: Variant = _by_id.get(target_id, null)
	if not (summary is Dictionary):
		push_warning("CodexPage: 请求打开的图鉴条目不存在：%s" % target_id)
		_show_hint("图鉴中暂无该条目")
		return
	var codex_data: Dictionary = (summary as Dictionary).get("codex", {}) as Dictionary
	var target_tab: String = str(codex_data.get("tab", ""))
	if not target_tab.is_empty() and target_tab != _current_tab:
		_switch_tab(target_tab)
	_on_roster_unit_selected(target_id)
	_clear_hint()


func _on_briefing_back_pressed() -> void:
	if not CodexNavClass.has_briefing_return():
		var missing: String = "没有可返回的敌情简报上下文"
		push_warning("CodexPage: " + missing)
		_show_hint("无法返回敌情简报，请从选人页重新进入")
		return
	var target: String = CodexNavClass.party_scene_path()
	var error: int = get_tree().change_scene_to_file(target)
	if error != OK:
		var reason: String = "返回敌情简报失败：%s" % target
		push_error("CodexPage: " + reason)
		_show_hint("无法返回敌情简报，请重试")


func _on_back_pressed() -> void:
	# 走「返回主页」就是放弃本次简报返回上下文：清掉交接快照，避免主页进图鉴时误显示返回按钮
	CodexNavClass.clear()
	var error: int = get_tree().change_scene_to_file(HOME_SCENE)
	if error != OK:
		var reason: String = "返回主页失败：%s" % HOME_SCENE
		push_error("CodexPage: " + reason)
		_show_hint("无法返回主页，请重试")


func _refresh_title_rail() -> void:
	for tab: String in TAB_ORDER:
		var label: Label = _tab_labels.get(tab, null) as Label
		var button: Button = _tab_buttons.get(tab, null) as Button
		if label == null or button == null:
			continue
		var active: bool = tab == _current_tab
		label.add_theme_font_size_override("font_size", 38 if active else 28)
		label.add_theme_color_override("font_color", UiStyleClass.KIT_INK if active else UiStyleClass.KIT_INK_DIM)
		label.add_theme_color_override("font_hover_color", UiStyleClass.KIT_INK if active else UiStyleClass.KIT_INK_DIM)
		label.add_theme_color_override("font_pressed_color", UiStyleClass.KIT_INK)
		button.size.y = 62.0 if active else 52.0
	var active_index: int = TAB_ORDER.find(_current_tab)
	if active_index >= 0:
		_tab_active_line.position = Vector2(LEFT_X, _tab_y_positions[active_index] + 58.0)
		_tab_active_line.visible = true
	else:
		_tab_active_line.visible = false
	if _header_label != null:
		_header_label.text = str(HEADER_TEXT.get(_current_tab, ""))


func _update_mode_controls() -> void:
	if _stage == null:
		return
	var has_art: bool = _stage.has_art()
	var has_pawn: bool = _stage.has_pawn()
	var active_mode: String = _stage.mode()
	for mode: String in ["art", "model"]:
		var button: Button = _mode_buttons.get(mode, null) as Button
		var label: Label = _mode_labels.get(mode, null) as Label
		if button == null or label == null:
			continue
		var available: bool = has_art if mode == "art" else has_pawn
		var active: bool = mode == active_mode
		button.disabled = not available
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color",
			UiStyleClass.GEO_ACCENT if active and available else (UiStyleClass.KIT_INK_DIM if available else UiStyleClass.KIT_INK_FAINT))
		label.add_theme_color_override("font_hover_color",
			UiStyleClass.GEO_ACCENT if active and available else UiStyleClass.KIT_INK_DIM)
		label.add_theme_color_override("font_pressed_color", UiStyleClass.GEO_ACCENT)
	var mode_x: float = STAGE_X + STAGE_SIZE.x - 150.0
	_mode_active_line.position = Vector2(mode_x + (0.0 if active_mode == "art" else 50.0), 74.0)
	_mode_active_line.visible = has_art or has_pawn


func _set_blood_frost(active: bool) -> void:
	if _blood_material == null:
		return
	var target: float = BLOOD_FULL_STRENGTH if active else 0.0
	if _blood_tween != null and _blood_tween.is_valid():
		_blood_tween.kill()
	_blood_tween = null
	if is_equal_approx(_blood_strength, target):
		return
	_blood_tween = create_tween()
	_blood_tween.tween_method(_set_blood_strength, _blood_strength, target, BLOOD_TWEEN_SECONDS)


func _set_blood_strength(value: float) -> void:
	_blood_strength = value
	if _blood_material != null:
		_blood_material.set_shader_parameter("strength", value)


func _show_hint(text: String) -> void:
	if _hint_label != null:
		_hint_label.text = text
		_hint_label.visible = not text.is_empty()


func _clear_hint() -> void:
	if _hint_label != null:
		_hint_label.visible = false
		_hint_label.text = ""


func _title_font(label: Label) -> void:
	if _serif != null:
		label.add_theme_font_override("font", _serif)


func _empty_button_styles(button: Button) -> void:
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())


func _label(parent: Control, text: String, font_size: int, color: Color, pos: Vector2,
		rect_size: Vector2) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = pos
	label.size = rect_size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _sans != null:
		label.add_theme_font_override("font", _sans)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _rule(rect_size: Vector2, color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.size = rect_size
	rect.custom_minimum_size = rect_size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func tabs() -> Dictionary:
	return _tabs


func current_tab() -> String:
	return _current_tab


func selected_unit_id() -> String:
	return _selected_id


func view_mode() -> String:
	return _view_mode


func sheet_node() -> Panel:
	return _sheet


func background_node() -> TextureRect:
	return _background


func title_rail_node() -> Control:
	return _title_rail


func stage_node() -> CodexStage:
	return _stage


func dossier_node() -> CodexDossier:
	return _dossier


func roster_node() -> CodexRoster:
	return _roster


func tab_button(tab: String) -> Button:
	return _tab_buttons.get(tab, null) as Button


func tab_label(tab: String) -> Label:
	return _tab_labels.get(tab, null) as Label


func mode_button(mode: String) -> Button:
	return _mode_buttons.get(mode, null) as Button


func mode_label(mode: String) -> Label:
	return _mode_labels.get(mode, null) as Label


func back_button() -> Button:
	return _back_button


## 仅当从敌情简报跳转进入时存在（否则为 null）
func briefing_back_button() -> Button:
	return _briefing_back_button


func base_frost_node() -> Control:
	return _base_frost


func blood_frost_overlay() -> Control:
	return _blood_overlay


func blood_frost_strength() -> float:
	return _blood_strength


func hint_text() -> String:
	return _hint_label.text if _hint_label != null else ""


func show_tab(tab: String) -> void:
	_switch_tab(tab)


func show_unit(unit_id: String) -> void:
	var entries: Array = _tabs.get(_current_tab, []) as Array
	for entry: Variant in entries:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == unit_id:
			_selected_id = unit_id
			_apply_selected(entry as Dictionary)
			_roster.set_selected(unit_id)
			return
