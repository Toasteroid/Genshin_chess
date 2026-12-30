class_name PsionicVortexLayer
extends Node2D
## 剧本演出表现层：灵能传送前摆在「不在中央区域的人」脚下的灵能漩涡贴图（用户 2026-12-31）。
## 唯一数据面 = data/skill_effects.json 的 psionic_vortex（image.path + image.scale + animate）。
## 只做表现，不改任何战斗/单位状态；由 StoryActionPort 经 bind_story_fx 注入并驱动。
## 层级：挂在 MapRoot 下 z_index=4（在区域预警 z3 之上、单位层 z7 之下），所以漩涡在「脚下」。

const MAPPING_PATH: String = "res://data/skill_effects.json"

var _mapping: Dictionary = {}
var _sprites: Array[Sprite2D] = []
var _base_scale: float = 1.0
var _rot_speed_deg: float = 150.0
var _pulse_amp: float = 0.05
var _time: float = 0.0


func _ready() -> void:
	set_process(false)


## 在 world_positions 每处摆一枚灵能漩涡；返回实际创建的贴图数量（缺配置/资源会警告并返回 0，不静默）。
func show_vortexes(effect_id: String, world_positions: Array[Vector2]) -> int:
	clear_vortexes()
	if _mapping.is_empty():
		_mapping = ConfigLoader.read_json(MAPPING_PATH)
	var effect: Dictionary = _mapping.get(effect_id, {}) as Dictionary
	if effect.is_empty():
		push_warning("PsionicVortexLayer: 缺少特效配置 %s（%s）" % [effect_id, MAPPING_PATH])
		return 0
	var image_conf: Dictionary = effect.get("image", {}) as Dictionary
	var path: String = str(image_conf.get("path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("PsionicVortexLayer: 缺少灵能漩涡贴图 %s" % path)
		return 0
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		push_warning("PsionicVortexLayer: 灵能漩涡贴图加载失败 %s" % path)
		return 0
	if world_positions.is_empty():
		return 0
	var animate: Dictionary = effect.get("animate", {}) as Dictionary
	_base_scale = float(image_conf.get("scale", 0.035))
	_rot_speed_deg = float(animate.get("rotation_deg_per_second", 150.0))
	_pulse_amp = clampf(float(animate.get("scale_amplitude", 0.05)), 0.0, 0.5)
	var fade_in: float = maxf(0.01, float(animate.get("duration", 0.18)))
	_time = 0.0
	for pos: Vector2 in world_positions:
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = texture
		sprite.position = pos
		sprite.scale = Vector2(_base_scale, _base_scale)
		sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
		add_child(sprite)
		sprite.set_meta("fx_effect", effect_id)
		sprite.set_meta("fx_kind", "psionic_vortex")
		var fade: Tween = sprite.create_tween()
		fade.tween_property(sprite, "modulate:a", 1.0, fade_in)
		_sprites.append(sprite)
	set_process(not _sprites.is_empty())
	return _sprites.size()


func clear_vortexes() -> void:
	for sprite: Sprite2D in _sprites:
		if sprite != null and is_instance_valid(sprite):
			sprite.queue_free()
	_sprites.clear()
	set_process(false)


func vortex_count() -> int:
	var count: int = 0
	for sprite: Sprite2D in _sprites:
		if sprite != null and is_instance_valid(sprite) and not sprite.is_queued_for_deletion():
			count += 1
	return count


func vortex_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for sprite: Sprite2D in _sprites:
		if sprite != null and is_instance_valid(sprite) and not sprite.is_queued_for_deletion():
			out.append(sprite.position)
	return out


func _process(delta: float) -> void:
	_time += delta
	var pulse: float = 1.0 + _pulse_amp * sin(_time * 6.0)
	for sprite: Sprite2D in _sprites:
		if sprite == null or not is_instance_valid(sprite):
			continue
		sprite.rotation += deg_to_rad(_rot_speed_deg) * delta
		sprite.scale = Vector2(_base_scale, _base_scale) * pulse
