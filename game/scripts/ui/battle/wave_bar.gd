class_name BattleWaveBar
extends Control
## 表现层：波次 HUD（P0-3 尾巴）。
## 只显示「第 N / M 波 · 本波剩几个 · 全场剩几个」——数字由 BattleScene 从 WaveDirector/WaveSpawner 推入，
## 本组件不读状态、不算规则、不 await（A-39 / §8.1：表现层只被调用）。

const BAR_SIZE: Vector2 = Vector2(252.0, 60.0)
const PAD: float = 10.0
const TITLE_SIZE: int = 18
const SUB_SIZE: int = 12
## 颜色统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
var _font: Font = ThemeDB.fallback_font

var current_wave: int = 0
var total_waves: int = 0
var in_wave: int = 0
var total_alive: int = 0


func _ready() -> void:
	size = BAR_SIZE
	custom_minimum_size = BAR_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	draw_rect(Rect2(Vector2.ZERO, size), BattleStyleClass.WAVE_BG_COLOR, true)
	draw_rect(Rect2(Vector2.ZERO, size), BattleStyleClass.WAVE_BORDER_COLOR, false, 1.5)
	var title: String = text()
	var sub: String = sub_text()
	draw_string(_font, Vector2(PAD, PAD + TITLE_SIZE), title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE,
		BattleStyleClass.WAVE_TITLE_COLOR)
	draw_string(_font, Vector2(PAD, PAD + TITLE_SIZE + 4.0 + SUB_SIZE), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, SUB_SIZE,
		BattleStyleClass.WAVE_SUB_COLOR)
