class_name FloatTextComponent
extends RefCounted
## 表现层：**一种一过性文字**的数据定义（文案 / 颜色 / 寿命 / 上飘速度 / 字号 / 出生偏移）。
##
## 组件只声明「显示什么、怎么显示」，**不持有任何运行期状态**；
## 寿到哪、飘到哪、同帧错开这些状态全部由 FloatTextLayer 持有。
##
## 只服务**一过性**文字（出现 → 消失）。以下三类**不要**搬进来：
##   - 常态显示：HP 数字 / 护甲数字 / 倒地倒计时 / 缺图兜底（UnitView._draw 从状态派生）；
##   - 撤离留痕 `>>`（RetreatMarker：挂在格子上，不自行消失）；
##   - HUD / 面板 / 台词气泡的 Label（屏幕空间，各有主人）。

var id: StringName = &""
var text: String = ""
var color: Color = Color.WHITE
var outline_color: Color = Color(0.05, 0.05, 0.07, 0.9)
var font_size: int = 16
var lifetime: float = 0.9
var rise_speed: float = 42.0
var spawn_offset: Vector2 = Vector2(0.0, -14.0)


static func make(p_id: StringName, p_text: String, p_color: Color) -> FloatTextComponent:
	var component: FloatTextComponent = FloatTextComponent.new()
	component.id = p_id
	component.text = p_text
	component.color = p_color
	return component
