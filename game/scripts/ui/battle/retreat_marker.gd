class_name RetreatMarker
extends Node2D
## 表现层：单位成功撤退后**留在原地**的标记（用户 2026-11-21 要求：`>>`）。
##
## 为什么单独做个节点：小人离场后棋盘那一格会空出来，玩家需要知道
## 「这里是有人撤走的」而不是「这里本来没人」。标记本身不参与任何判定。

const TEXT: String = ">>"
const FONT_SIZE: int = 16
const COLOR: Color = Color(0.45, 0.95, 0.75, 0.95)
const OUTLINE: Color = Color(0.05, 0.10, 0.08, 0.9)

var text: String = TEXT
var color: Color = COLOR


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var measure: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var origin: Vector2 = Vector2(-measure.x * 0.5, FONT_SIZE * 0.36)
	# 描边一圈，保证在任何地形上都看得清
	for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, origin + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)