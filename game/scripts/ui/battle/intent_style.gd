class_name IntentStyle
extends RefCounted
## 表现层常量：敌人意图的视觉样式。
##
## 颜色口径（用户 2026-12-05）：
##   - 第一 AP = 蓝色，第二 AP = 黄色；
##   - 移动沿**实际经过的格子**画虚线；
##   - 开火用**平行双虚线**（与移动区分）；
##   - 一次性结束回合的动作（开火/技能/监视/结束回合）只有第一 AP，因此只有蓝色。
## 抽成常量是为了让 BoardView 的绘制代码里不出现魔法数字/颜色。

const AP1: Color = Color(0.36, 0.69, 1.0, 0.95)
const AP1_SOFT: Color = Color(0.36, 0.69, 1.0, 0.5)
const AP2: Color = Color(1.0, 0.85, 0.3, 0.95)
const AP2_SOFT: Color = Color(1.0, 0.85, 0.3, 0.5)

const WIDTH: float = 2.0
const DASH: float = 6.0
const GAP: float = 5.0
## 开火的双线间距（像素，垂直于射线方向）
const FIRE_GAP: float = 3.5
const OUTER_RADIUS: float = 13.0
const INNER_RADIUS: float = 8.0


## 第一/第二 AP 的主色。
static func color_of(ap_index: int) -> Color:
	return AP2 if ap_index >= 2 else AP1


static func soft_color_of(ap_index: int) -> Color:
	return AP2_SOFT if ap_index >= 2 else AP1_SOFT
