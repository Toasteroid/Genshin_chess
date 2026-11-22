class_name UnitView
extends Node2D
## 表现层：一个单位在棋盘上的样子（圆点 + 血条 + 状态描边）。
##
## 只读 UnitState（A-17）：位置/血量都由外部（Battle3v3Scene）在收到事件后调用 refresh 更新。
## 这个类不参与任何战斗规则，也不写逻辑状态。

const RADIUS: float = 11.0
const BAR_WIDTH: float = 26.0
const BAR_HEIGHT: float = 4.0
const BAR_OFFSET: float = 16.0

var unit: UnitState = null
var side_color: Color = Color.WHITE

## 当前正在跑的位移动画。**必须保留引用并在下次移动前 kill**：
## 否则多个 tween 同时改 `position`，旧的那个会朝过期目标跑，
## 表现就是「单位瞬移回上一个位置」（用户 2026-11-21 报的 bug）。
var _tween: Tween = null
## 位移的**目标**位置（不是当前位置）。仍在补间时它已经等于终点，
## 外部据此判断「要不要再发一次移动」，避免每帧新建 tween。
var _target: Vector2 = Vector2.ZERO


func configure(p_unit: UnitState, p_color: Color) -> void:
	unit = p_unit
	side_color = p_color
	_target = position
	queue_redraw()


## 逻辑状态变化后刷新外观（血量、倒地、阵亡）。
func refresh() -> void:
	queue_redraw()


## 平滑移动到某格的世界坐标（表现层自己 await 自己的补间，逻辑层不等）。
## 目标与上一次相同则直接返回 —— 这样调用方可以放心地「每帧对齐一次」。
func move_to(target: Vector2, duration: float = 0.12) -> void:
	if _target == target and _tween != null and _tween.is_valid():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_target = target
	_tween = create_tween()
	_tween.tween_property(self, "position", target, duration)
	await _tween.finished


## 位移终点（仍在补间时 = 终点，而不是当前位置）。
func target_position() -> Vector2:
	return _target


## 是否正在播走位补间。
func is_moving() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## 等当前这段走位补间播完（没有在播就立即返回）。
func await_move() -> void:
	if is_moving():
		await _tween.finished


## 直接落位（初始化 / 瞬移），无动画。
func snap_to(target: Vector2) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_target = target
	position = target


func _draw() -> void:
	if unit == null:
		return
	if unit.is_dead():
		# 阵亡：只留一个暗色叉号
		var d: float = RADIUS * 0.8
		draw_line(Vector2(-d, -d), Vector2(d, d), Color(0.5, 0.2, 0.2, 0.9), 2.0)
		draw_line(Vector2(-d, d), Vector2(d, -d), Color(0.5, 0.2, 0.2, 0.9), 2.0)
		return

	var body: Color = side_color
	if unit.is_downed():
		body = Color(0.45, 0.35, 0.35, 0.9)      # 倒地：灰暗
	elif unit.is_retreating():
		body = Color(0.4, 0.4, 0.45, 0.6)
	draw_circle(Vector2.ZERO, RADIUS, body)
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 24, body.lightened(0.45), 2.0)

	# 监视中：头顶一圈提示（原来误写在 hp_text() 的 return 之后，成了死代码 —— 一直没画出来）
	if unit.is_on_overwatch():
		draw_arc(Vector2.ZERO, RADIUS + 4.0, 0.0, TAU, 24, Color(0.4, 0.75, 1.0, 0.9), 2.0)

	if unit.is_downed() or unit.is_retreating():
		return

	# 血条
	var max_hp: int = unit.get_max_hp()
	var ratio: float = 1.0 if max_hp <= 0 else clampf(float(unit.get_hp()) / float(max_hp), 0.0, 1.0)
	var origin: Vector2 = Vector2(-BAR_WIDTH * 0.5, -BAR_OFFSET)
	draw_rect(Rect2(origin, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(0.1, 0.1, 0.12, 0.85))
	var hp_color: Color = Color(0.35, 0.8, 0.4)
	if ratio <= 0.3:
		hp_color = Color(0.85, 0.3, 0.25)
	elif ratio <= 0.6:
		hp_color = Color(0.9, 0.75, 0.3)
	draw_rect(Rect2(origin, Vector2(BAR_WIDTH * ratio, BAR_HEIGHT)), hp_color)

	# 血量数字。**必须有**：一次 12 点伤害在 26px 宽的血条上只有约 3px，
	# 用户 2026-11-21 就是因为看不出来而以为「敌人从没掉过血」。
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var text: String = hp_text()
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		draw_string(font, Vector2(-text_size.x * 0.5, BAR_OFFSET + 14.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.92, 0.93, 0.96, 0.95))


## 血条旁显示的文字（同时供测试断言 —— 让「画面有没有更新」变成可验证的）。
func hp_text() -> String:
	if unit == null:
		return ""
	return "%d/%d" % [unit.get_hp(), unit.get_max_hp()]
