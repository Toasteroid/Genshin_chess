class_name BattleWaveBar
extends Control
## 表现层：波次 HUD（P0-3 尾巴）。
## 只显示「第 N / M 波 · 本波剩几个 · 全场剩几个」——数字由 BattleScene 从 WaveDirector/WaveSpawner 推入，
## 本组件不读状态、不算规则、不 await（A-39 / §8.1：表现层只被调用）。

## 2026-12-27 目标轮 6：用户反馈「波次条等比例拉大，文字离四周远一些」——1.5×（378×90），生成花边框/遮罩同步放大，文字安全区按新 mask 重新排。
const BAR_SIZE: Vector2 = Vector2(378.0, 90.0)
## 2026-12-27 目标轮 5：生成花边框内沿安全区（mask SDF≥5 约 x18..233 / y16..44），文字由旧 PAD=10 收进安全区，避免压花边。
const PAD_X: float = 46.0
const TITLE_BASELINE: float = 41.0
const SUB_BASELINE: float = 59.0
const TITLE_SIZE: int = 18
const SUB_SIZE: int = 12
## 颜色统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
var _font: Font = ThemeDB.fallback_font
## 预热持有：避免 _draw 首次 load 贴图时渲染占位白块（与 TurnBanner 翼饰同口径）。
var _plate_texture: Texture2D = null
var _glass_backdrop: ColorRect = null

var current_wave: int = 0
var total_waves: int = 0
var in_wave: int = 0
var total_alive: int = 0


func _ready() -> void:
	size = BAR_SIZE
	custom_minimum_size = BAR_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_texture = BattleStyleClass.wave_bar_texture()
	if _plate_texture != null and _glass_backdrop == null:
		var gt: Array = BattleStyleClass.dynamic_glass_textures("panel.wave_bar")
		_glass_backdrop = BattleGlassClass.attach(self, gt[0] as Texture2D, gt[1] as Texture2D, "hud", BattleStyleClass.dynamic_glass_overrides("panel.wave_bar", "hud"))
	queue_redraw()


## 推入数据。返回是否发生变化（不变就不重绘，避免每帧画字）。
func set_info(p_current: int, p_total: int, p_in_wave: int, p_total_alive: int) -> bool:
	if p_current == current_wave and p_total == total_waves and p_in_wave == in_wave and p_total_alive == total_alive:
		return false
	current_wave = p_current
	total_waves = p_total
	in_wave = p_in_wave
	total_alive = p_total_alive
	visible = total_waves > 0
	queue_redraw()
	return true


func text() -> String:
	if total_waves <= 0:
		return ""
	return "第 %d 波，共 %d 波" % [current_wave, total_waves]


func sub_text() -> String:
	if total_waves <= 0:
		return ""
	return "本波 %d 人，全场 %d 人" % [in_wave, total_alive]


func lines() -> Array[String]:
	return [text(), sub_text()]


func _draw() -> void:
	if total_waves <= 0:
		return
	# 2026-12-27 深色三线迁移：优先生成整图底板（panel.wave_bar，按线取图），缺图回退切角纯色底。
	var plate: Texture2D = _plate_texture if _plate_texture != null else BattleStyleClass.wave_bar_texture()
	if plate != null:
		draw_texture_rect(plate, Rect2(Vector2.ZERO, size), false)
	var cut: float = minf(BattleStyleClass.WAVE_CUT, size.y * 0.42)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(size.x - cut, 0.0), Vector2(size.x, cut),
		Vector2(size.x, size.y), Vector2(0.0, size.y),
	])
	if plate == null:
		draw_colored_polygon(pts, BattleStyleClass.WAVE_BG_COLOR)
		var outline: PackedVector2Array = PackedVector2Array(pts)
		outline.append(pts[0])
		draw_polyline(outline, BattleStyleClass.WAVE_BORDER_COLOR, 1.5, true)
	var title: String = text()
	var sub: String = sub_text()
	draw_string(_font, Vector2(PAD_X, TITLE_BASELINE), title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE,
		BattleStyleClass.WAVE_TITLE_COLOR)
	draw_string(_font, Vector2(PAD_X, SUB_BASELINE), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, SUB_SIZE,
		BattleStyleClass.WAVE_SUB_COLOR)
