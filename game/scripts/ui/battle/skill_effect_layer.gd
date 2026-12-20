class_name SkillEffectLayer
extends Node2D
## 技能特效层（表现层）：按 data/skill_effects.json 播放。
## 两种数据：
##   frames   = 已拆好的 PNG 序列（精灵帧动画，适配 slot/attachment 逐帧特效）
##   spine38  = Spine 3.8 JSON + images 目录（纯 GDScript 运行时 Spine38Sprite，适配骨骼动画）
## 资源缺失不静默：push_warning + 控制台日志；不参与任何战斗逻辑。

const MAPPING_PATH: String = "res://data/skill_effects.json"
const SPINE38_SCRIPT: String = "res://addons/spine38/spine38_sprite.gd"

var _mapping: Dictionary = {}
var _warned: Dictionary = {}


func _ready() -> void:
	z_index = 2
	_mapping = ConfigLoader.read_json(MAPPING_PATH)


func effect_of(skill_id: String) -> Dictionary:
	return _mapping.get(skill_id, {}) as Dictionary


## 在 cell 播放 skill_id 的特效；返回是否真的创建了表现节点。
func play(skill_id: String, cell: Vector2i, direction: Vector2i = Vector2i.ZERO) -> bool:
	var effect: Dictionary = effect_of(skill_id)
	if effect.is_empty():
		_warn_once(skill_id, "没有特效映射（data/skill_effects.json）")
		return false
	var center: Vector2 = BoardInteraction.cell_center(cell)
	var duration: float = float(effect.get("duration", 0.8))
	if effect.has("image"):
		var conf: Dictionary = effect["image"] as Dictionary
		var sprite: Sprite2D = _spawn_image(conf, center, direction)
		if sprite != null:
			_tag(sprite, skill_id, "play")
			_free_later(sprite, float(conf.get("duration", duration)))
			return true
	if effect.has("frames"):
		var frames: Dictionary = effect["frames"] as Dictionary
		var node: AnimatedSprite2D = _spawn_frames(frames, center, false)
		if node != null:
			_tag(node, skill_id, "play")
			_free_later(node, float(frames.get("duration", duration)))
			return true
	if effect.has("spine38"):
		var conf: Dictionary = effect["spine38"] as Dictionary
		# Spine 动画本身可能只有 0.2~0.3s；配置的 duration 是展示窗口。
		# 这里循环到展示窗口结束，避免“刚出现就消失/最后一帧无附件”。
		var sprite = _spawn_spine38(conf, center, true)
		if sprite != null:
			_tag(sprite, skill_id, "play")
			_free_later(sprite, float(conf.get("duration", duration)))
			return true
	_warn_once(skill_id, "特效资源不可用（frames/spine38 都失败）")
	return false


## 持续型特效（飞行/起飞等）：一直循环，直到调用 stop_loop。
func play_loop(skill_id: String, cell: Vector2i) -> Node:
	var effect: Dictionary = effect_of(skill_id)
	if effect.is_empty():
		_warn_once(skill_id, "没有特效映射（data/skill_effects.json）")
		return null
	var center: Vector2 = BoardInteraction.cell_center(cell)
	if effect.has("frames"):
		var frames: Dictionary = effect["frames"] as Dictionary
		var node: AnimatedSprite2D = _spawn_frames(frames, center, true)
		if node != null:
			node.set_meta("looping", true)
			_tag(node, skill_id, "loop")
			return node
	if effect.has("spine38"):
		var conf: Dictionary = effect["spine38"] as Dictionary
		var sprite = _spawn_spine38(conf, center, true)
		if sprite != null:
			sprite.set_meta("looping", true)
			_tag(sprite, skill_id, "loop")
			return sprite
	_warn_once(skill_id, "特效资源不可用（frames/spine38 都失败）")
	return null


func stop_loop(node: Node) -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()


func loop_count() -> int:
	var count: int = 0
	for child: Node in get_children():
		if child.has_meta("looping") and is_instance_valid(child):
			count += 1
	return count


## 事件规则表（data/skill_effects.json 的 _event_rules；表现层通用规则，战斗逻辑不感知）。
func event_rules() -> Array:
	var raw: Variant = _mapping.get("_event_rules", [])
	return raw if raw is Array else []


