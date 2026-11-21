class_name TextSnowBurst
extends Node
## 把一行文字渲染到离屏视口，取出字形的「外连通边缘」像素点，
## 再让雪花从这些点上向上飘散、逐渐消散。只做表现，不参与任何流程。

const MAX_POINTS: int = 180


func emit_for(source: Label, flake: Texture2D, config: Dictionary) -> void:
	var points: PackedVector2Array = await _sample_outline_points(source, config)
	if not points.is_empty():
		_spawn_particles(points, source.global_position, flake, config)
	queue_free()


func _sample_outline_points(source: Label, config: Dictionary) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var area: Vector2 = source.size
	if area.x < 1.0 or area.y < 1.0:
		return points
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(int(area.x), int(area.y))
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var clone: Label = Label.new()
	clone.text = source.text
	clone.size = area
	clone.position = Vector2.ZERO
	clone.horizontal_alignment = source.horizontal_alignment
	clone.add_theme_font_override("font", source.get_theme_font("font"))
	clone.add_theme_font_size_override("font_size", source.get_theme_font_size("font_size"))
	viewport.add_child(clone)
	add_child(viewport)
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	var step: int = maxi(int(config.get("sample_step", 2)), 1)
	var threshold: float = float(config.get("alpha_threshold", 0.35))
	var width: int = image.get_width()
	var height: int = image.get_height()
	for y in range(0, height, step):
		for x in range(0, width, step):
			if image.get_pixel(x, y).a < threshold:
				continue
			if _is_outline_pixel(image, x, y, step, threshold, width, height):
				points.append(Vector2(float(x), float(y)))
	viewport.queue_free()
	return _reduce_points(points)


func _is_outline_pixel(image: Image, x: int, y: int, step: int, threshold: float, width: int, height: int) -> bool:
	var offsets: Array[Vector2i] = [Vector2i(step, 0), Vector2i(-step, 0), Vector2i(0, step), Vector2i(0, -step)]
	for offset: Vector2i in offsets:
		var nx: int = x + offset.x
		var ny: int = y + offset.y
		if nx < 0 or ny < 0 or nx >= width or ny >= height:
			return true
		if image.get_pixel(nx, ny).a < threshold:
			return true
	return false


func _reduce_points(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() <= MAX_POINTS:
		return points
	var stride: int = int(ceil(float(points.size()) / float(MAX_POINTS)))
	var reduced: PackedVector2Array = PackedVector2Array()
	for index in range(0, points.size(), stride):
		reduced.append(points[index])
	return reduced


func _spawn_particles(points: PackedVector2Array, origin: Vector2, flake: Texture2D, config: Dictionary) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.texture = flake
	burst.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	burst.emission_points = points
	burst.amount = maxi(points.size(), 8)
	burst.lifetime = float(config.get("lifetime", 2.4))
	burst.one_shot = true
	burst.explosiveness = float(config.get("explosiveness", 0.85))
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = float(config.get("spread", 35.0))
	burst.initial_velocity_min = float(config.get("speed_min", 26.0))
	burst.initial_velocity_max = float(config.get("speed_max", 86.0))
	burst.gravity = Vector2(0.0, float(config.get("gravity", -30.0)))
	burst.scale_amount_min = float(config.get("scale_min", 0.05))
	burst.scale_amount_max = float(config.get("scale_max", 0.16))
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(0.86, 0.95, 1.0, 0.95))
	ramp.set_color(1, Color(0.86, 0.95, 1.0, 0.0))
	burst.color_ramp = ramp
	burst.emitting = true
	host.add_child(burst)
	burst.global_position = origin
	get_tree().create_timer(burst.lifetime + 0.5).timeout.connect(burst.queue_free)