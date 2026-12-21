class_name HpBarView
extends Node2D
## 表现层：单位头顶血条（用户 2026-12-05 六段口径）。
##
## 边框 / 已损失 / 剩余血量 / 护盾 全部由 shaders/hp_bar.gdshader 按 UV 画，
## 轮廓来自 HPBar*.png 的 alpha（贴图是白色板）；外置护甲由 UnitView 用 armor.png 画。
## 本类只做「把 unit 的状态喂给 shader」+ 推进流动时间，不参与任何战斗规则。

const SHADER_PATH: String = "res://shaders/hp_bar.gdshader"

static var _shader: Shader = null

var _sprite: Sprite2D = null
var _shadow: Sprite2D = null
var _mat: ShaderMaterial = null
var _flow: float = 0.0
var _shown: bool = false


## 装配：plate 决定轮廓，size_px 决定显示尺寸（世界单位）。
func setup(plate: Texture2D, is_enemy: bool, size_px: Vector2, frame_px: float = 1.2) -> void:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	if _sprite == null:
		# 投影：同一张板的暗色放大版，先画（在血条下面），让条从地形上"浮"起来
		_shadow = Sprite2D.new()
		_shadow.centered = true
		_shadow.texture = plate
		_shadow.modulate = Color(0.0, 0.0, 0.0, 0.42)
		add_child(_shadow)
		_sprite = Sprite2D.new()
		_sprite.centered = true
		add_child(_sprite)
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("mask_tex", plate)
	_mat.set_shader_parameter("bar_px", size_px)
	_mat.set_shader_parameter("team", 1.0 if is_enemy else 0.0)
	_mat.set_shader_parameter("frame_px", frame_px)
	_sprite.material = _mat
	_sprite.texture = plate
	_sprite.scale = size_px / plate.get_size()
	_shadow.scale = Vector2(_sprite.scale.x * 1.04, _sprite.scale.y * 1.55)
	visible = true
	_shown = true


## 每帧喂进度：hp_frac / shield_frac 是「内区宽度」的占比（共享宽度）。
func set_progress(hp_frac: float, shield_frac: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("hp_frac", clampf(hp_frac, 0.0, 1.0))
	_mat.set_shader_parameter("shield_frac", clampf(shield_frac, 0.0, 1.0))


## 当前渲染的视觉尺寸（世界/屏幕单位，测试用）：贴图 × scale。
func bar_size() -> Vector2:
	if _sprite == null or _sprite.texture == null:
		return Vector2.ZERO
	return _sprite.scale * _sprite.texture.get_size()


## 当前喂给 shader 的进度（测试/表现读取用）。
func progress() -> Vector2:
	if _mat == null:
		return Vector2.ZERO
	return Vector2(float(_mat.get_shader_parameter("hp_frac")), float(_mat.get_shader_parameter("shield_frac")))


## 边框厚度（世界单位）：上一版排版用的是 1.2，这里沿用。
const FRAME_PX: float = 1.2


func _process(delta: float) -> void:
	if _mat == null or not _shown:
		return
	# 负数 = 条纹向「+x / +x+y」方向推进：
	#   竖条纹向右滚；边框的斜条纹沿 45° 向右下流（用户口径）。用正数会全部反向。
	_flow -= delta * FLOW_SPEED
	_mat.set_shader_parameter("flow", _flow)


## 滚动速度：非常缓慢（用户口径）。1.0 = 每秒走完一个完整 A-B-A 周期，这里 0.03 ≈ 33 秒一轮。
const FLOW_SPEED: float = 0.03
