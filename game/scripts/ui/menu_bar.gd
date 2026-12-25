class_name MenuBarItem
extends Button
## 首页菜单条：晨雪玻璃底图 + 可选冰晶叠加层 + 居中文字。
## 只负责自身视觉与点击信号，菜单内容与去向由首页配置决定。

const FROST_SHADER: Shader = preload("res://shaders/ice_crystal_frost.gdshader")

@export var bar_texture: Texture2D
@export var label_font: Font
@export var label_font_size: int = 44
@export var tint: Color = Color(0.84, 0.93, 1.0)
@export var tint_hover: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var tint_pressed: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var tint_disabled: Color = Color(0.5, 0.58, 0.66)
@export var label_color: Color = Color(0.86, 0.92, 0.97)
## 九宫格边距（仅九宫格底图需要）；固定比例的整张底图把两个边距都设 0。
@export var slice_margin: int = 14
@export var slice_margin_vertical: int = 6
## 固定比例的成品图自带霜花与外框，关掉实时霜晶叠加层，避免叠到图外矩形空白区。
@export var frost_overlay: bool = true

@onready var _label: Label = %Label
@onready var _frost: ColorRect = %Frost


func _ready() -> void:
	text = ""
	_apply_frost_material()
	_frost.visible = frost_overlay
	_apply_styles()
	_apply_font()


func setup(display_text: String, enabled: bool) -> void:
	_label.text = display_text
	disabled = not enabled
	_frost.modulate.a = 1.0 if enabled else 0.35
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW


func _apply_font() -> void:
	if label_font != null:
		_label.add_theme_font_override("font", label_font)
	else:
		_label.remove_theme_font_override("font")
	_label.add_theme_font_size_override("font_size", label_font_size)
	_label.add_theme_color_override("font_color", label_color)


func _apply_frost_material() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = FROST_SHADER
	_frost.material = material


func _apply_styles() -> void:
	var hover: Color = tint_hover if tint_hover.a > 0.001 else tint.lightened(0.18)
	var pressed: Color = tint_pressed if tint_pressed.a > 0.001 else tint.darkened(0.15)
	add_theme_stylebox_override("normal", _make_style(tint))
	add_theme_stylebox_override("hover", _make_style(hover))
	add_theme_stylebox_override("pressed", _make_style(pressed))
	add_theme_stylebox_override("disabled", _make_style(tint_disabled))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _make_style(color: Color) -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	if bar_texture != null:
		style.texture = bar_texture
		style.texture_margin_left = float(slice_margin)
		style.texture_margin_right = float(slice_margin)
		style.texture_margin_top = float(slice_margin_vertical)
		style.texture_margin_bottom = float(slice_margin_vertical)
	style.modulate_color = color
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style