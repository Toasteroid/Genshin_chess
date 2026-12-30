extends Control
## vol4 MV 结尾段（104.252~结束）：只画纯黑底。
## 2026-12-27 用户定稿：结尾两屏报幕（Welcome to / Snezhnaya、Lunar-Flare Studios / Presents）
## **不再压进视频**（视频压缩后大理石纹发白看不清）；改为运行时外挂层 MvEndingOverlay
## 按剧本 video 动作 ending 数据叠加 1920×1080 透明底烘焙卡（game/assets/video/ending/card1.png / card2.png），
## 与台词字幕同一处理方式。烘焙脚本：tools/vol4_mv/bake_ending_cards.py。

const W: float = 1920.0
const H: float = 1080.0

var _time: float = 0.0


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_time(t: float) -> void:
	_time = t
	queue_redraw()


func _draw() -> void:
	# 结尾段 = 纯黑场；标题卡由游戏内 MvEndingOverlay 叠加（不压进视频）
	draw_rect(Rect2(0.0, 0.0, W, H), Color(0.0, 0.0, 0.0, 1.0), true)
