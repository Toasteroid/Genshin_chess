class_name VitalsBars
extends Control
## 表现层：HP（绿）+ WILL（黄）双条（UI-09）。
##
## 依据《玩家操控UI.md》1.1：两条量表紧贴头像框右侧，结合处由渲染顺序遮挡（双条在下层）。
##
## **文字放在条外面**（用户 2026-11-21 反馈：条太细，条内白字看不清 —— 二选一里选了外置）。
## 条本身保持细长，数值写在右侧，字号 12。
##
## 只读 UnitState（A-17）：不改任何状态。

const HP_COLOR: Color = Color(0.35, 0.80, 0.40)
const WILL_COLOR: Color = Color(0.95, 0.80, 0.30)
const BACK_COLOR: Color = Color(0.10, 0.11, 0.13, 0.92)
const BORDER_COLOR: Color = Color(0.55, 0.58, 0.64, 0.85)
const TEXT_COLOR: Color = Color(0.90, 0.92, 0.96, 0.98)
const BAR_HEIGHT: float = 18.0
const GAP: float = 8.0
const PADDING: float = 3.0
## 右侧数值区宽度（文字外置，避免压在条上看不清）
const TEXT_WIDTH: float = 86.0
const FONT_SIZE: int = 12

var _hp_ratio: float = 1.0
var _will_ratio: float = 1.0
var _hp_text: String = ""
var _will_text: String = ""


## 绑定一个单位；传 null 表示清空。
func configure(unit: UnitState) -> void:
	if unit == null:
		_hp_ratio = 0.0
		_will_ratio = 0.0
		_hp_text = "-"
		_will_text = "-"
		queue_redraw()
		return
	var max_hp: int = unit.get_max_hp()
	_hp_ratio = 0.0 if max_hp <= 0 else clampf(float(unit.get_hp()) / float(max_hp), 0.0, 1.0)
	# WILL 满值每个角色不同（level1.WILL -> AttributeSet.WILL，可被 Hediff 改），必须读接口
	var max_will: float = unit.get_will_max()
	_will_ratio = 0.0 if max_will <= 0.0 else clampf(unit.get_will() / max_will, 0.0, 1.0)
	_hp_text = "%d/%d" % [unit.get_hp(), max_hp]
	_will_text = "%d/%d" % [int(round(unit.get_will())), int(round(max_will))]
	queue_redraw()


func hp_ratio() -> float:
	return _hp_ratio


func will_ratio() -> float:
	return _will_ratio


func hp_text() -> String:
	return _hp_text


func will_text() -> String:
	return _will_text


func _draw() -> void:
	var bar_width: float = maxf(0.0, size.x - PADDING * 2.0 - TEXT_WIDTH)
	var y: float = PADDING
	_draw_row(Rect2(PADDING, y, bar_width, BAR_HEIGHT), _hp_ratio, HP_COLOR, _hp_text)
	y += BAR_HEIGHT + GAP
	_draw_row(Rect2(PADDING, y, bar_width, BAR_HEIGHT), _will_ratio, WILL_COLOR, _will_text)


## 一行 = 条 + 右侧数值（数值在条外，任何条宽都看得清）。
func _draw_row(rect: Rect2, ratio: float, color: Color, label: String) -> void:
	draw_rect(rect, BACK_COLOR)
	if ratio > 0.0:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), color)
	draw_rect(rect, BORDER_COLOR, false, 1.0)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(rect.position.x + rect.size.x + 8.0, rect.position.y + rect.size.y - 3.0),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)