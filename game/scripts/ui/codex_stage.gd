class_name CodexStage
extends Control
## 图鉴舞台表现：固定 560×480 立绘区、细边大内窗舞台框、立绘/模型切换与霜融过渡。
## 不持有图鉴数据，只接收单位摘要与视图模式；鼠标输入只落在模型旋转按钮上。

signal view_mode_changed(mode: String)

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const PawnPreviewClass = preload("res://scripts/ui/pawn_preview.gd")

const STAGE_SIZE: Vector2 = Vector2(750.0, 750.0)
const ART_REGION_POS: Vector2 = Vector2(95.0, 135.0)
const ART_REGION_SIZE: Vector2 = Vector2(560.0, 480.0)
const ART_DIR: String = "res://assets/ui/avatar/full_pic_in_scenerio/"
const AVATAR_DIR: String = "res://assets/ui/avatar/avatar_circle/"
const VIEW_TRANSITION_SECONDS: float = 0.28

const TRANSITION_SHADER: String = """
shader_type canvas_item;
uniform float progress = 0.0;
uniform float strength = 0.26;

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
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	float n = fbm(UV * vec2(7.0, 5.0) + vec2(2.7, 1.9));
	float band = 1.0 - smoothstep(0.0, 0.34, abs(n - progress));
	float edge = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.90, 1.0, progress));
	COLOR = vec4(0.88, 0.96, 1.0, band * edge * strength);
}
"""

var _summary: Dictionary = {}
var _texture: Texture2D = null
var _has_art: bool = false
var _has_pawn: bool = false
var _mode: String = "art"
var _frame: TextureRect = null
var _art_holder: Control = null
var _model_holder: Control = null
var _art_rect: TextureRect = null
var _pawn_preview: PawnPreview = null
var _rotate_button: Button = null
var _transition: ColorRect = null
var _transition_material: ShaderMaterial = null
var _tween: Tween = null


func _ready() -> void:
	if _frame != null:
		return
	custom_minimum_size = STAGE_SIZE
	size = STAGE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = _texture_rect(self, UiStyleClass.ui_texture("kit.codex_stage"), Vector2.ZERO, STAGE_SIZE)
	_frame.name = "StageFrame"
	_art_holder = Control.new()
	_art_holder.name = "FixedArtRegion"
	_art_holder.position = ART_REGION_POS
	_art_holder.size = ART_REGION_SIZE
	_art_holder.clip_contents = true
	_art_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art_holder)
	_art_rect = TextureRect.new()
	_art_rect.name = "ArtLayer"
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_holder.add_child(_art_rect)
	_art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_model_holder = Control.new()
	_model_holder.name = "ModelLayer"
	_model_holder.position = ART_REGION_POS
	_model_holder.size = ART_REGION_SIZE
	_model_holder.clip_contents = true
	_model_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_model_holder.visible = false
	add_child(_model_holder)
	_transition = ColorRect.new()
	_transition.name = "ViewTransitionOverlay"
	_transition.position = ART_REGION_POS
	_transition.size = ART_REGION_SIZE
	_transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition.visible = false
	_transition_material = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = TRANSITION_SHADER
	_transition_material.shader = shader
	_transition.material = _transition_material
	add_child(_transition)
	_rotate_button = _make_rotate_button()
	add_child(_rotate_button)
	_rotate_button.visible = false
	_rotate_button.pressed.connect(_on_rotate_pressed)


func set_unit(summary: Dictionary, preferred_mode: String = "art") -> void:
	_summary = summary
	_has_pawn = not (summary.get("pawn", {}) as Dictionary).is_empty()
	_art_rect.texture = _resolve_art_texture(summary)
	_has_art = _art_rect.texture != null
	_rebuild_model_preview()
	var mode: String = preferred_mode
	if mode == "model" and not _has_pawn:
		mode = "art"
	if mode == "art" and not _has_art and _has_pawn:
		mode = "model"
	_apply_mode(mode, false)


