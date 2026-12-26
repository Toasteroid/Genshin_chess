class_name BattleTurnBanner
extends Control
## 表现层：回合/阶段横幅（UI-14）。
##
## 消费 `ROUND_START` / `TURN_START`，在屏幕上方中央弹一条横幅后淡出：
##   · 大回合开始：`第 N 大回合`
##   · 单位回合开始：`我方 · Linnea 的回合` / `敌方 · Vesna 的回合`
##
## 纪律：**不 await、不阻塞推进**（A-05）。横幅自己用 `tick(delta)` 走时间轴，
## 场景每帧调一次；测试也能手动推进，不依赖真实帧。
##
## 只读：文本由场景推过来，本类不读战斗状态、不改任何东西。

const FADE_IN: float = 0.18
const HOLD: float = 1.05
const FADE_OUT: float = 0.45
const BAND_HEIGHT: float = 54.0
const BAND_WIDTH_RATIO: float = 0.52
const FONT_SIZE_ROUND: int = 30
const FONT_SIZE_TURN: int = 24
## 胜负横幅比回合横幅更醒目，而且**常驻不淡出**（用户 2026-11-22：全倒地后界面看不到结果）
const FONT_SIZE_RESULT: int = 44
const RESULT_BAND_HEIGHT: float = 84.0
## 颜色（底/线/字色/胜负色）统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _text: String = ""
var _font_size: int = FONT_SIZE_TURN
var _age: float = 0.0
var _active: bool = false
## 是否是大回合横幅（决定字号与是否带第二条细线）
var _is_round: bool = false
## 胜负横幅：true 时**永不淡出**，直到 hide_result() / 新横幅覆盖
var _persist: bool = false
## 当前是不是「胜负横幅」（决定画多大、用什么颜色）
var _result_band: bool = false
var _result_color: Color = BattleStyleClass.BANNER_RESULT_VICTORY
## 预热并持有引用：_draw 内首次 load 会画成纯色占位块（2026-12-27 第 12 批实拍教训）
var _wing_texture: Texture2D = null


func _ready() -> void:
	# 首帧绘制前预热并**持有引用**横幅翼饰贴图：_draw 内首次 load 会以纯色占位块绘制一次且不自动重绘
	_wing_texture = BattleStyleClass.turn_banner_wing()


## 大回合开始。
func show_round(round_number: int) -> void:
	_show("第 %d 大回合" % round_number, FONT_SIZE_ROUND, true)


## 某个单位的回合开始。`side` 用 UnitState.Side。
func show_turn(unit_name: String, side: int) -> void:
	var side_text: String = "我方" if side == UnitState.Side.PLAYER else "敌方"
	_show("%s：%s 的回合" % [side_text, unit_name], FONT_SIZE_TURN, false)


## 战斗结束：常驻显示结果，不淡出（玩家必须看得见 victory / defeat）。
func show_result(over_text: String) -> void:
	var victory: bool = over_text == "victory"
	_persist = true
	_result_band = true
	if over_text == "rescue":
		# 救援关由结算页交代成绩，横幅只报「营救结束」—— 绝不许把救满的人打成"失败"
		_result_color = BattleStyleClass.BANNER_RESULT_VICTORY
		_show("营救结束", FONT_SIZE_RESULT, true)
		return
	_result_color = BattleStyleClass.BANNER_RESULT_VICTORY if victory else BattleStyleClass.BANNER_RESULT_DEFEAT
	_show("胜利" if victory else "失败", FONT_SIZE_RESULT, true)


## 收起胜负横幅（下一场战斗 / 测试复位用）。
func hide_result() -> void:
	_persist = false
	_result_band = false
	_active = false
	_text = ""
	modulate.a = 0.0
	queue_redraw()


