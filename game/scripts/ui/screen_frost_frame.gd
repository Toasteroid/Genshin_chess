extends Control
## 页面边缘结霜画框（共享表现层）：切角细线外框 + 贴边霜花带 + 四角冰霜角饰。
## 2026-12-25：霜花与角饰边缘按贴图真实 alpha 边界贴紧视口四边（不再向内缩 30–70px）；
## 霜花带按“平边贴屏幕、凸起朝内”定向：上下与左右两对边的厚度方向镜像相反（上/右 flip_y，下/左不翻），
## 只沿边方向交错翻转；切角细线本身已四边对称。主页与选关页共用。只负责表现，鼠标穿透，不读输入、不持状态。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const GARLAND_ASPECT: float = 1536.0 / 177.0
## 单块霜花带最大显示长度；超过就把边长均分成更多块，避免大屏上装饰被拉变形。
const GARLAND_MAX_PIECE: float = 800.0
## 霜花带贴图的有效 alpha 上下留白（6/177）；贴边时按它把可见霜花推到视口边缘。
const GARLAND_ALPHA_MARGIN: float = 6.0 / 177.0
## 角饰贴图（512×512）的可见 alpha 半宽/半高；用于让四角霜花真正贴边。
const CORNER_X_EXTENT: float = (507.0 - 4.0) * 0.5 / 512.0
const CORNER_Y_EXTENT: float = (492.0 - 19.0) * 0.5 / 512.0
const FROST_TINT: Color = Color(0.94, 0.98, 1.0, 0.94)
const FROST_TINT_SMALL: Color = Color(0.94, 0.98, 1.0, 0.84)
const LINE_BRIGHT: Color = Color(0.86, 0.95, 1.0, 0.48)
const LINE_SOFT: Color = Color(0.62, 0.82, 0.98, 0.30)
const LINE_SHADOW: Color = Color(0.02, 0.06, 0.12, 0.26)
const EDGE_GAP: float = 0.0
const EDGE_STRIP_MARGIN: float = 20.0

@export var draw_trim: bool = true
@export var draw_frost: bool = true
@export var draw_top_right_corner: bool = true

var _frost_corner: Texture2D = null
var _frost_garland: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	_frost_corner = UiStyleClass.ui_texture("button.ice_frost_corner")
	_frost_garland = UiStyleClass.ui_texture("button.ice_frost_garland")


func _draw() -> void:
	if size.x < 320.0 or size.y < 240.0:
		return
	if draw_trim:
		var outer: PackedVector2Array = _chamfer_rect(28.0, 74.0)
		var inner: PackedVector2Array = _chamfer_rect(38.0, 58.0)
		_draw_trim(outer, 1.5, LINE_BRIGHT, LINE_SHADOW)
		_draw_trim(inner, 1.0, LINE_SOFT, LINE_SHADOW)
	if draw_frost:
		_draw_frost_border()


## 四周结霜：四条霜花带从距角 20px 处开始、按上下左右四边的真实 alpha 贴边；
## 四角以冰花角饰收口（左下角大、其余小；主页右上角另叠星花徽章）。
func _draw_frost_border() -> void:
	if _frost_corner == null or _frost_garland == null:
		return
	var margin: float = EDGE_STRIP_MARGIN
	_draw_garland_strip(true, true, margin, size.x - margin)
	_draw_garland_strip(true, false, margin, size.x - margin)
	_draw_garland_strip(false, true, margin, size.y - margin)
	_draw_garland_strip(false, false, margin, size.y - margin)
	var small: float = 92.0
	var large: float = 176.0
	_draw_frost_corner(_corner_center(true, true, small), small, true, true, FROST_TINT_SMALL)
	if draw_top_right_corner:
		_draw_frost_corner(_corner_center(false, true, small), small, false, true, FROST_TINT_SMALL)
	_draw_frost_corner(_corner_center(true, false, large), large, true, false, FROST_TINT)
	_draw_frost_corner(_corner_center(false, false, small), small, false, false, FROST_TINT_SMALL)


