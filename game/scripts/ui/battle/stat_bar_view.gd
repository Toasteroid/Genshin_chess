class_name StatBarView
extends Control
## 表现层：头像旁的「量表条」（HP / WILL / 弹匣共用）。
##
## 和单位头顶血条同一套外观：HPBar 贴图当框 + shaders/hp_bar.gdshader
## （银色金属框 + A-B-A 低对比条纹 + 极慢滚动 + 浮雕/投影），
## 只是调色板换成每条自己的颜色，弹匣额外走「分段填充」。
##
## 只读外部给的比例/段数，不改任何游戏状态。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const SHADER_PATH: String = "res://shaders/hp_bar.gdshader"

static var _shader: Shader = null

var _shadow: TextureRect = null
var _body: TextureRect = null
var _mat: ShaderMaterial = null
var _ratio: float = 1.0
var _segments: int = 1
var _filled: int = 0
var _frame_px: float = 2.2
var _flow: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate: Texture2D = BattleStyleClass.hp_bar_plate()
	_shadow = TextureRect.new()
	_shadow.texture = plate
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.modulate = Color(0.0, 0.0, 0.0, 0.38)
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shadow)
	_body = TextureRect.new()
	_body.texture = plate
	_body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_body.stretch_mode = TextureRect.STRETCH_SCALE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("mask_tex", plate)
	_body.material = _mat
	add_child(_body)
	_push_uniforms()
	_layout()


## 外观：两条对比色（A/B）+ 边框厚度。必须在 _ready 之后调用（或重复调用也安全）。
func setup(palette_a: Color, palette_b: Color, frame_px: float = 2.2) -> void:
	_frame_px = frame_px
	if _mat == null:
		return
	_mat.set_shader_parameter("use_palette", 1.0)
	_mat.set_shader_parameter("palA", Vector3(palette_a.r, palette_a.g, palette_a.b))
	_mat.set_shader_parameter("palB", Vector3(palette_b.r, palette_b.g, palette_b.b))
	_mat.set_shader_parameter("frame_px", frame_px)
	_push_uniforms()


## 连续条：0..1 的比例（HP / WILL）。
func set_ratio(ratio: float) -> void:
	_ratio = clampf(ratio, 0.0, 1.0)
	_segments = 1
	_push_uniforms()


## 分段条：cap 段里已装 filled 段（弹匣）。
func set_segments(cap: int, filled: int) -> void:
	_segments = maxi(1, cap)
	_filled = clampi(filled, 0, _segments)
	_push_uniforms()


func ratio() -> float:
	return _ratio


func segments() -> int:
	return _segments


func filled_segments() -> int:
	return _filled


func _push_uniforms() -> void:
	if _mat == null:
		return
	var size_px: Vector2 = Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))
	_mat.set_shader_parameter("bar_px", size_px)
	_mat.set_shader_parameter("frame_px", _frame_px)
	_mat.set_shader_parameter("segments", float(_segments))
	_mat.set_shader_parameter("seg_filled", float(_filled))
	if _segments <= 1:
		_mat.set_shader_parameter("hp_frac", _ratio)
		_mat.set_shader_parameter("shield_frac", 0.0)
	else:
		# 分段模式：整条宽度都参与分段，填充与否由 seg_filled 决定
		_mat.set_shader_parameter("hp_frac", 1.0)
		_mat.set_shader_parameter("shield_frac", 0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
		_push_uniforms()


func _layout() -> void:
	if _body == null or _shadow == null:
		return
	_body.position = Vector2.ZERO
	_body.size = size
	_shadow.position = Vector2(-1.0, 1.2)
	_shadow.size = size + Vector2(2.0, 1.6)


func _process(delta: float) -> void:
	if _mat == null:
		return
	# 慢速向右滚（与单位血条同一口径）
	_flow -= delta * FLOW_SPEED
	_mat.set_shader_parameter("flow", _flow)


const FLOW_SPEED: float = 0.03
