class_name MvEndingOverlay
extends Control
## 结尾报幕层（Welcome to / Snezhnaya、Lunar-Flare Studios / Presents）：
## 不压进 MV 视频（视频结尾段已是纯黑），由运行时按剧本 video 动作的 ending 数据叠在黑场上。
## 数据：{start, fade_in, fade_out, cards:[{texture, in, out}]}（秒，MV 绝对时间；in/out 为卡片开始淡入/开始淡出的时刻）。
## 卡片是 1920×1080 透明底烘焙图（白金色大理石纹路填充字，见 tools/vol4_mv/bake_ending_cards.py）。
## 只负责表现：start 之前不画任何东西（不挡视频）；start 之后先用纯黑盖住视频（视频结尾段本应黑场），再按 alpha 叠卡片。

var _cards: Array = []
var _textures: Array[Texture2D] = []
var _alphas: Array[float] = []
var _start: float = 0.0
var _fade_in: float = 0.9
var _fade_out: float = 0.7
var _active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(ending: Dictionary) -> void:
	_ready()
	_start = float(ending.get("start", 0.0))
	_fade_in = maxf(0.01, float(ending.get("fade_in", 0.9)))
	_fade_out = maxf(0.01, float(ending.get("fade_out", 0.7)))
	_cards.clear()
	_textures.clear()
	_alphas.clear()
	var raw_cards: Variant = ending.get("cards", [])
	if raw_cards is Array:
		for raw: Variant in (raw_cards as Array):
			if not (raw is Dictionary):
				continue
			var card: Dictionary = raw as Dictionary
			var path: String = str(card.get("texture", ""))
			var texture: Texture2D = null
			if not path.is_empty() and ResourceLoader.exists(path):
				texture = load(path) as Texture2D
			if texture == null:
				push_error("MvEndingOverlay: 结尾字幕卡缺失或无法加载：%s" % path)
				continue
			_cards.append({"in": float(card.get("in", 0.0)), "out": float(card.get("out", 0.0))})
			_textures.append(texture)
			_alphas.append(0.0)
	_active = false
	queue_redraw()


func card_count() -> int:
	return _cards.size()


func is_active() -> bool:
	return _active


func card_alpha(index: int) -> float:
	if index < 0 or index >= _alphas.size():
		return 0.0
	return _alphas[index]


## 某时刻 t（MV 绝对秒）的报幕状态（纯计算，测试可直接调用）。
func state_at(t: float) -> Dictionary:
	var alphas: Array[float] = []
	for i: int in _cards.size():
		var card: Dictionary = _cards[i] as Dictionary
		alphas.append(_alpha_for(t, float(card["in"]), float(card["out"])))
	return {"active": t >= _start and not _cards.is_empty(), "alphas": alphas}


func _alpha_for(t: float, t_in: float, t_out: float) -> float:
	if t <= t_in or t >= t_out:
		return 0.0
	var a_in: float = clampf((t - t_in) / _fade_in, 0.0, 1.0)
	var a_out: float = clampf((t_out - t) / _fade_out, 0.0, 1.0)
	return minf(a_in, a_out)


func update_time(t: float) -> void:
	var state: Dictionary = state_at(t)
	var was_active: bool = _active
	_active = bool(state["active"])
	var changed: bool = was_active != _active
	var alphas: Array = state["alphas"] as Array
	for i: int in mini(alphas.size(), _alphas.size()):
		var a: float = float(alphas[i])
		if absf(a - _alphas[i]) > 0.0005:
			_alphas[i] = a
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.0, 0.0, 0.0, 1.0), true)
	for i: int in _cards.size():
		var a: float = _alphas[i]
		if a <= 0.001:
			continue
		draw_texture_rect(_textures[i], rect, false, Color(1.0, 1.0, 1.0, a))
