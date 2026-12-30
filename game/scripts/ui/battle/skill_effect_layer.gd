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


## 区域特效：在 cells 里每格播一次（自动清理）。支持 frames（序列帧）或 image（单图 + 程序化循环动画）。
## 返回实际创建数量。
func play_area(effect_id: String, cells: Array) -> int:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty():
		_warn_once("area:" + effect_id, "区域特效缺少映射（data/skill_effects.json）")
		return 0
	var frames: Dictionary = effect.get("frames", {}) as Dictionary
	var image_conf: Dictionary = effect.get("image", {}) as Dictionary
	if frames.is_empty() and image_conf.is_empty():
		_warn_once("area:" + effect_id, "区域特效缺少 frames/image 配置")
		return 0
	var animate: Dictionary = effect.get("animate", {}) as Dictionary
	var duration: float = float(frames.get("duration", animate.get("duration", 1.0)))
	var created: int = 0
	var picked: Array = cells
	var max_cells: int = int(effect.get("max_cells", 0))
	if max_cells > 0 and cells.size() > max_cells:
		# 抽稀：整行/整列（翔风剑）/ 双 9×9（视差）格子太多，逐格建节点会卡死；均匀抽样 max_cells 个位置
		picked = []
		var step: float = float(cells.size()) / float(max_cells)
		for pick_i: int in range(max_cells):
			picked.append(cells[int(floor(float(pick_i) * step))])
	for raw: Variant in picked:
		var cell: Vector2i = _as_cell(raw)
		if cell.x < 0:
			continue
		var center: Vector2 = BoardInteraction.cell_center(cell)
		var node: Node2D = null
		if not image_conf.is_empty():
			node = _spawn_image(image_conf, center, Vector2i.ZERO)
			if node != null:
				_animate_node(node, animate, node.scale, node.position, true)
		else:
			node = _spawn_frames(frames, center, false)
		if node == null:
			continue
		node.set_meta("fx_effect", effect_id)
		node.set_meta("fx_kind", "area")
		_free_later(node, duration + (0.15 if not image_conf.is_empty() else 0.0))
		created += 1
	return created


## 逐行/逐列的直线特效（翔风剑「每一道横纵剑气 = 一道灵剑」，用户 2026-12-30）：
## cells 是「若干整行 + 若干整列」的并集（AreaStrikeFormula.band_cells）→ 反推完整行 / 完整列：
##   行 = 该 y 上 0..width-1 全在集合里 → 横向，左 → 右（旋转 0，素材剑尖朝右）；
##   列 = 该 x 上 0..height-1 全在集合里 → 纵向，上 → 下（旋转 vertical_rotation_deg，默认 90°）。
## 每条线一个节点（最多「行数 + 列数」个），从线首 Tween 飞到线尾；不再逐格/抽稀建节点。
## 配置在特效条目的 "line"：{image: {path, scale}, duration, fade, vertical_rotation_deg}。
func play_lines(effect_id: String, cells: Array) -> int:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty():
		_warn_once("lines:" + effect_id, "直线特效缺少映射（data/skill_effects.json）")
		return 0
	var line_conf: Dictionary = effect.get("line", {}) as Dictionary
	var image_conf: Dictionary = line_conf.get("image", {}) as Dictionary
	if image_conf.is_empty():
		_warn_once("lines:" + effect_id, "直线特效缺少 line.image 配置")
		return 0
	# 反推行/列：整行整列的并集里必含图的最右列 / 最下行 → 用 cells 的最大 x/y 当图宽高
	var width: int = 0
	var height: int = 0
	var present: Dictionary = {}
	for raw: Variant in cells:
		var cell: Vector2i = _as_cell(raw)
		if cell.x < 0:
			continue
		present[cell] = true
		width = maxi(width, cell.x + 1)
		height = maxi(height, cell.y + 1)
	if present.is_empty():
		_warn_once("lines:" + effect_id, "直线特效没有合法格")
		return 0
	var rows: Array[int] = []
	for y: int in height:
		var row_full: bool = true
		for x: int in width:
			if not present.has(Vector2i(x, y)):
				row_full = false
				break
		if row_full:
			rows.append(y)
	var cols: Array[int] = []
	for x2: int in width:
		var col_full: bool = true
		for y2: int in height:
			if not present.has(Vector2i(x2, y2)):
				col_full = false
				break
		if col_full:
			cols.append(x2)
	if rows.is_empty() and cols.is_empty():
		_warn_once("lines:" + effect_id, "直线特效的 cells 推不出完整行/列（%d 格）" % present.size())
		return 0
	# 用户 2026-12-31 bug 2：速度按格数计算（cells_per_second），不再用固定 0.55s 全图瞬移般掠过；
	# 仍兼容旧的固定 duration 配置。fade 取相对该条实际 duration 的比例时长。
	var fade_ratio: float = clampf(float(line_conf.get("fade_ratio", 0.3)), 0.0, 0.9)
	var fade_legacy: float = float(line_conf.get("fade", -1.0))
	var vertical_rotation: float = deg_to_rad(float(line_conf.get("vertical_rotation_deg", 90.0)))
	var created: int = 0
	for y3: int in rows:
		var from_row: Vector2 = BoardInteraction.cell_center(Vector2i(0, y3))
		var to_row: Vector2 = BoardInteraction.cell_center(Vector2i(width - 1, y3))
		var row_duration: float = _sweep_duration(line_conf, maxi(1, width))
		var row_fade: float = clampf(fade_legacy if fade_legacy >= 0.0 else row_duration * fade_ratio, 0.0, row_duration)
		var row_node: Sprite2D = _spawn_image(image_conf, from_row, Vector2i.ZERO)
		if row_node == null:
			continue
		_launch_line(row_node, to_row, 0.0, row_duration, row_fade, effect_id)
		created += 1
	for x3: int in cols:
		var from_col: Vector2 = BoardInteraction.cell_center(Vector2i(x3, 0))
		var to_col: Vector2 = BoardInteraction.cell_center(Vector2i(x3, height - 1))
		var col_duration: float = _sweep_duration(line_conf, maxi(1, height))
		var col_fade: float = clampf(fade_legacy if fade_legacy >= 0.0 else col_duration * fade_ratio, 0.0, col_duration)
		var col_node: Sprite2D = _spawn_image(image_conf, from_col, Vector2i.ZERO)
		if col_node == null:
			continue
		_launch_line(col_node, to_col, vertical_rotation, col_duration, col_fade, effect_id)
		created += 1
	return created


