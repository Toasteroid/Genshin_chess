extends Control
## 主页氛围层：极慢的雪粒、淡星点与轻微闪烁。只负责表现，不持有游戏状态、不吃输入。
## 位置用归一化坐标保存，分辨率/宽高比变化时自动铺满；固定随机种子，每次打开主页观感一致。

const SNOW_COUNT: int = 34
const STAR_COUNT: int = 16
const SEED_VALUE: int = 20261224
const SNOW_COLOR: Color = Color(0.88, 0.96, 1.0, 1.0)
const STAR_COLOR: Color = Color(0.82, 0.94, 1.0, 1.0)

var _motes: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_motes()
	set_process(true)


func _build_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED_VALUE
	_motes.clear()
	for i: int in SNOW_COUNT:
		_motes.append({
			"kind": "snow",
			"u": rng.randf_range(0.02, 0.98),
			"v": rng.randf_range(0.0, 1.0),
			"vx": rng.randf_range(-0.004, 0.004),
			"vy": rng.randf_range(0.009, 0.022),
			"size": rng.randf_range(1.3, 3.2),
			"alpha": rng.randf_range(0.18, 0.42),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.45, 0.95),
			"sway": rng.randf_range(0.002, 0.007),
		})
	for i: int in STAR_COUNT:
		_motes.append({
			"kind": "star",
			"u": rng.randf_range(0.03, 0.97),
			"v": rng.randf_range(0.03, 0.92),
			"vx": rng.randf_range(-0.002, 0.002),
			"vy": rng.randf_range(0.002, 0.006),
			"size": rng.randf_range(2.4, 5.2),
			"alpha": rng.randf_range(0.22, 0.5),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.4, 0.9),
			"sway": rng.randf_range(0.004, 0.012),
		})


func _process(delta: float) -> void:
	_time += delta
	for mote: Dictionary in _motes:
		var u: float = float(mote["u"]) + (float(mote["vx"]) + sin(_time * float(mote["speed"]) + float(mote["phase"])) * float(mote["sway"])) * delta
		if u < -0.02:
			u += 1.04
		elif u > 1.02:
			u -= 1.04
		mote["u"] = u
		var v: float = float(mote["v"]) + float(mote["vy"]) * delta
		if v > 1.03:
			v -= 1.06
		mote["v"] = v
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	for mote: Dictionary in _motes:
		var center: Vector2 = Vector2(float(mote["u"]) * size.x, float(mote["v"]) * size.y)
		var twinkle: float = 0.65 + 0.35 * sin(_time * float(mote["speed"]) * 1.7 + float(mote["phase"]))
		var alpha: float = float(mote["alpha"]) * twinkle
		if str(mote["kind"]) == "star":
			_draw_star4(center, float(mote["size"]), Color(STAR_COLOR.r, STAR_COLOR.g, STAR_COLOR.b, alpha))
		else:
			_draw_snow(center, float(mote["size"]), Color(SNOW_COLOR.r, SNOW_COLOR.g, SNOW_COLOR.b, alpha * 0.9))


## 四芒星：竖向长、横向略短；用两个凸菱形叠出，避免凹多边形三角化的歧义。
func _draw_star4(center: Vector2, arm: float, color: Color) -> void:
	var long_arm: float = arm
	var short_arm: float = arm * 0.34
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -long_arm),
		center + Vector2(short_arm, 0.0),
		center + Vector2(0.0, long_arm),
		center + Vector2(-short_arm, 0.0),
	]), color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-long_arm * 0.78, 0.0),
		center + Vector2(0.0, -short_arm),
		center + Vector2(long_arm * 0.78, 0.0),
		center + Vector2(0.0, short_arm),
	]), color)
	draw_circle(center, maxf(0.6, arm * 0.20), Color(1.0, 1.0, 1.0, color.a * 0.9))


## 小雪粒：极细的六向霜芒，而不是实心圆点，远看是发亮的雪尘。
func _draw_snow(center: Vector2, arm: float, color: Color) -> void:
	var inner: float = maxf(0.6, arm * 0.32)
	for index: int in 3:
		var direction: Vector2 = Vector2.from_angle(float(index) * PI / 3.0)
		draw_line(center - direction * arm, center + direction * arm, color, 1.0, true)
	draw_circle(center, inner, Color(color.r, color.g, color.b, color.a))
