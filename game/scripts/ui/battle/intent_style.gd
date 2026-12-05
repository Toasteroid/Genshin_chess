class_name IntentStyle
extends RefCounted
## 表现层常量：敌人意图的视觉样式（红 = 威胁，与玩家蓝色瞄准线区分）。
## 抽成资源式常量是为了让 BoardView 的绘制代码里不出现魔法数字/颜色。

const RING: Color = Color(1.0, 0.36, 0.28, 0.95)
const RING_SOFT: Color = Color(1.0, 0.36, 0.28, 0.55)
const LINE: Color = Color(1.0, 0.36, 0.28, 0.55)
const WIDTH: float = 2.0
const DASH: float = 6.0
const OUTER_RADIUS: float = 13.0
const INNER_RADIUS: float = 8.0
