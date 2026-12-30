extends Control
## vol4 MV 开场段（0.00.000~0.16.652）：深红/血锈背景 + 16 个黑色剪影在【左 / 中左 / 中右 / 右】四条轨道上
## 依次「从远处黑点淡入 → 站定 → 沿轨道走向镜头（透视放大、先慢后快）」。
## 用户 2026-12-27 口径：不是增加密度，而是 2 列变 4 条轨道（同屏约 4 人），每条轨道上的人物一个接一个走来。
## 方法见 doc/关卡说明/第一次军事演习-下/MV镜头与转场方法调研.md（透视 1/d、地平线/消失点、大气透视、剪影逆光）。

const T: float = 16.652
const FADE_IN: float = 0.45
const STAND_HOLD: float = 0.55
const WALK_TIME: float = 4.0
const LIFETIME: float = FADE_IN + STAND_HOLD + WALK_TIME
const SIL_DIR: String = "res://tools/vol4_mv/silhouettes/"

## 四条轨道（左、中左、中右、右）：人物沿轨道直线走向镜头（x 固定 = 轨道列，脚底从地平线滑向画面下沿）
const TRACKS_X: Array[float] = [320.0, 740.0, 1180.0, 1600.0]
## 用户 2026-12-27 复核：总数 48（每条轨道 12 人）；素材不够可重复用敌人的剪影。
## 每条轨道是一支行军队列：同一轨道约每 1.0s（音乐时间）启动下一个人，前面的人还在走近 → 整条轨道连绵不断撞镜头。
## 全部时间轴（登场间隔/淡入/站定/走位/淡出）都按「音乐时间」M(t) 计：前半段原速，后半段线性加速到 1.30×。
const ROUNDS: int = 12
const TRACK_PERIOD: float = 1.0
const TRACK_STAGGER: float = 0.25    ## 同一轮里 4 条轨道（左→中左→中右→右）依次启动
const SPEED_RAMP: float = 0.30       ## 后半段速度提升量：1.0 → 1.30（130%）

## 摄影机模型（固定机位；d = 相机到人物的距离）
const D_FAR: float = 20.0          ## 远处：身高 = H_NEAR/20 ≈ 57px（画面里一个小黑点）
const D_NEAR: float = 1.15         ## 近处：身高 ≈ 1000px，脚底到画面下沿附近
const H_NEAR: float = 1150.0       ## d=1 时人物在画面里的像素身高
const HORIZON_Y: float = 470.0     ## 地平线 / 消失点 y
const FEET_NEAR_Y: float = 1180.0  ## 走近时脚底 y

## 各轨道的 4 个剪影（共 16 个 = 4 条轨道 × 4 人），按「左→中左→中右→右」逐轮依次登场。
## 左/中左 = 妖精村 / A5 特勤队 NPC；中右/右 = 愚人众敌军（透明立绘做的黑色剪影，原图保留）。
## 每条轨道 12 人（共 48）；可用剪影 39 张，不足处按用户口径重复（左/中左不够时重复风妖精/NPC，中右/右重复愚人众）。
const TRACK_NAMES: Array = [
	["npc_alyosha", "npc_anisya", "npc_jeremia", "npc_maxim", "npc_prasatige", "npc_semion", "npc_visage", "npc_yevgeniya", "vodyanitsa-support", "vesna-strike", "odette", "sandrone-strike"],
	["windfae_priest", "windfae_engineer", "windfae_spearman", "windfae_guerrilla", "windfae_artillery", "windfae_shieldman", "windfae_teleporter", "windfae_self_destructor", "windfae_priest", "windfae_spearman", "npc_alyosha", "npc_jeremia"],
	["fatui_7thguard_captain", "fatui_7thguard_arsonist", "fatui_blizzard_artillery", "fatui_commander", "fatui_commissar", "fatui_ghost", "fatui_guerrilla", "fatui_holyfool", "fatui_houndtrainer", "fatui_ironcurtain", "fatui_landcruiser_mini", "fatui_line_infantry"],
	["fatui_meteorology", "fatui_mutant", "fatui_psychics", "fatui_towerguard", "fatui_biochemicals", "fatui_windcavalry", "fatui_line_infantry", "fatui_guerrilla", "fatui_ghost", "fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_commander"],
]
## 大气透视：远处偏暗红、低对比（融入血色背景）；近处纯黑
const COLOR_FAR: Color = Color(0.17, 0.032, 0.038, 1.0)
const COLOR_NEAR: Color = Color(0.012, 0.009, 0.013, 1.0)

