class_name DamagePopup
extends Node2D
## 表现层：一条伤害/状态飘字（UI-12）。
##
## 纯表现：不读战斗状态、不改任何东西。
## 生命周期用 `tick(delta)` 推进（`_process` 只是调用它）——
## 这样 headless 测试可以手动推进时间，不必等真实帧。

const RISE_SPEED: float = 42.0
const OUTLINE_COLOR: Color = Color(0.05, 0.05, 0.07, 0.9)
const FONT_SIZE: int = 16

var text: String = ""
var color: Color = Color.WHITE
var lifetime: float = 0.9
var age: float = 0.0


func setup(p_text: String, p_color: Color, p_lifetime: float = 0.9) -> void:
	text = p_text
	color = p_color
	lifetime = maxf(0.05, p_lifetime)
	age = 0.0
	queue_redraw()


## 推进一帧。返回 true 表示该消失了。
func tick(delta: float) -> bool:
	age += delta
	position.y -= RISE_SPEED * delta
	modulate.a = clampf(1.0 - age / lifetime, 0.0, 1.0)
	return age >= lifetime


func _process(delta: float) -> void:
	if tick(delta):
		queue_free()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null or text.is_empty():
		return
	var measure: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var origin: Vector2 = Vector2(-measure.x * 0.5, 0.0)
	# 描边一圈 + 主文字，保证在任何底色上都读得清
	for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, origin + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_COLOR)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)