class_name VitalsBars
extends Control
## 表现层：HP（绿）+ WILL（黄）双条（UI-09）。
##
## 依据《玩家操控UI.md》1.1：两条量表紧贴在角色头像框右侧，
## 与头像框的结合处要「遮挡处理」—— 由调用方让左端压到头像下面（本类只管画）。
##
## 只读 UnitState（A-17）：不改任何状态。

const HP_COLOR: Color = Color(0.35, 0.80, 0.40)
const WILL_COLOR: Color = Color(0.95, 0.80, 0.30)
const BACK_COLOR: Color = Color(0.10, 0.11, 0.13, 0.92)
const BORDER_COLOR: Color = Color(0.55, 0.58, 0.64, 0.85)
const BAR_HEIGHT: float = 16.0
const GAP: float = 6.0
const PADDING: float = 3.0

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
	_hp_ratio = clampf(_hp_ratio, 0.0, 1.0)
	# WILL 的满值没有单独接口：用「当前 WILL / 开局 WILL」不可得，这里按 100 归一（R-19 的士气基准）
	_will_ratio = clampf(unit.get_will() / 100.0, 0.0, 1.0)
	_hp_text = "%d/%d" % [unit.get_hp(), max_hp]
	_will_text = "%d" % int(round(unit.get_will()))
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
	var bar_width: float = maxf(0.0, size.x - PADDING * 2.0)
	var y: float = PADDING
	_draw_bar(Rect2(PADDING, y, bar_width, BAR_HEIGHT), _hp_ratio, HP_COLOR, "HP " + _hp_text)
	y += BAR_HEIGHT + GAP
	_draw_bar(Rect2(PADDING, y, bar_width, BAR_HEIGHT), _will_ratio, WILL_COLOR, "WILL " + _will_text)


func _draw_bar(rect: Rect2, ratio: float, color: Color, label: String) -> void:
	draw_rect(rect, BACK_COLOR)
	if ratio > 0.0:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), color)
	draw_rect(rect, BORDER_COLOR, false, 1.0)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, rect.position + Vector2(6.0, rect.size.y - 4.0), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.88, 0.90, 0.94, 0.95))