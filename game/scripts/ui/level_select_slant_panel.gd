class_name LevelSelectSlantPanel
extends PanelContainer
## 选关页的斜向章节面板：视觉由 slant_panel_*.png 九宫格提供；
## 这里只补一个几何命中测试——透明斜角区域不拦截鼠标/悬停，避免点空角进关。

var shear: float = 60.0
var panel_height: float = 268.0


func _has_point(point: Vector2) -> bool:
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	# 重写 _has_point 会跳过 Control 自带的矩形检查：先显式拒绝面板上下/左右之外的点，
	# 否则 clamp 后的斜边公式会把相邻行之间的空白也判定为命中。
	if point.x < 0.0 or point.x > size.x or point.y < 0.0 or point.y > panel_height:
		return false
	var t: float = clampf(point.y / panel_height, 0.0, 1.0)
	var left: float = shear * (1.0 - t)
	var right: float = size.x - shear * t
	return point.x >= left and point.x <= right