## 区域爆炸：在 cells 里每格播一次序列帧（自动清理）。返回实际创建数量。
func play_area(effect_id: String, cells: Array) -> int:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty() or not effect.has("frames"):
		_warn_once("area:" + effect_id, "区域特效缺少 frames 配置")
		return 0
	var frames: Dictionary = effect["frames"] as Dictionary
	var duration: float = float(frames.get("duration", 0.8))
	var created: int = 0
	for raw: Variant in cells:
		var cell: Vector2i = _as_cell(raw)
		if cell.x < 0:
			continue
		var node: AnimatedSprite2D = _spawn_frames(frames, BoardInteraction.cell_center(cell), false)
		if node == null:
			continue
		node.set_meta("fx_effect", effect_id)
		node.set_meta("fx_kind", "area")
		_free_later(node, duration)
		created += 1
	return created


## 飞行物（炮弹/金血弹）：projectile 配置里的 frames 或 image 从 from 飞到 to。
## count 可一次生成多发（例：喀秋莎 2 连发）；frames 可循环播放；到点自动清理。
func play_projectile(effect_id: String, from_pos: Vector2, to_pos: Vector2) -> Array:
	var out: Array = []
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty():
		_warn_once(effect_id, "没有特效映射（data/skill_effects.json）")
		return out
	var proj: Dictionary = effect.get("projectile", {}) as Dictionary
	if proj.is_empty():
		_warn_once("projectile:" + effect_id, "缺少 projectile 配置")
		return out
	var count: int = maxi(1, int(proj.get("count", 1)))
	var duration: float = maxf(0.05, float(proj.get("duration", 0.6)))
	var lateral: float = float(proj.get("lateral_offset", 0.0))
	var dir: Vector2 = to_pos - from_pos
	var perp: Vector2 = Vector2(-dir.y, dir.x).normalized() if dir.length() > 0.001 else Vector2.ZERO
	var rot: float = dir.angle()
	for i: int in count:
		var side: float = float(i - (count - 1) * 0.5) if count > 1 else 0.0
		var start: Vector2 = from_pos + perp * lateral * side
		var finish: Vector2 = to_pos + perp * lateral * side
		var node: Node2D = null
		if proj.has("frames"):
			var frames: Dictionary = proj["frames"] as Dictionary
			var loop: bool = bool(frames.get("loop", proj.get("loop", false)))
			node = _spawn_frames(frames, start, loop)
		elif proj.has("image"):
			var img: Dictionary = proj["image"] as Dictionary
			node = _spawn_image(img, start, Vector2i.ZERO)
		if node == null:
			continue
		node.position = start
		if bool(proj.get("rotate", true)):
			node.rotation = rot
		node.set_meta("fx_effect", effect_id)
		node.set_meta("fx_kind", "projectile")
		var tween: Tween = node.create_tween()
		tween.tween_property(node, "position", finish, duration).set_trans(Tween.TRANS_LINEAR)
		_free_later(node, duration + 0.05)
		out.append(node)
	return out


## 两点连接特效（例：颅具链枷）：以 from→to 中点摆放、按方向旋转、缩放到跨距。
func play_link(effect_id: String, from_pos: Vector2, to_pos: Vector2) -> Node2D:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty() or not effect.has("frames"):
		_warn_once("link:" + effect_id, "连接特效缺少 frames 配置")
		return null
	var dir: Vector2 = to_pos - from_pos
	var dist: float = dir.length()
	if dist <= 0.001:
		return null
	var frames: Dictionary = effect["frames"] as Dictionary
	var duration: float = float(frames.get("duration", 0.8))
	var node: AnimatedSprite2D = _spawn_frames(frames, (from_pos + to_pos) * 0.5, false)
	if node == null:
		return null
	var link: Dictionary = effect.get("link", {}) as Dictionary
	var span_ratio: float = float(link.get("span_ratio", 1.0))
	var extra_scale: float = float(link.get("scale", 1.0))
	var tex: Texture2D = node.sprite_frames.get_frame_texture("default", 0) as Texture2D if node.sprite_frames.get_frame_count("default") > 0 else null
	var tex_w: float = float(tex.get_width()) if tex != null else 1.0
	node.position = (from_pos + to_pos) * 0.5
	node.rotation = dir.angle()
	node.scale = Vector2.ONE * (dist * span_ratio * extra_scale / maxf(1.0, tex_w))
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", "link")
	_free_later(node, duration)
	return node


## 持续状态特效（例：帕拉萨提护盾）：按 persistent 配置生成常驻节点，由 FxDirector 维护生命周期。
func spawn_persistent(effect_id: String, at: Vector2) -> Node2D:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty():
		_warn_once(effect_id, "没有特效映射（data/skill_effects.json）")
		return null
	var conf: Dictionary = effect.get("persistent", {}) as Dictionary
	if conf.is_empty():
		_warn_once("persistent:" + effect_id, "缺少 persistent 配置")
		return null
	var node: Node2D = null
	if conf.has("image"):
		node = _spawn_image(conf["image"] as Dictionary, at, Vector2i.ZERO)
	elif conf.has("frames"):
		node = _spawn_frames(conf["frames"] as Dictionary, at, true)
	if node == null:
		return null
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", "persistent")
	return node