func set_mode(mode: String, animated: bool = true) -> bool:
	if mode != "art" and mode != "model":
		push_warning("CodexStage: 未知视图模式 %s" % mode)
		return false
	if mode == "model" and not _has_pawn:
		push_warning("CodexStage: 单位 %s 没有模型层，拒绝切换" % str(_summary.get("id", "")))
		return false
	if mode == "art" and not _has_art:
		push_warning("CodexStage: 单位 %s 没有立绘层，拒绝切换" % str(_summary.get("id", "")))
		return false
	if mode == _mode and _tween == null:
		return true
	_apply_mode(mode, animated)
	return true


func mode() -> String:
	return _mode


func has_art() -> bool:
	return _has_art


func has_pawn() -> bool:
	return _has_pawn


func fixed_art_region() -> Control:
	return _art_holder


func art_texture_node() -> TextureRect:
	return _art_rect


func model_holder() -> Control:
	return _model_holder


func pawn_preview() -> PawnPreview:
	return _pawn_preview


func rotate_button() -> Button:
	return _rotate_button


func transition_overlay() -> Control:
	return _transition


func stage_frame() -> TextureRect:
	return _frame


func _apply_mode(mode: String, animated: bool) -> void:
	_kill_tween()
	var old_holder: Control = _holder_for(_mode) if _mode != "" else null
	var new_holder: Control = _holder_for(mode)
	_mode = mode
	_transition.visible = false
	_transition_material.set_shader_parameter("progress", 0.0)
	_rotate_button.visible = mode == "model" and _has_pawn
	_art_holder.visible = mode == "art"
	_model_holder.visible = mode == "model"
	_art_holder.modulate.a = 1.0
	_model_holder.modulate.a = 1.0
	if old_holder == null or old_holder == new_holder or not animated:
		_emit_mode_once()
		return
	_art_holder.visible = true
	_model_holder.visible = true
	old_holder.modulate.a = 1.0
	new_holder.modulate.a = 0.0
	_transition.visible = true
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(old_holder, "modulate:a", 0.0, VIEW_TRANSITION_SECONDS)
	_tween.tween_property(new_holder, "modulate:a", 1.0, VIEW_TRANSITION_SECONDS)
	_tween.tween_method(_set_transition_progress, 0.0, 1.0, VIEW_TRANSITION_SECONDS)
	_tween.chain().tween_callback(func() -> void: _finish_transition(old_holder, new_holder))
	_emit_mode_once()


func _finish_transition(old_holder: Control, new_holder: Control) -> void:
	_tween = null
	if old_holder != null and old_holder != new_holder:
		old_holder.visible = false
	new_holder.visible = true
	new_holder.modulate.a = 1.0
	_transition.visible = false
	_rotate_button.visible = _mode == "model" and _has_pawn


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if _art_holder != null:
		_art_holder.modulate.a = 1.0
	if _model_holder != null:
		_model_holder.modulate.a = 1.0
	if _transition != null:
		_transition.visible = false


func _set_transition_progress(value: float) -> void:
	_transition_material.set_shader_parameter("progress", value)


func _emit_mode_once() -> void:
	view_mode_changed.emit(_mode)


func _holder_for(mode: String) -> Control:
	return _art_holder if mode == "art" else _model_holder


func _rebuild_model_preview() -> void:
	if _pawn_preview != null and is_instance_valid(_pawn_preview):
		_model_holder.remove_child(_pawn_preview)
		_pawn_preview.queue_free()
	_pawn_preview = null
	if not _has_pawn:
		return
	_pawn_preview = PawnPreviewClass.new()
	_model_holder.add_child(_pawn_preview)
	_pawn_preview.setup(_summary.get("pawn", {}) as Dictionary)
	_fit_model_preview()


