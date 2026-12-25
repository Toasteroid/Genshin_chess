class_name LevelSelectSlantDivider
extends Control
## 选关页书页上的斜分隔线（纯表现、鼠标穿透）：
## 与章节面板/滚动条同斜率，从 CHAPTER INDEX 页眉下方开始，向下左贯穿章节区；
## 线段会穿过左侧宋体书脊右侧的空白区，不压标题、路线 Tab 与返回按钮。

var sheet_size: Vector2 = Vector2(1728.0, 920.0)
var sheet_pad: Vector2 = Vector2(56.0, 44.0)
## 线段起点（内页坐标）：右侧章节栏左缘，页眉分隔线下方。
var line_inner_x: float = 0.0
var body_top: float = 0.0
var body_height: float = 0.0
var slope: float = 0.0
var line_color: Color = Color(0.06, 0.17, 0.27, 0.16)
var line_width: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## 页面坐标（即本全屏覆盖层的局部坐标）；测试直接用它断言斜率与可见范围。
func divider_points() -> PackedVector2Array:
	var sheet_pos: Vector2 = (size - sheet_size) * 0.5
	var top: Vector2 = sheet_pos + sheet_pad + Vector2(line_inner_x, body_top)
	return PackedVector2Array([top, top + Vector2(-slope * body_height, body_height)])


func _draw() -> void:
	var points: PackedVector2Array = divider_points()
	if points.size() == 2:
		draw_line(points[0], points[1], line_color, line_width, true)