func _as_cell(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	return Vector2i(-1, -1)


func _tag(node: Node, effect_id: String, kind: String) -> void:
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", kind)


# ---------------------------------------------------------------- 单图发射物（蓝色冰块等）

func _spawn_image(conf: Dictionary, at: Vector2, direction: Vector2i) -> Sprite2D:
	var path: String = str(conf.get("path", ""))
	if not ResourceLoader.exists(path):
		_warn_once("image:" + path, "图片不存在：%s" % path)
		return null
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return null
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.position = at
	sprite.scale = Vector2.ONE * float(conf.get("scale", 1.0))
	sprite.rotation = _rotation_for_direction(direction)
	add_child(sprite)
	var travel: int = int(conf.get("travel_cells", 0))
	if travel > 0 and direction != Vector2i.ZERO:
		var target: Vector2 = at + Vector2(direction) * float(travel) * 32.0
		var tween: Tween = sprite.create_tween()
		tween.tween_property(sprite, "position", target, float(conf.get("duration", 0.8))) 			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return sprite


## 单图默认头朝左；旋转到正上/下/左/右。
func _rotation_for_direction(direction: Vector2i) -> float:
	if direction == Vector2i.RIGHT:
		return PI
	if direction == Vector2i.UP:
		return PI * 0.5
	if direction == Vector2i.DOWN:
		return -PI * 0.5
	return 0.0


# ---------------------------------------------------------------- 帧动画

func _spawn_frames(conf: Dictionary, at: Vector2, loop: bool = false) -> AnimatedSprite2D:
	var dir: String = str(conf.get("dir", ""))
	var files: Array[String] = _png_files(dir)
	if files.is_empty():
		_warn_once("frames:" + dir, "目录里没有 PNG 帧：%s" % dir)
		return null
	var sf: SpriteFrames = SpriteFrames.new()
	sf.set_animation_speed("default", float(conf.get("fps", 12.0)))
	sf.set_animation_loop("default", loop)
	for file: String in files:
		sf.add_frame("default", load(file))
	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.sprite_frames = sf
	sprite.animation = "default"
	sprite.position = at
	sprite.scale = Vector2.ONE * float(conf.get("scale", 1.0))
	add_child(sprite)
	sprite.play()
	return sprite


## 目录里的 PNG，按文件名排序（bq_000..bq_006 / 00000..00005）
func _png_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	var da: DirAccess = DirAccess.open(dir)
	if da == null:
		return out
	for name: String in da.get_files():
		if name.to_lower().ends_with(".png"):
			out.append(dir.path_join(name))
	out.sort()
	return out


# ---------------------------------------------------------------- Spine 3.8（纯 GDScript）

func _spawn_spine38(conf: Dictionary, at: Vector2, loop: bool = false):
	var script: Script = load(SPINE38_SCRIPT)
	if script == null or not script.can_instantiate():
		_warn_once("spine38", "缺少 addons/spine38（纯 GDScript 运行时）")
		return null
	var json_path: String = str(conf.get("json", ""))
	var json: JSON = load(json_path) as JSON
	if json == null or json.data == null:
		_warn_once("spine38:" + json_path, "Spine 3.8 JSON 读取失败：%s" % json_path)
		return null
	var sprite = script.new()
	sprite.skeleton_json = json
	sprite.images_dir = str(conf.get("images_dir", ""))
	sprite.position = at
	sprite.scale = Vector2.ONE * float(conf.get("scale", 1.0))
	add_child(sprite)
	sprite.play(str(conf.get("animation", "")), loop)
	return sprite


## 自动清理用 WeakRef 绑定回调，不捕获节点对象本身：节点/层提前释放时不会报 lambda capture 错误。
func _free_later(node: Node, seconds: float) -> void:
	var ref: WeakRef = weakref(node)
	var timer: SceneTreeTimer = get_tree().create_timer(maxf(0.05, seconds))
	timer.timeout.connect(_free_from_ref.bind(ref))


func _free_from_ref(ref: WeakRef) -> void:
	var target: Variant = ref.get_ref()
	if target != null and target is Node and is_instance_valid(target):
		(target as Node).queue_free()


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("SkillEffectLayer[%s]：%s" % [key, message])