func _fit_model_preview() -> void:
	if _pawn_preview == null or _pawn_preview.pawn == null:
		return
	# PawnSprite 的 canvas_rect 是“全层画布方框”，宽角色会因宽度限制而显得偏矮；
	# 这里按实际内容占比框来定缩放，保证整只小人都完整留在固定 560×480 立绘区里。
	var canvas: Rect2 = _pawn_preview.pawn.canvas_rect()
	var content: Rect2 = _pawn_preview.pawn._content_frac_bounds()
	if content.size.x <= 0.0 or content.size.y <= 0.0:
		return
	var actual: Rect2 = Rect2(canvas.position + content.position * canvas.size,
		content.size * canvas.size)
	if actual.size.x <= 0.0 or actual.size.y <= 0.0:
		return
	var max_width: float = ART_REGION_SIZE.x * 0.84
	var max_height: float = ART_REGION_SIZE.y * 0.84
	var factor: float = minf(max_width / actual.size.x, max_height / actual.size.y)
	_pawn_preview.scale = Vector2(factor, factor)
	_pawn_preview.position = Vector2(
		ART_REGION_SIZE.x * 0.5 - actual.get_center().x * factor,
		ART_REGION_SIZE.y - 24.0 - actual.end.y * factor)


func _on_rotate_pressed() -> void:
	if _pawn_preview == null:
		return
	_pawn_preview.rotate_next()
	_fit_model_preview()


func _resolve_art_texture(summary: Dictionary) -> Texture2D:
	var path: String = _art_path(summary)
	if not path.is_empty() and ResourceLoader.exists(path):
		var texture: Texture2D = load(path) as Texture2D
		if texture != null:
			return _cropped_art(texture)
	var avatar_key: String = str(summary.get("avatar", ""))
	var avatar_path: String = AVATAR_DIR + avatar_key + ".png"
	if not avatar_key.is_empty() and ResourceLoader.exists(avatar_path):
		push_error("CodexStage: 立绘缺失，退回头像（单位=%s，路径=%s）" % [str(summary.get("id", "")), path])
		return load(avatar_path) as Texture2D
	push_error("CodexStage: 立绘与头像都缺失（单位=%s，路径=%s）" % [str(summary.get("id", "")), path])
	return null


func _art_path(summary: Dictionary) -> String:
	var codex: Dictionary = summary.get("codex", {}) as Dictionary
	var tab: String = str(codex.get("tab", ""))
	var avatar_key: String = str(summary.get("avatar", ""))
	if tab == "characters":
		return ART_DIR + avatar_key + ".png"
	if tab == "enemies":
		return ART_DIR + "enemy/" + avatar_key + ".png"
	if tab == "npcs":
		var english: String = str(summary.get("name_en", "")).replace(" ", "_")
		return ART_DIR + "npc/npc_" + english + ".png"
	return ""


## 与选人页一致：裁掉透明留白，不改画面；固定区由 KEEP_ASPECT_CENTERED 完整容纳。
func _cropped_art(texture: Texture2D) -> Texture2D:
	var image: Image = texture.get_image()
	if image == null:
		return texture
	var used: Rect2i = image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0 or used.size == image.get_size():
		return texture
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(used)
	return atlas


func _make_rotate_button() -> Button:
	var button: Button = Button.new()
	button.name = "ModelRotateButton"
	button.text = "↻"
	button.tooltip_text = "旋转模型"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.position = ART_REGION_POS + Vector2(ART_REGION_SIZE.x - 42.0, 8.0)
	button.size = Vector2(32.0, 32.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.985, 1.0, 0.82)
	style.border_color = Color(0.12, 0.44, 0.61, 0.78)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_color_override("font_color", UiStyleClass.KIT_INK)
	button.add_theme_font_size_override("font_size", 16)
	return button


func _texture_rect(parent: Control, texture: Texture2D, pos: Vector2, target_size: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.position = pos
	rect.size = target_size
	return rect