## 飞行时长（秒）：有 cells_per_second 时 = 距离格数 / 速度，下限 min_duration；否则用固定 duration。
static func _sweep_duration(conf: Dictionary, span_cells: int) -> float:
	var cps: float = float(conf.get("cells_per_second", 0.0))
	if cps > 0.0:
		return maxf(float(conf.get("min_duration", 0.5)), float(maxi(1, span_cells)) / cps)
	return maxf(0.1, float(conf.get("duration", 0.55)))


## 射线飞行特效（偏差打击两条 45° 全屏刀光，用户 2026-12-31 bug 2）：
## cells 按「离 Boss 由近到远」排好（StrikeShapePolicy slash 射线）；从起点（Boss 格心）沿射线方向
## 以 cells_per_second 的可见速度飞到最远格，末尾淡出。每条射线一个节点，返回实际创建数量。
func play_rays(effect_id: String, cells: Array, origin_cell: Vector2i = Vector2i(-1, -1)) -> int:
	var effect: Dictionary = effect_of(effect_id)
	if effect.is_empty():
		_warn_once("rays:" + effect_id, "射线特效缺少映射（data/skill_effects.json）")
		return 0
	var ray_conf: Dictionary = effect.get("ray", {}) as Dictionary
	var image_conf: Dictionary = ray_conf.get("image", {}) as Dictionary
	if image_conf.is_empty():
		_warn_once("rays:" + effect_id, "射线特效缺少 ray.image 配置")
		return 0
	var ordered: Array[Vector2i] = []
	for raw: Variant in cells:
		var cell: Vector2i = _as_cell(raw)
		if cell.x >= 0:
			ordered.append(cell)
	if ordered.is_empty():
		_warn_once("rays:" + effect_id, "射线特效没有合法格")
		return 0
	var last_cell: Vector2i = ordered[ordered.size() - 1]
	var end_pos: Vector2 = BoardInteraction.cell_center(last_cell)
	var start_pos: Vector2
	if origin_cell.x >= 0:
		start_pos = BoardInteraction.cell_center(origin_cell)
	else:
		start_pos = BoardInteraction.cell_center(ordered[0])
	var dir: Vector2 = end_pos - start_pos
	if dir.length() < 0.001:
		return 0
	var span_cells: int = maxi(1, ordered.size() + (1 if origin_cell.x >= 0 else 0))
	var duration: float = _sweep_duration(ray_conf, span_cells)
	var fade_frac: float = clampf(float(ray_conf.get("fade_ratio", 0.3)), 0.0, 0.9)
	var fade: float = duration * fade_frac
	var node: Sprite2D = _spawn_image(image_conf, start_pos, Vector2i.ZERO)
	if node == null:
		return 0
	node.position = start_pos
	node.rotation = dir.angle() + deg_to_rad(float(ray_conf.get("rotation_offset_deg", 0.0)))
	node.modulate.a = 1.0
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", "ray_sweep")
	var travel: Tween = node.create_tween()
	# 匀速飞出（用户口径：以一定的速度飞出去）
	travel.tween_property(node, "position", end_pos, duration).set_trans(Tween.TRANS_LINEAR)
	if fade > 0.0:
		var alpha: Tween = node.create_tween()
		alpha.tween_interval(maxf(0.0, duration - fade))
		alpha.tween_property(node, "modulate:a", 0.0, fade)
	_free_later(node, duration + 0.08)
	return 1


