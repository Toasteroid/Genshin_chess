extends "res://scripts/ui/screen_frost_frame.gd"
## 主页“结霜画框”：在共享的贴边霜花画框（screen_frost_frame）之上叠加主页专属装饰：
## 左上/右下角饰由共享层负责，右上角另叠苍星冰花纹章，标题下方有斜向星轨，顶部/底部有星点。
## 只负责表现（不识别输入、不持有状态）；背景仍是 home.tscn 的 Background 图片，本层不替换它。

const STAR_CORE: Color = Color(0.93, 0.985, 1.0, 0.86)
const STAR_HALO: Color = Color(0.60, 0.83, 1.0, 0.14)
const EMBLEM_FULL: Color = Color(1.0, 1.0, 1.0, 0.94)

var _emblem: Texture2D = null


func _ready() -> void:
	super._ready()
	_emblem = UiStyleClass.ui_texture("button.ice_star_flower_emblem")


func _draw() -> void:
	if size.x < 320.0 or size.y < 240.0:
		return
	super._draw()
	_draw_edge_stars()
	_draw_title_flourish()
	if _emblem != null:
		draw_texture_rect(_emblem, Rect2(size.x - 356.0, 38.0, 246.0, 246.0), false, EMBLEM_FULL)


func _draw_edge_stars() -> void:
	# 顶部中央留一颗小苍星，底部中央留一颗更小的冰晶菱形；克制、不对称。
	_draw_star(Vector2(size.x * 0.5, 30.0), 8.0, STAR_CORE, STAR_HALO)
	_draw_star(Vector2(size.x * 0.5, size.y - 30.0), 5.0, Color(0.80, 0.93, 1.0, 0.58), Color(0.6, 0.83, 1.0, 0.12))
	# 右上角纹章下方引出一段极细的斜向星轨，和菜单的斜排呼应。
	var start: Vector2 = Vector2(size.x - 500.0, 92.0)
	var end: Vector2 = Vector2(size.x - 392.0, 150.0)
	draw_line(start, end, Color(0.78, 0.92, 1.0, 0.36), 1.0, true)
	_draw_star(end, 5.0, Color(0.86, 0.96, 1.0, 0.72), STAR_HALO)


## 标题下方的斜向星轨：菜单改为右上→左下后，星轨改为同向的“右上→左下”，让两处斜线同向。
func _draw_title_flourish() -> void:
	var start: Vector2 = Vector2(620.0, 326.0)
	var end: Vector2 = Vector2(360.0, 360.0)
	draw_line(start, end, Color(0.015, 0.055, 0.11, 0.25), 3.2, true)
	draw_line(start, end, Color(0.82, 0.94, 1.0, 0.58), 1.6, true)
	_draw_star(start, 9.0, STAR_CORE, STAR_HALO)
	draw_colored_polygon(PackedVector2Array([
		end + Vector2(0.0, -5.0),
		end + Vector2(3.2, 0.0),
		end + Vector2(0.0, 5.0),
		end + Vector2(-3.2, 0.0),
	]), Color(0.84, 0.95, 1.0, 0.66))
	# 星轨上的两粒小星尘。
	_draw_star(start.lerp(end, 0.43) + Vector2(0.0, -10.0), 3.2, Color(0.84, 0.96, 1.0, 0.55), STAR_HALO)
	_draw_star(start.lerp(end, 0.72) + Vector2(0.0, 7.0), 2.6, Color(0.84, 0.96, 1.0, 0.45), STAR_HALO)


func _draw_star(center: Vector2, arm: float, color: Color, halo: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -arm * 1.9),
		center + Vector2(arm * 0.68, 0.0),
		center + Vector2(0.0, arm * 1.9),
		center + Vector2(-arm * 0.68, 0.0),
	]), halo)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-arm * 1.45, 0.0),
		center + Vector2(0.0, -arm * 0.62),
		center + Vector2(arm * 1.45, 0.0),
		center + Vector2(0.0, arm * 0.62),
	]), halo)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -arm),
		center + Vector2(arm * 0.34, 0.0),
		center + Vector2(0.0, arm),
		center + Vector2(-arm * 0.34, 0.0),
	]), color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-arm * 0.78, 0.0),
		center + Vector2(0.0, -arm * 0.34),
		center + Vector2(arm * 0.78, 0.0),
		center + Vector2(0.0, arm * 0.34),
	]), color)
	draw_circle(center, maxf(0.7, arm * 0.18), Color(1.0, 1.0, 1.0, 0.92))
