class_name RetreatMarker
extends Node2D
## 表现层：单位成功撤退后**留在原地**的标记（用户 2026-11-21 要求：`>>`）。
##
## 为什么单独做个节点：小人离场后棋盘那一格会空出来，玩家需要知道
## 「这里是有人撤走的」而不是「这里本来没人」。标记本身不参与任何判定。

const StyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
const TEXT: String = ">>"

var text: String = TEXT
var color: Color = StyleClass.RETREAT_ACCENT


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var measure: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, StyleClass.RETREAT_FONT_SIZE)
	var origin: Vector2 = Vector2(-measure.x * 0.5, StyleClass.RETREAT_FONT_SIZE * 0.36)
	# 描边一圈，保证在任何地形上都看得清
	for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, origin + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, StyleClass.RETREAT_FONT_SIZE, StyleClass.RETREAT_OUTLINE_COLOR)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, StyleClass.RETREAT_FONT_SIZE, color)