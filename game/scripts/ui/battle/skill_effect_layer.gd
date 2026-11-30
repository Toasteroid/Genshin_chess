class_name SkillEffectLayer
extends Node2D
## 技能特效层（表现层）：按 data/skill_effects.json 播放 Spine 特效；资源不可用时回退到帧动画/告警。
##
## 只读数据、只创建自己的子节点；不参与战斗逻辑。资源缺失不静默：push_warning + 控制台日志。

const MAPPING_PATH: String = "res://data/skill_effects.json"

var _mapping: Dictionary = {}
var _warned: Dictionary = {}


func _ready() -> void:
	z_index = 2
	_mapping = ConfigLoader.read_json(MAPPING_PATH)


func effect_of(skill_id: String) -> Dictionary:
	return _mapping.get(skill_id, {}) as Dictionary


## 在 cell 播放 skill_id 的特效；返回是否真的创建了表现节点。
func play(skill_id: String, cell: Vector2i) -> bool:
	var effect: Dictionary = effect_of(skill_id)
	if effect.is_empty():
		_warn_once(skill_id, "没有特效映射（data/skill_effects.json）")
		return false
	var center: Vector2 = BoardInteraction.cell_center(cell)
	var duration: float = float(effect.get("duration", 1.0))
	var skeleton_path: String = str(effect.get("skeleton", ""))
	var atlas_path: String = str(effect.get("atlas", ""))
	if ClassDB.class_exists("SpineSprite") and not skeleton_path.is_empty() \
			and ResourceLoader.exists(skeleton_path) and ResourceLoader.exists(atlas_path):
		var sprite: SpineSprite = _spawn_spine(skeleton_path, atlas_path, str(effect.get("animation", "")), center,
			float(effect.get("scale", 1.0)))
		if sprite != null:
			_free_later(sprite, duration)
			return true
	_warn_once(skill_id, "Spine 骨骼未导入（skeleton=%s），跳过特效" % skeleton_path)
	return false


func _spawn_spine(skeleton_path: String, atlas_path: String, animation: String, at: Vector2, scale: float) -> SpineSprite:
	var skeleton_res: Resource = load(skeleton_path)
	var atlas_res: SpineAtlasResource = load(atlas_path) as SpineAtlasResource
	if skeleton_res == null or atlas_res == null:
		return null
	var data: SpineSkeletonDataResource = SpineSkeletonDataResource.new()
	data.set_atlas_res(atlas_res)
	data.set_skeleton_file_res(skeleton_res)
	data.update_skeleton_data()
	if not data.is_skeleton_data_loaded():
		return null
	var sprite: SpineSprite = SpineSprite.new()
	sprite.set_skeleton_data_res(data)
	sprite.position = at
	sprite.scale = Vector2(scale, scale)
	add_child(sprite)
	var state: SpineAnimationState = sprite.get_animation_state()
	if state != null and not animation.is_empty():
		state.set_animation(animation, false, 0)
	return sprite


func _free_later(node: Node, seconds: float) -> void:
	var timer: SceneTreeTimer = get_tree().create_timer(maxf(0.05, seconds))
	timer.timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("SkillEffectLayer[%s]：%s" % [key, message])
