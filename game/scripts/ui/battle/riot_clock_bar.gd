class_name RiotClockBar
extends Control
## 第六章「作乱」专属顶部计量槽（位于原 BOSS 血条位置：BattleHUD 顶栏居中，不随相机移动）。
## 唯一数据面 = data/ui/riot_clock_style.json；外框整图由 game_material 生成（参考 Vesna_Alter 血条风格，紫金配色 + 时钟/刻度）。
## 刻度状态**不另存计数器**：剩余大回合 = clear_rule.rounds - (round_number - 1)，与 LevelClearRule.RIOT 的回合耗尽判定同源。
## 渲染复用 BossBarFrameView（整图外框 + 蒙版内芯填充，不拉伸）；只做显示，不持有逻辑状态。

const ConfigLoaderClass = preload("res://scripts/shared/config_loader.gd")
const STYLE_PATH: String = "res://data/ui/riot_clock_style.json"
const BAR_WIDTH: float = 900.0

var session: BattleSession = null
var style: Dictionary = {}
var frame_view: BossBarFrameView = null
## 槽下方数字刻度 X/12（唯一刻度展示，生图不画刻度）
var tick_label: Label = null
## 槽下方第二行：已砸价值 分数/目标分
var score_label: Label = null
var errors: Array[String] = []
var _last_remaining: int = -1
var _last_score: int = -1
var _last_frac: float = -1.0


## 场景装配期（HUD setup）调用；非作乱关或 session 为空 → 隐藏（不报错）。
func setup(p_session: BattleSession) -> void:
	session = p_session
	if session == null or session.clear_rule == null or session.clear_rule.type != LevelClearRule.RIOT:
		visible = false
		return
	if not _load_style():
		visible = false
		return
	_ensure_view()
	visible = true
	_last_remaining = -1
	_last_score = -1
	_last_frac = -1.0
	refresh()


func _load_style() -> bool:
	errors.clear()
	style = {}
	var data: Dictionary = ConfigLoaderClass.read_json(STYLE_PATH)
	if data.is_empty():
		errors.append("计量槽样式缺失/损坏：" + STYLE_PATH)
		push_error("RiotClockBar: " + errors[errors.size() - 1])
		return false
	if int(data.get("schema_version", 0)) != 1:
		errors.append("计量槽样式 schema_version 不是 1")
	var raw: Variant = data.get("style", null)
	if not (raw is Dictionary):
		errors.append("计量槽样式缺 style 对象")
		push_error("RiotClockBar: " + errors[errors.size() - 1])
		return false
	style = (raw as Dictionary).duplicate(true)
	for field: String in ["frame_texture_key", "window_mask_path", "frame_width", "reference_width",
			"bar_rect", "hp_fill", "shield_fill", "lost_fill"]:
		if not style.has(field):
			errors.append("计量槽样式缺字段：" + field)
			push_error("RiotClockBar: 计量槽样式缺字段 %s" % field)
	if not errors.is_empty():
		return false
	return true


func _ensure_view() -> void:
	if frame_view == null or not is_instance_valid(frame_view):
		frame_view = BossBarFrameView.new()
		frame_view.name = "RiotClockFrame"
		add_child(frame_view)
		frame_view.position = Vector2.ZERO
		frame_view.configure(style, float(style.get("frame_width", BAR_WIDTH)))
	var width: float = float(style.get("frame_width", BAR_WIDTH))
	if tick_label == null or not is_instance_valid(tick_label):
		tick_label = Label.new()
		tick_label.name = "RiotClockTicks"
		tick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tick_color: String = str(style.get("tick_color", "#F0D58C"))
		if Color.html_is_valid(tick_color):
			tick_label.add_theme_color_override("font_color", Color.html(tick_color))
		tick_label.add_theme_font_size_override("font_size", int(style.get("tick_font_size", 34)))
		add_child(tick_label)
	if score_label == null or not is_instance_valid(score_label):
		score_label = Label.new()
		score_label.name = "RiotClockScore"
		score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var score_color: String = str(style.get("score_color", style.get("text_color", "#E8C56A")))
		if Color.html_is_valid(score_color):
			score_label.add_theme_color_override("font_color", Color.html(score_color))
		score_label.add_theme_font_size_override("font_size", int(style.get("score_font_size", style.get("font_size", 20))))
		add_child(score_label)
	var frame_height: float = frame_view.frame_height() if frame_view != null else 171.43
	tick_label.position = Vector2(0.0, frame_height - 2.0)
	tick_label.size = Vector2(width, 40.0)
	score_label.position = Vector2(0.0, frame_height + 38.0)
	score_label.size = Vector2(width, 26.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(width, frame_height + 68.0)
	size = custom_minimum_size


func _process(_delta: float) -> void:
	if visible:
		refresh()


## 当前剩余刻度（大回合数）：与 clear_rule 的 round > rounds 判定同源。
func remaining_ticks() -> int:
	if session == null or session.clear_rule == null or session.clear_rule.type != LevelClearRule.RIOT:
		return 0
	return clampi(session.clear_rule.rounds - maxi(0, session.round_number() - 1), 0, session.clear_rule.rounds)


func fill_fraction() -> float:
	if session == null or session.clear_rule == null or session.clear_rule.rounds <= 0:
		return 0.0
	return float(remaining_ticks()) / float(session.clear_rule.rounds)


func refresh() -> void:
	if not visible or session == null or session.clear_rule == null or session.clear_rule.type != LevelClearRule.RIOT:
		return
	var remaining: int = remaining_ticks()
	var frac: float = fill_fraction()
	var score: int = session.score()
	if frame_view != null and (remaining != _last_remaining or not is_equal_approx(frac, _last_frac)):
		frame_view.set_progress(frac, 0.0)
	if remaining != _last_remaining or score != _last_score:
		_last_remaining = remaining
		_last_frac = frac
		_last_score = score
		if tick_label != null:
			tick_label.text = "%d/%d" % [remaining, session.clear_rule.rounds]
		if score_label != null:
			score_label.text = "已砸价值 %d / %d" % [score, session.clear_rule.target_score]


## 当前槽下方数字刻度文本（测试/展示读取，如 "12/12"）。
func tick_text() -> String:
	return tick_label.text if tick_label != null else ""


func score_text() -> String:
	return score_label.text if score_label != null else ""
