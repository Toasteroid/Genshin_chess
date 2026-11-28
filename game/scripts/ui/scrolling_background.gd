extends TextureRect
## 背景表现组件：让图片**铺满视口**并做纵向滚动（从「图片下部」滚到「图片上部」）。
##
## 2026-11-28 修正（用户报 4:3 有黑边）：以前只按宽度算尺寸（size.x = 视口宽），
## 宽图在 4:3 下留黑边。现在按「覆盖式」缩放：宽高都取 max，横向居中，只在纵向有富余时才滚。

@export var scroll_seconds: float = 24.0

var _tween: Tween
var _laying_out: bool = false


func _ready() -> void:
	if not get_viewport().size_changed.is_connected(_on_view_size_changed):
		get_viewport().size_changed.connect(_on_view_size_changed)


func play(texture_path: String = "", seconds: float = -1.0) -> void:
	if not texture_path.is_empty():
		var loaded_texture: Texture2D = load(texture_path) as Texture2D
		if loaded_texture != null:
			texture = loaded_texture
		elif texture == null:
			push_error("ScrollingBackground: 背景贴图加载失败 %s" % texture_path)
	if seconds > 0.0:
		scroll_seconds = seconds
	if texture == null:
		return
	_start_scroll()


## 视口尺寸变了（窗口缩放 / 换分辨率）：重新铺满，避免黑边或裁切错位。
func _on_view_size_changed() -> void:
	if _laying_out or texture == null:
		return
	_start_scroll()


func _start_scroll() -> void:
	if texture == null:
		return
	var image_size: Vector2 = texture.get_size()
	var view_size: Vector2 = get_viewport_rect().size
	if image_size.x <= 0.0 or image_size.y <= 0.0 or view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	_laying_out = true
	# 必须无视贴图原始尺寸：否则 TextureRect 的 minimum_size 会把 size 夹回贴图尺寸（4:3 就露黑边）
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	# 覆盖式缩放：宽和高都至少铺满视口
	var cover: float = maxf(view_size.x / image_size.x, view_size.y / image_size.y)
	var draw_size: Vector2 = image_size * cover
	size = draw_size
	position = Vector2((view_size.x - draw_size.x) * 0.5, view_size.y - draw_size.y)
	_laying_out = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var travel: float = draw_size.y - view_size.y
	if travel <= 0.5:
		# 没有纵向富余：直接居中，不做无意义的滚动
		position = Vector2((view_size.x - draw_size.x) * 0.5, (view_size.y - draw_size.y) * 0.5)
		return
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "position:y", 0.0, scroll_seconds)


## 测试/断言用：当前是否铺满视口（宽高都不小于视口）。
func covers_viewport() -> bool:
	if texture == null:
		return false
	var view_size: Vector2 = get_viewport_rect().size
	return size.x >= view_size.x - 1.0 and size.y >= view_size.y - 1.0
