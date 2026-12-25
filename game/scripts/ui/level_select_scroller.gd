class_name LevelSelectScroller
extends Control
## 选关页斜向滚动视口：content 沿一条斜轨平移（每次滚动 dx = slope * dy）。
## 正常范围 0..normal_max；滚到底后仍允许继续超滚一段，停止输入后平滑弹回 normal_max。
## 2026-12-25：按用户“斜向几何切割 + 斜着滚动 + 尾部可超滚回弹”的要求实现。
## 只负责滚动状态与内容位移、滚轮输入；不读写游戏进度，不决定能否进关。

signal scroll_changed(offset: float)

const WHEEL_STEP: float = 46.0
const BOUNCE_DELAY: float = 0.32
const BOUNCE_DURATION: float = 0.38

var content: Control = null
var content_height: float = 0.0
## 纵向每滚 1px，横向同向偏移 slope px（与面板斜边、斜向滚动条同斜率）。
var slope: float = 0.0
var overscroll_limit: float = 260.0
var scroll_offset: float = 0.0

var _idle: float = 0.0
var _bouncing: bool = false
var _bounce_from: float = 0.0
var _bounce_t: float = 0.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	set_process_input(true)


func setup(p_content: Control, p_content_height: float, p_slope: float, p_overscroll_limit: float) -> void:
	content = p_content
	content_height = p_content_height
	slope = p_slope
	overscroll_limit = maxf(0.0, p_overscroll_limit)
	if content != null and content.get_parent() != self:
		add_child(content)
	scroll_offset = 0.0
	_idle = 0.0
	_bouncing = false
	_bounce_t = 0.0
	_apply_scroll(true)


func normal_max() -> float:
	return maxf(0.0, content_height - size.y)


func overscroll_extent() -> float:
	return maxf(0.0, scroll_offset - normal_max())


## 正数向下滚；允许超过 normal_max 直到 normal_max + overscroll_limit。
func scroll_by(amount: float) -> void:
	if is_zero_approx(amount):
		return
	_bouncing = false
	_bounce_t = 0.0
	_idle = 0.0
	var limit: float = normal_max() + overscroll_limit
	scroll_offset = clampf(scroll_offset + amount, 0.0, limit)
	_apply_scroll(true)


## 滚动条拖动/点击：只映射正常范围，不产生超滚。
func set_progress(progress: float) -> void:
	_bouncing = false
	_bounce_t = 0.0
	_idle = 0.0
	scroll_offset = clampf(progress, 0.0, 1.0) * normal_max()
	_apply_scroll(true)


## 调试/测试用：不触发回弹，在扩展范围内直接设置（也允许超滚）。
func set_scroll_offset(offset: float) -> void:
	_bouncing = false
	_bounce_t = 0.0
	_idle = 0.0
	scroll_offset = clampf(offset, 0.0, normal_max() + overscroll_limit)
	_apply_scroll(true)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if not button.pressed:
			return
		if button.button_index != MOUSE_BUTTON_WHEEL_DOWN and button.button_index != MOUSE_BUTTON_WHEEL_UP:
			return
		if not get_global_rect().has_point(button.position):
			return
		var factor: float = button.factor if button.factor > 0.0 else 1.0
		var amount: float = WHEEL_STEP * factor
		scroll_by(amount if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -amount)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if content == null:
		return
	var maximum: float = normal_max()
	if scroll_offset > maximum + 0.001:
		if _bouncing:
			_bounce_t += delta
			var t: float = clampf(_bounce_t / BOUNCE_DURATION, 0.0, 1.0)
			var eased: float = 1.0 - (1.0 - t) * (1.0 - t)
			scroll_offset = lerpf(_bounce_from, maximum, eased)
			if t >= 1.0:
				_bouncing = false
				scroll_offset = maximum
			_apply_scroll(true)
		else:
			_idle += delta
			if _idle >= BOUNCE_DELAY:
				_bouncing = true
				_bounce_from = scroll_offset
				_bounce_t = 0.0
	elif _bouncing:
		_bouncing = false


func _apply_scroll(emit: bool) -> void:
	if content != null:
		content.position = Vector2(slope * scroll_offset, -scroll_offset)
	if emit:
		scroll_changed.emit(scroll_offset)
