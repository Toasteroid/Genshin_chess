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


func configure(p_unit: UnitState, p_color: Color) -> void:
	unit = p_unit
	side_color = p_color
	queue_redraw()


## 逻辑状态变化后刷新外观（血量、倒地、阵亡）。
func refresh() -> void:
	queue_redraw()


## 平滑移动到某格的世界坐标（表现层自己 await 自己的补间，逻辑层不等）。
func move_to(target: Vector2, duration: float = 0.12) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self, "position", target, duration)
	await tween.finished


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

	# 监视中：头顶一圈提示
	if unit.is_on_overwatch():
		draw_arc(Vector2.ZERO, RADIUS + 4.0, 0.0, TAU, 24, Color(0.4, 0.75, 1.0, 0.9), 2.0)
