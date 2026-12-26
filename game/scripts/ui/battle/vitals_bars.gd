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

## 量表的 A/B 对比色（和血条同口径：低对比、避免高饱和）
const StatBarViewClass = preload("res://scripts/ui/battle/stat_bar_view.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
## A/B 对比色与文字/描边颜色统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
## 条高（HUD 比例下比棋盘点位条粗，边框才看得出来）
const BAR_HEIGHT: float = 20.0
const AMMO_HEIGHT: float = 12.0
const FRAME_PX: float = 2.4
## 弹匣条更矮，边框也要按比例收细，否则整个条会被银色吞掉
const AMMO_FRAME_PX: float = 1.6
const GAP: float = 8.0
const PADDING: float = 3.0
## 右侧数值区宽度（文字外置，避免压在条上看不清）
const TEXT_WIDTH: float = 86.0
const FONT_SIZE: int = 12


## 三量表底板显示矩形（相对 VitalsBars 本地；BattleHud 的玻璃宿主与自绘边框共用同一几何）。
static func plate_rect_for(bar_size: Vector2) -> Rect2:
	var bar_width: float = maxf(0.0, bar_size.x - PADDING * 2.0 - TEXT_WIDTH)
	return Rect2(-8.0, -7.0, bar_width + 18.0, bar_size.y + 16.0)

var _hp_ratio: float = 1.0
var _will_ratio: float = 1.0
var _hp_text: String = ""
var _hp_parts: Array[Dictionary] = []
var _will_text: String = ""
## 当前武器弹匣：WILL 条下方的分离小条；每发一格
var _ammo: int = 0
var _ammo_cap: int = 0
var _ammo_infinite: bool = false
## 2026-12-27 第 17 批：晨雪玻璃窄底板贴图（_ready 预热并持有引用；缺图时省略背景）
var _plate_texture: Texture2D = null

## 三条量表（HP / WILL / 弹匣）：都用 StatBarView（HPBar 贴图框 + 同一个 shader）
var _hp_view = null
var _will_view = null
var _ammo_view = null


func _ready() -> void:
	_plate_texture = BattleStyleClass.vitals_plate_texture()
	_hp_view = _make_bar("HpBar", BattleStyleClass.VITALS_HP_PAL_A, BattleStyleClass.VITALS_HP_PAL_B, BAR_HEIGHT)
	_will_view = _make_bar("WillBar", BattleStyleClass.VITALS_WILL_PAL_A, BattleStyleClass.VITALS_WILL_PAL_B, BAR_HEIGHT)
	_ammo_view = _make_bar("AmmoBar", BattleStyleClass.VITALS_AMMO_PAL_A, BattleStyleClass.VITALS_AMMO_PAL_B,
		AMMO_HEIGHT, AMMO_FRAME_PX)
	_layout_bars()


func _make_bar(node_name: String, pal_a: Color, pal_b: Color, height: float,
		frame_px: float = FRAME_PX):
	var bar = StatBarViewClass.new()
	bar.name = node_name
	bar.custom_minimum_size = Vector2(0.0, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	bar.setup(pal_a, pal_b, frame_px)
	return bar


## 三条的位置：HP / WILL / 弹匣自上而下，右边都留出数值区。
func _layout_bars() -> void:
	if _hp_view == null:
		return
	var bar_width: float = maxf(0.0, size.x - PADDING * 2.0 - TEXT_WIDTH)
	_hp_view.position = Vector2(PADDING, PADDING)
	_hp_view.size = Vector2(bar_width, BAR_HEIGHT)
	_will_view.position = Vector2(PADDING, PADDING + BAR_HEIGHT + GAP)
	_will_view.size = Vector2(bar_width, BAR_HEIGHT)
	_ammo_view.position = Vector2(PADDING, PADDING + (BAR_HEIGHT + GAP) * 2.0)
	_ammo_view.size = Vector2(bar_width, AMMO_HEIGHT)


## 绑定一个单位；传 null 表示清空。
func configure(unit: UnitState) -> void:
	if unit == null:
		_hp_ratio = 0.0
		_will_ratio = 0.0
		_hp_text = "-"
		_hp_parts = [{"id": "hp", "text": "-", "color": BattleStyleClass.VITALS_TEXT_COLOR}]
		_will_text = "-"
		_push_bars()
		queue_redraw()
		return
	var max_hp: int = unit.get_max_hp()
	_hp_ratio = 0.0 if max_hp <= 0 else clampf(float(unit.get_hp()) / float(max_hp), 0.0, 1.0)
	# WILL 满值每个角色不同（level1.WILL -> AttributeSet.WILL，可被 Hediff 改），必须读接口
	var max_will: float = unit.get_will_max()
	_will_ratio = 0.0 if max_will <= 0.0 else clampf(unit.get_will() / max_will, 0.0, 1.0)
	# HP 红色 + 护盾银灰（与棋盘血条数字同一来源）；破盾后只剩 HP。
	_hp_parts = HpTextLayoutClass.parts_for(unit)
	_hp_text = HpTextLayoutClass.text_from_parts(_hp_parts)
	_will_text = "%d/%d" % [int(round(unit.get_will())), int(round(max_will))]
	_push_bars()
	queue_redraw()


## 把比例/段数喂给三个 StatBarView（真正的绘制在它们自己的 shader 里）。
func _push_bars() -> void:
	if _hp_view != null:
		_hp_view.set_ratio(_hp_ratio)
	if _will_view != null:
		_will_view.set_ratio(_will_ratio)
	if _ammo_view != null:
		var show_ammo: bool = _ammo_cap > 0 and not _ammo_infinite
		_ammo_view.visible = show_ammo
		if show_ammo:
			_ammo_view.set_segments(_ammo_cap, _ammo)


func hp_ratio() -> float:
	return _hp_ratio


func will_ratio() -> float:
	return _will_ratio


func hp_text() -> String:
	return _hp_text


func hp_parts() -> Array[Dictionary]:
	return _hp_parts


func will_text() -> String:
	return _will_text


## 设置当前武器弹匣（weapon.ammo / definition.ammo_cap）。与 HP/WILL 同一行刷新。
func configure_ammo(ammo: int, cap: int, infinite: bool = false) -> void:
	_ammo = maxi(0, ammo)
	_ammo_cap = maxi(0, cap)
	_ammo_infinite = infinite
	_push_bars()
	queue_redraw()


func ammo() -> int:
	return _ammo


func ammo_cap() -> int:
	return _ammo_cap


## 只画右侧数值；条本身由三个 StatBarView 画（它们自管位置与 shader）。
func _draw() -> void:
	var bar_width: float = maxf(0.0, size.x - PADDING * 2.0 - TEXT_WIDTH)
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	# 2026-12-27 第 17 批：三条量表背后绘制晨雪玻璃窄底板（父节点先画，子节点 StatBarView 叠在其上）
	if _plate_texture != null:
		draw_texture_rect(_plate_texture, plate_rect_for(size), false)
	_draw_hp_value(font, PADDING + BAR_HEIGHT, PADDING + BAR_HEIGHT * 0.5, bar_width)
	_draw_value(font, PADDING + (BAR_HEIGHT + GAP) + BAR_HEIGHT,
		PADDING + BAR_HEIGHT + GAP + BAR_HEIGHT * 0.5, _will_text, bar_width)
	if _ammo_cap > 0 and not _ammo_infinite:
		_draw_value(font, PADDING + (BAR_HEIGHT + GAP) * 2.0 + AMMO_HEIGHT,
			PADDING + (BAR_HEIGHT + GAP) * 2.0 + AMMO_HEIGHT * 0.5,
			"%d/%d" % [_ammo, _ammo_cap], bar_width)


## HP 数值：红 HP + 银灰护盾并排（有盾才显示第二段），不改变条的宽度。
func _draw_hp_value(font: Font, text_left: float, center_y: float, bar_width: float) -> void:
	var baseline: float = center_y + (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	var x: float = PADDING + bar_width + 8.0
	for part: Dictionary in _hp_parts:
		var label: String = str(part.get("text", ""))
		var pos: Vector2 = Vector2(x, baseline)
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3,
			BattleStyleClass.VITALS_TEXT_OUTLINE)
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE,
			part.get("color", BattleStyleClass.VITALS_TEXT_COLOR))
		x += font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		x += HpTextLayoutClass.DEFAULT_GAP


## 数值外置在条右侧（用户 2026-11-21：条太细，条内白字看不清）。
func _draw_value(font: Font, text_left: float, center_y: float, label: String,
		bar_width: float) -> void:
	var size_px: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var baseline: float = center_y + (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	var pos: Vector2 = Vector2(PADDING + bar_width + 8.0, baseline)
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3,
		BattleStyleClass.VITALS_TEXT_OUTLINE)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, BattleStyleClass.VITALS_TEXT_COLOR)


## 面板尺寸变化时重排三条（HUD 会按分辨率改大小）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_bars()