func _show(text: String, font_size: int, is_round: bool) -> void:
	_text = text
	_font_size = font_size
	_is_round = is_round
	_age = 0.0
	_active = true
	if not _persist:
		_result_band = false
	# 立刻把透明度设到「淡入起点」，否则新横幅会先闪一下上一帧的 alpha
	modulate.a = _alpha_at(0.0)
	queue_redraw()


## 推进一帧。返回 true 表示横幅已结束（可以认为不可见）。
func tick(delta: float) -> bool:
	if not _active:
		return true
	if _persist:
		# 胜负横幅：走过去就常亮，不算「结束」
		_age += delta
		modulate.a = _alpha_at(_age)
		queue_redraw()
		return false
	_age += delta
	if _age >= FADE_IN + HOLD + FADE_OUT:
		_active = false
		_text = ""
		modulate.a = 0.0
		queue_redraw()
		return true
	modulate.a = _alpha_at(_age)
	queue_redraw()
	return false


func _process(delta: float) -> void:
	tick(delta)


func text() -> String:
	return _text


func is_showing() -> bool:
	return _active


func alpha() -> float:
	return modulate.a


## 时间轴：淡入 -> 停留 -> 淡出。
func _alpha_at(age: float) -> float:
	if age <= FADE_IN:
		return clampf(age / FADE_IN, 0.0, 1.0)
	if _persist:
		return 1.0   # 胜负横幅：淡入后常亮，永不淡出（用户 2026-11-22）
	if age <= FADE_IN + HOLD:
		return 1.0
	var fade_age: float = age - FADE_IN - HOLD
	return clampf(1.0 - fade_age / FADE_OUT, 0.0, 1.0)


func _draw() -> void:
	if not _active or _text.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var band_width: float = maxf(220.0, size.x * BAND_WIDTH_RATIO)
	var band_height: float = RESULT_BAND_HEIGHT if _result_band else BAND_HEIGHT
	var band_y: float = size.y * (0.34 if _result_band else 0.16)
	var band: Rect2 = Rect2((size.x - band_width) * 0.5, band_y, band_width, band_height)
	var edge: Color = BattleStyleClass.BANNER_EDGE_COLOR if _is_round else BattleStyleClass.BANNER_EDGE_DIM_COLOR
	if _result_band:
		edge = _result_color
	# 2026-12-27 第 12 批：晨雪玻璃右上切角横幅（与 HUD 次级面板同语言）+ 两端霜枝星轨饰（缺图回退纯玻璃条）
	var band_style: StyleBox = BattleStyleClass.chamfer_style(
		BattleStyleClass.BANNER_BAND_COLOR, edge, BattleStyleClass.BANNER_CUT,
		0.0, 0.0, BattleStyleClass.BANNER_BORDER_WIDTH)
	draw_style_box(band_style, band)
	var measure: Vector2 = font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size)
	var wing: Texture2D = _wing_texture if _wing_texture != null else BattleStyleClass.turn_banner_wing()
	if wing != null:
		var wing_h: float = band_height - 10.0
		var aspect: float = float(wing.get_width()) / maxf(1.0, float(wing.get_height()))
		var wing_w: float = wing_h * aspect
		if band_width >= wing_w * 2.0 + measure.x + 36.0:
			var wing_tint: Color = edge
			wing_tint.a = BattleStyleClass.BANNER_WING_TINT_ALPHA
			draw_texture_rect(wing, Rect2(band.position.x + 6.0, band.position.y + 5.0, wing_w, wing_h), false, wing_tint)
			draw_set_transform(Vector2(band.end.x - 6.0, band.position.y + 5.0), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(wing, Rect2(0.0, 0.0, wing_w, wing_h), false, wing_tint)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var origin: Vector2 = Vector2(
		band.position.x + (band.size.x - measure.x) * 0.5,
		band.position.y + band.size.y * 0.5 + _font_size * 0.36)
	var text_color: Color = _result_color if _result_band else BattleStyleClass.BANNER_TEXT_COLOR
	draw_string(font, origin, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, text_color)
