class_name DashedFrame
extends Control
## 虚线框（空槽位用）。StyleBoxFlat 画不了虚线，这里自绘点线边框。
var line_color: Color = Color(0.24, 0.32, 0.42, 0.9)
var dash: float = 6.0
var gap: float = 5.0
var radius: float = 14.0


func _draw() -> void:
	var width: float = size.x
	var height: float = size.y
	_dash_line(Vector2(radius, 0.0), Vector2(width - radius, 0.0))
	_dash_line(Vector2(radius, height), Vector2(width - radius, height))
	_dash_line(Vector2(0.0, radius), Vector2(0.0, height - radius))
	_dash_line(Vector2(width, radius), Vector2(width, height - radius))
	draw_arc(Vector2(radius, radius), radius, PI, PI * 1.5, 12, line_color, 1.0)
	draw_arc(Vector2(width - radius, radius), radius, PI * 1.5, TAU, 12, line_color, 1.0)
	draw_arc(Vector2(radius, height - radius), radius, PI * 0.5, PI, 12, line_color, 1.0)
	draw_arc(Vector2(width - radius, height - radius), radius, 0.0, PI * 0.5, 12, line_color, 1.0)


func _dash_line(from: Vector2, to: Vector2) -> void:
	var length: float = from.distance_to(to)
	if length <= 0.0:
		return
	var direction: Vector2 = (to - from) / length
	var travelled: float = 0.0
	while travelled < length:
		var segment: float = minf(dash, length - travelled)
		draw_line(from + direction * travelled, from + direction * (travelled + segment), line_color, 1.0)
		travelled += dash + gap
