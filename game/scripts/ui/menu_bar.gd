class_name MenuBarItem
extends Button
## 首页菜单条：原神 UI_SubBar 底图 + 冰晶叠加层 + 居中文字。
## 只负责自身视觉与点击信号，菜单内容与去向由首页配置决定。

const FROST_SHADER: Shader = preload("res://shaders/ice_crystal_frost.gdshader")

@export var bar_texture: Texture2D
@export var label_font: Font
@export var label_font_size: int = 44
@export var tint: Color = Color(0.84, 0.93, 1.0)
@export var tint_disabled: Color = Color(0.5, 0.58, 0.66)
@export var label_color: Color = Color(0.86, 0.92, 0.97)
@export var slice_margin: int = 14

@onready var _label: Label = %Label
@onready var _frost: ColorRect = %Frost


func _ready() -> void:
	text = ""
	_apply_frost_material()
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
	add_theme_stylebox_override("normal", _make_style(tint))
	add_theme_stylebox_override("hover", _make_style(tint.lightened(0.18)))
	add_theme_stylebox_override("pressed", _make_style(tint.darkened(0.15)))
	add_theme_stylebox_override("disabled", _make_style(tint_disabled))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _make_style(color: Color) -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	if bar_texture != null:
		style.texture = bar_texture
		style.texture_margin_left = float(slice_margin)
		style.texture_margin_right = float(slice_margin)
		style.texture_margin_top = 6.0
		style.texture_margin_bottom = 6.0
	style.modulate_color = color
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style