var _bg_mat: ShaderMaterial = null
var _items: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(1920.0, 1080.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: ColorRect = ColorRect.new()
	bg.position = Vector2.ZERO
	bg.size = Vector2(1920.0, 1080.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = load("res://tools/vol4_mv/opening_bg.gdshader") as Shader
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = shader
	bg.material = _bg_mat
	add_child(bg)
	_build_items()
	set_time(0.0)


func _music_time(t: float) -> float:
	# 「音乐时间」M(t)：前半段 = 真实时间；后半段速度从 1.0 线性升到 1.30（积分后 M 为二次曲线）。
	# 登场间隔与每个人的淡入/站定/走位/淡出时长都按 M 计 → 后半段放大更快、撞向镜头消失也更快。
	var half: float = T * 0.5
	if t <= half:
		return t
	var tau: float = t - half
	var slope: float = SPEED_RAMP / half
	return half + tau + 0.5 * slope * tau * tau


func _build_items() -> void:
	for r: int in ROUNDS:
		for track: int in TRACK_NAMES.size():
			var names: Array = TRACK_NAMES[track] as Array
			if r >= names.size():
				continue
			var start_time: float = float(r) * TRACK_PERIOD + float(track) * TRACK_STAGGER
			_add_item(str(names[r]), r * TRACK_NAMES.size() + track, track, start_time, r)


func _add_item(name_id: String, order: int, track: int, start_time: float, round_index: int) -> void:
	var path: String = SIL_DIR + name_id + ".png"
	if not ResourceLoader.exists(path):
		push_warning("[MV] 缺少剪影：%s" % path)
		return
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	add_child(rect)
	var aspect: float = float(texture.get_width()) / maxf(1.0, float(texture.get_height()))
	var track_x: float = TRACKS_X[track]
	# 同一轨道上相邻两轮略微错开（避免完全重叠成同一剪影）
	var jitter: float = float((round_index * 37 + track * 11) % 5 - 2) * 9.0
	_items.append({"rect": rect, "track": track, "order": order, "start": start_time,
		"x": track_x + jitter, "aspect": aspect, "phase": float(order) * 0.37})


func _nearness(d: float) -> float:
	# 透视近度：0 = 远处地平线/消失点，1 = 镜头前；由 1/d 的差比给出
	var inv_far: float = 1.0 / D_FAR
	var inv_near: float = 1.0 / D_NEAR
	return clampf((1.0 / d - inv_far) / (inv_near - inv_far), 0.0, 1.0)


func set_time(t: float) -> void:
	_time = t
	if _bg_mat != null:
		_bg_mat.set_shader_parameter("clock", t)
	var music_t: float = _music_time(t)
	for item: Dictionary in _items:
		var rect: TextureRect = item["rect"] as TextureRect
		var local: float = music_t - float(item["start"])
		if local < 0.0 or local >= LIFETIME:
			rect.visible = false
			continue
		rect.visible = true
		var d: float = D_FAR
		var alpha: float = 1.0
		var breathe: float = 1.0
		var walk_bob: float = 0.0
		var pn: float = 0.0
		if local < FADE_IN:
			# ① 淡入：在轨道尽头的地平线上显形（一个很小的暗红黑影/黑点）
			alpha = smoothstep(0.0, 1.0, local / FADE_IN)
		elif local < FADE_IN + STAND_HOLD:
			# ② 站定：仍在远处，轻微呼吸
			var s: float = local - FADE_IN
			breathe = 1.0 + 0.008 * sin(s * 2.0 * PI / 1.1 + float(item["phase"]))
		else:
			# ③ 走向镜头：距离按指数衰减（对数尺度匀速逼近观感；u^1.15 由慢到快）
			var u: float = clampf((local - FADE_IN - STAND_HOLD) / WALK_TIME, 0.0, 1.0)
			d = D_FAR * pow(D_NEAR / D_FAR, pow(u, 1.15))
			pn = _nearness(d)
			walk_bob = absf(sin((local - FADE_IN - STAND_HOLD) * 9.0 + float(item["phase"]))) * 5.0 * pn
			if u > 0.85:
				alpha = 1.0 - smoothstep(0.0, 1.0, (u - 0.85) / 0.15)
		var height: float = (H_NEAR / maxf(d, 0.1)) * breathe
		var width: float = height * float(item["aspect"])
		var feet_y: float = lerpf(HORIZON_Y, FEET_NEAR_Y, pn) + walk_bob
		rect.size = Vector2(width, height)
		rect.position = Vector2(float(item["x"]) - width * 0.5, feet_y - height)
		# 大气透视：远处偏暗红低对比 → 走近纯黑
		var shade: float = smoothstep(0.0, 0.55, pn)
		var col: Color = COLOR_FAR.lerp(COLOR_NEAR, shade)
		rect.modulate = Color(col.r, col.g, col.b, alpha)
		rect.z_index = int((D_FAR + 2.0 - d) * 30.0)
