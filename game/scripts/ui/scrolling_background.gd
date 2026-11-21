extends TextureRect
## 背景纵向滚动表现组件：在指定秒数内，让图片从「看到图片下部」滚到「看到图片上部」。
## 只做视觉，不读取配置、不判断流程。

@export var scroll_seconds: float = 24.0

var _tween: Tween


func play(texture_path: String = "", seconds: float = -1.0) -> void:
	if not texture_path.is_empty():
		var loaded_texture: Texture2D = load(texture_path) as Texture2D
		if loaded_texture != null:
			texture = loaded_texture
	if seconds > 0.0:
		scroll_seconds = seconds
	if texture == null:
		return
	var image_size: Vector2 = texture.get_size()
	if image_size.x <= 0.0:
		return
	var view_size: Vector2 = get_viewport_rect().size
	stretch_mode = TextureRect.STRETCH_SCALE
	size = Vector2(view_size.x, view_size.x * image_size.y / image_size.x)
	position = Vector2(0.0, view_size.y - size.y)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "position:y", 0.0, scroll_seconds)