## 角饰中心：使贴图可见 alpha 的外侧边缘正好落在视口边缘（EDGE_GAP 可整体内缩）。
func _corner_center(left: bool, top: bool, side: float) -> Vector2:
	var offset_x: float = CORNER_X_EXTENT * side + EDGE_GAP
	var offset_y: float = CORNER_Y_EXTENT * side + EDGE_GAP
	return Vector2(offset_x if left else size.x - offset_x, offset_y if top else size.y - offset_y)


## 一条边上的霜花带：start 到 end 铺满；把可见霜花外沿贴到视口边，而不是贴图盒子中心。
func _draw_garland_strip(horizontal: bool, edge_start: bool, start: float, end: float) -> void:
	if _frost_garland == null:
		return
	var span: float = end - start
	if span <= 4.0:
		return
	var count: int = maxi(1, int(ceil(span / GARLAND_MAX_PIECE)))
	var piece_length: float = span / float(count)
	var thickness: float = piece_length / GARLAND_ASPECT
	# 可见 alpha 起点到图片中心的距离（贴边时用它决定中心位置）。
	var edge_offset: float = thickness * (0.5 - GARLAND_ALPHA_MARGIN) + EDGE_GAP
	for index: int in count:
		var longitudinal: float = start + piece_length * (float(index) + 0.5)
		var flips: Vector2i = garland_flips(horizontal, edge_start, index)
		var flip_x: bool = flips.x == 1
		var flip_y: bool = flips.y == 1
		if horizontal:
			var center_y: float = edge_offset if edge_start else size.y - edge_offset
			_draw_piece(_frost_garland, Vector2(longitudinal, center_y), Vector2(piece_length, thickness), 0.0, flip_x, flip_y, FROST_TINT)
		else:
			var center_x: float = edge_offset if edge_start else size.x - edge_offset
			_draw_piece(_frost_garland, Vector2(center_x, longitudinal), Vector2(piece_length, thickness), PI * 0.5, flip_x, flip_y, FROST_TINT)


## 霜花带贴图的平边在贴图下缘（v=+1），凸起在上缘（v=-1）。
## 平边必须贴屏幕边缘、凸起朝内，因此上下、左右两对边的厚度方向翻转必须相反：
##   上边 flip_y；下边不翻；左边旋转 +90° 后不翻；右边 flip_y。
## 沿边方向交错翻转只是让重复块不雷同，不能拿去翻厚度方向（否则相邻块会一半朝里一半朝外）。
## 返回 (flip_x, flip_y)；公开给守卫测试，防止再退回“对边同向”。
func garland_flips(horizontal: bool, edge_start: bool, index: int) -> Vector2i:
	var across: int = 0
	if horizontal:
		across = 1 if edge_start else 0
	else:
		across = 0 if edge_start else 1
	return Vector2i(index % 2, across)


func _draw_frost_corner(center: Vector2, side: float, flip_x: bool, flip_y: bool, modulate: Color) -> void:
	_draw_piece(_frost_corner, center, Vector2(side, side), 0.0, flip_x, flip_y, modulate)


## 在局部变换里画一张固定比例贴图：翻转与旋转不会改变它的长宽比。
func _draw_piece(texture: Texture2D, center: Vector2, target_size: Vector2, rotation: float, flip_x: bool, flip_y: bool, modulate: Color) -> void:
	draw_set_transform(center, rotation, Vector2(-1.0 if flip_x else 1.0, -1.0 if flip_y else 1.0))
	draw_texture_rect(texture, Rect2(-target_size * 0.5, target_size), false, modulate)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _chamfer_rect(inset: float, cut: float) -> PackedVector2Array:
	var w: float = size.x
	var h: float = size.y
	return PackedVector2Array([
		Vector2(inset + cut, inset),
		Vector2(w - inset - cut, inset),
		Vector2(w - inset, inset + cut),
		Vector2(w - inset, h - inset - cut),
		Vector2(w - inset - cut, h - inset),
		Vector2(inset + cut, h - inset),
		Vector2(inset, h - inset - cut),
		Vector2(inset, inset + cut),
		Vector2(inset + cut, inset),
	])


## 先垫一层深蓝柔影再画亮线：在亮雪与暗夜两种背景上都读得出来。
func _draw_trim(points: PackedVector2Array, width: float, color: Color, shadow: Color) -> void:
	draw_polyline(points, shadow, width + 2.4, true)
	draw_polyline(points, color, width, true)