## 一条线的灵剑飞行动画：起点即当前位置，沿直线飞到终点；末尾淡出后自动清理。
func _launch_line(node: Sprite2D, to_pos: Vector2, rotation_rad: float, duration: float,
		fade: float, effect_id: String) -> void:
	node.rotation = rotation_rad
	node.modulate.a = 1.0
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", "line_sweep")
	var travel: Tween = node.create_tween()
	travel.tween_property(node, "position", to_pos, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if fade > 0.0:
		var alpha: Tween = node.create_tween()
		alpha.tween_interval(maxf(0.0, duration - fade))
		alpha.tween_property(node, "modulate:a", 0.0, fade)
	_free_later(node, duration + 0.06)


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
	# frames.loop=true 时按循环序列帧播放，并在 duration（= 一个完整循环）后回收：
	# 颅具链枷每段特效完整循环 1 遍（用户 2026-12-27 口径）。
	var loop: bool = bool(frames.get("loop", false))
	var node: AnimatedSprite2D = _spawn_frames(frames, (from_pos + to_pos) * 0.5, loop)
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
	if conf.has("animate"):
		_animate_node(node, conf["animate"] as Dictionary, node.scale, node.position, false)
	node.set_meta("fx_effect", effect_id)
	node.set_meta("fx_kind", "persistent")
	return node


## 通用程序化循环/一次性动画（数据：skill_effects 条目的 animate 字段）。
## 单图特效在缺少视频序列帧额度时使用 game_material 生成图 + 这里的统一动画，不新增第二套特效系统。
## spec: duration, scale_amplitude, position_amplitude(px), rotation_amplitude_deg, alpha_min, alpha_max
func _animate_node(node: Node2D, spec: Dictionary, base_scale: Vector2, base_pos: Vector2, one_shot: bool) -> void:
	if node == null or spec.is_empty():
		return
	var dur: float = maxf(0.1, float(spec.get("duration", 1.0)))
	var amp: float = float(spec.get("scale_amplitude", 0.0))
	var bob: float = float(spec.get("position_amplitude", 0.0))
	var rot: float = deg_to_rad(float(spec.get("rotation_amplitude_deg", 0.0)))
	var alpha_min: float = clampf(float(spec.get("alpha_min", 1.0)), 0.0, 1.0)
	var alpha_max: float = clampf(float(spec.get("alpha_max", 1.0)), 0.0, 1.0)
	node.scale = base_scale
	node.position = base_pos
	node.modulate.a = alpha_max if not one_shot else 0.0
	if one_shot:
		if amp != 0.0:
			var ts: Tween = node.create_tween()
			ts.tween_property(node, "scale", base_scale * (1.0 + amp), dur * 0.35).from(base_scale * (1.0 - amp * 0.5)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			ts.tween_property(node, "scale", base_scale, dur * 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if bob != 0.0:
			var tp: Tween = node.create_tween()
			tp.tween_property(node, "position", base_pos + Vector2(0.0, -bob), dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tp.tween_property(node, "position", base_pos, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if rot != 0.0:
			var tr: Tween = node.create_tween()
			tr.tween_property(node, "rotation", rot, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tr.tween_property(node, "rotation", 0.0, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var ta: Tween = node.create_tween()
		ta.tween_property(node, "modulate:a", alpha_max, dur * 0.12).from(0.0)
		ta.tween_interval(dur * 0.50)
		ta.tween_property(node, "modulate:a", alpha_min, dur * 0.38)
		return
	if amp != 0.0:
		var ts2: Tween = node.create_tween()
		ts2.set_loops()
		ts2.tween_property(node, "scale", base_scale * (1.0 + amp), dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		ts2.tween_property(node, "scale", base_scale, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if bob != 0.0:
		var tp2: Tween = node.create_tween()
		tp2.set_loops()
		tp2.tween_property(node, "position", base_pos + Vector2(0.0, -bob), dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tp2.tween_property(node, "position", base_pos, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if rot != 0.0:
		var tr2: Tween = node.create_tween()
		tr2.set_loops()
		tr2.tween_property(node, "rotation", rot, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tr2.tween_property(node, "rotation", 0.0, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if alpha_min < 1.0 or alpha_max < 1.0:
		var ta2: Tween = node.create_tween()
		var lo: float = minf(alpha_min, alpha_max)
		var hi: float = maxf(alpha_min, alpha_max)
		ta2.set_loops()
		ta2.tween_property(node, "modulate:a", lo, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		ta2.tween_property(node, "modulate:a", hi, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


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
