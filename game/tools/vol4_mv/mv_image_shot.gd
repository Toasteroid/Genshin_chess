extends Control
## vol4 MV「分镜图程序化微动」段（用户在 MiniMax 额度上限后选定）：分镜 2（贝特佳勒湖）/ 分镜 3（生之庭）
## 使用剧本分镜图 + 缓慢推近/平移（Ken Burns）+ 呼吸微动 + 粒子/光影叠加层（image_fx.gdshader）。
## 与视频模型分镜段共用同一个合成器与转场。

const W: float = 1920.0
const H: float = 1080.0

var _container: Control = null
var _fx_mat: ShaderMaterial = null
var _zoom_span: float = 0.10
var _pan: Vector2 = Vector2.ZERO
var _duration: float = 20.0


func setup(image_path: String, style: int, duration: float, zoom_span: float, pan: Vector2) -> void:
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duration = maxf(0.1, duration)
	_zoom_span = zoom_span
	_pan = pan
	var bg: ColorRect = ColorRect.new()
	bg.position = Vector2.ZERO
	bg.size = Vector2(W, H)
	bg.color = Color(0.015, 0.012, 0.014, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var tex: Texture2D = load(image_path) as Texture2D
	if tex == null:
		push_error("[MV] 分镜图加载失败：%s" % image_path)
		return
	var img_size: Vector2 = Vector2(float(tex.get_width()), float(tex.get_height()))
	# cover：铺满 16:9 画布，超出部分居中裁切（叠加 1.035 基础过扫描供平移/呼吸用）
	var cover: float = maxf(W / img_size.x, H / img_size.y) * 1.035
	var base_size: Vector2 = img_size * cover
	_container = Control.new()
	_container.position = Vector2.ZERO
	_container.size = Vector2(W, H)
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.pivot_offset = Vector2(W * 0.5, H * 0.5)
	add_child(_container)
	var rect: TextureRect = TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = (Vector2(W, H) - base_size) * 0.5
	rect.size = base_size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.add_child(rect)
	var fx: ColorRect = ColorRect.new()
	fx.position = Vector2.ZERO
	fx.size = Vector2(W, H)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = load("res://tools/vol4_mv/image_fx.gdshader") as Shader
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = shader
	_fx_mat.set_shader_parameter("style", style)
	fx.material = _fx_mat
	add_child(fx)
	set_time(0.0)


func set_time(t: float) -> void:
	var p: float = clampf(t / _duration, 0.0, 1.0)
	var eased: float = p * 0.7 + (p * p * (3.0 - 2.0 * p)) * 0.3
	if _container != null:
		var zoom: float = 1.0 + _zoom_span * eased + 0.004 * sin(t * 0.9)
		_container.scale = Vector2(zoom, zoom)
		_container.position = Vector2(-_pan.x * (eased - 0.5) * 2.0, -_pan.y * (eased - 0.5) * 2.0)
	if _fx_mat != null:
		_fx_mat.set_shader_parameter("clock", t)
		_fx_mat.set_shader_parameter("progress", p)
