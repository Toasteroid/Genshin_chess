extends Control
## vol4 MV 合成/录制场景（**工具**：位于 game/tools，不是游戏内容，不进内容指纹/章节审计）。
## 结构：两个 SubViewport（A 当前段 / B 下一段）+ 一个 composition.gdshader 全屏合成层（自写转场）。
## 录制：用 Godot Movie Maker（--write-movie out.avi --fixed-fps 30）逐帧确定性推进；结束后 quit。
## 时间线（来自剧本 第一次军事演习（下））：
##   0.000–16.652 开场剪影 / 16.652–32.518 分镜1 / 32.518–52.514 分镜2 / 52.514–68.537 分镜3
##   68.537–84.549 分镜4 / 84.549–104.252 分镜5 / 104.252–122.252 结尾标题
## 分镜素材（用户 2026-12-27 选定方案 B）：5 个分镜全部统一为「分镜图 + 程序化微动」
##   （mv_image_shot.gd + image_fx.gdshader）。不再使用视频模型片段，因此没有素材循环/跳回开头的问题。

const OpeningScript = preload("res://tools/vol4_mv/mv_opening.gd")
const EndingScript = preload("res://tools/vol4_mv/mv_ending.gd")
const ImageShotScript = preload("res://tools/vol4_mv/mv_image_shot.gd")
const W: float = 1920.0
const H: float = 1080.0
const TOTAL: float = 122.252

const SEGMENTS: Array[Dictionary] = [
	{"kind": "opening", "start": 0.0, "end": 16.652},
	{"kind": "image", "start": 16.652, "end": 32.518, "image": "res://tools/vol4_mv/story_shot1.png",
		"style": 2, "duration": 15.866, "zoom_span": 0.09, "pan": Vector2(18.0, 6.0)},
	{"kind": "image", "start": 32.518, "end": 52.514, "image": "res://tools/vol4_mv/story_shot2.png",
		"style": 0, "duration": 19.996, "zoom_span": 0.11, "pan": Vector2(26.0, 8.0)},
	{"kind": "image", "start": 52.514, "end": 68.537, "image": "res://tools/vol4_mv/story_shot3.png",
		"style": 1, "duration": 16.023, "zoom_span": 0.10, "pan": Vector2(-22.0, 6.0)},
	{"kind": "image", "start": 68.537, "end": 84.549, "image": "res://tools/vol4_mv/story_shot4.png",
		"style": 3, "duration": 16.012, "zoom_span": 0.10, "pan": Vector2(-16.0, 6.0)},
	{"kind": "image", "start": 84.549, "end": 104.252, "image": "res://tools/vol4_mv/story_shot5.png",
		"style": 4, "duration": 19.703, "zoom_span": 0.09, "pan": Vector2(0.0, 9.0)},
	{"kind": "ending", "start": 104.252, "end": 122.252},
]
## 转场（与剧本一致）：1 舞台帘幕 / 2 火焰燃烧 / 3 金光→白 / 4 红黑数据错误 / 5 缓慢黑屏
const TRANSITIONS: Array[Dictionary] = [
	{"at": 16.652, "kind": 1, "duration": 1.8, "align": "center"},
	{"at": 32.518, "kind": 2, "duration": 1.6, "align": "center"},
	{"at": 52.514, "kind": 3, "duration": 1.6, "align": "center"},
	{"at": 68.537, "kind": 4, "duration": 1.6, "align": "center"},
	{"at": 84.549, "kind": 2, "duration": 1.6, "align": "center"},
	{"at": 104.252, "kind": 5, "duration": 1.8, "align": "end"},
]

var _elapsed: float = 0.0
var _vp_a: SubViewport = null
var _vp_b: SubViewport = null
var _mat: ShaderMaterial = null
var _current_idx: int = 0
var _current_node: Control = null
var _current_local_start: float = 0.0
var _trans_active: bool = false
var _trans_kind: int = 0
var _trans_start: float = 0.0
var _trans_end: float = 0.0
var _trans_to_idx: int = -1
var _trans_to_node: Control = null
var _done: bool = false
var _debug_from: float = -1.0
var _debug_to: float = -1.0


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parse_debug_args()
	_vp_a = _make_viewport("ViewA")
	_vp_b = _make_viewport("ViewB")
	var compose: ColorRect = ColorRect.new()
	compose.name = "Compose"
	compose.position = Vector2.ZERO
	compose.size = Vector2(W, H)
	compose.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = load("res://tools/vol4_mv/compose.gdshader") as Shader
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	compose.material = _mat
	add_child(compose)
	_mat.set_shader_parameter("kind", 0)
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("clock", 0.0)
	_mat.set_shader_parameter("tex_a", _vp_a.get_texture())
	_mat.set_shader_parameter("tex_b", _vp_b.get_texture())
	_mat.set_shader_parameter("tex_curtain", _load_texture("res://tools/vol4_mv/tex/curtain.png"))
	_mat.set_shader_parameter("tex_fire", _load_texture("res://tools/vol4_mv/tex/fire.png"))
	_mat.set_shader_parameter("tex_light", _load_texture("res://tools/vol4_mv/tex/light.png"))
	_mat.set_shader_parameter("tex_glitch", _load_texture("res://tools/vol4_mv/tex/glitch.png"))
	_current_idx = 0
	if _debug_from > 0.0:
		_current_idx = _segment_index_at(_debug_from)
		_current_local_start = _segment_local_start(_current_idx)
		_elapsed = _debug_from
	_current_node = _create_segment(_current_idx)
	if _debug_from <= 0.0:
		_current_local_start = 0.0
	_vp_a.add_child(_current_node)
	_update(_elapsed)
	print("[MV] 开始：总时长 %.3f 秒 / %d 段 / %d 个转场" % [TOTAL, SEGMENTS.size(), TRANSITIONS.size()])


func _load_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		push_warning("[MV] 缺少转场素材：%s" % path)
		return null
	return load(path) as Texture2D


func _parse_debug_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--mv-from="):
			_debug_from = float(raw.substr(10))
		elif raw.begins_with("--mv-to="):
			_debug_to = float(raw.substr(8))


func _segment_index_at(t: float) -> int:
	var idx: int = 0
	for i: int in SEGMENTS.size():
		if t >= float(SEGMENTS[i].get("start", 0.0)):
			idx = i
	return idx


func _segment_local_start(idx: int) -> float:
	if idx <= 0:
		return 0.0
	var tr: Dictionary = TRANSITIONS[idx - 1]
	var at: float = float(tr.get("at", 0.0))
	var dur: float = float(tr.get("duration", 1.6))
	var align: String = str(tr.get("align", "center"))
	return at - dur * 0.5 if align == "center" else at


func _make_viewport(node_name: String) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.name = node_name
	vp.size = Vector2i(int(W), int(H))
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = true
	add_child(vp)
	# 视口底色永远为纯黑（空视口默认清屏色是灰色 0.3，会漏成屏闪）
	var base: ColorRect = ColorRect.new()
	base.name = "BlackBase"
	base.position = Vector2.ZERO
	base.size = Vector2(W, H)
	base.color = Color(0.0, 0.0, 0.0, 1.0)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_child(base)
	return vp


func _create_segment(idx: int) -> Control:
	var seg: Dictionary = SEGMENTS[idx]
	var kind: String = str(seg.get("kind", ""))
	if kind == "opening":
		return OpeningScript.new() as Control
	if kind == "image":
		var image_shot: Control = ImageShotScript.new() as Control
		image_shot.call("setup", str(seg.get("image", "")), int(seg.get("style", 0)),
			float(seg.get("duration", 20.0)), float(seg.get("zoom_span", 0.1)), seg.get("pan", [0.0, 0.0]) as Vector2)
		return image_shot
	return EndingScript.new() as Control


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _debug_to > 0.0 and _elapsed >= _debug_to:
		_done = true
		print("[MV] 调试渲染结束：elapsed=%.3f" % _elapsed)
		get_tree().quit()
		return
	if _elapsed >= TOTAL + 0.2:
		_done = true
		print("[MV] 渲染结束：elapsed=%.3f 秒（目标 %.3f）" % [_elapsed, TOTAL])
		get_tree().quit()
		return
	_update(_elapsed)


func _update(t: float) -> void:
	if _trans_active:
		_apply_transition(t)
		if t >= _trans_end - 0.0001:
			_finalize_transition()
		return
	if _current_idx + 1 < SEGMENTS.size():
		var tr: Dictionary = TRANSITIONS[_current_idx]
		var at: float = float(tr.get("at", 0.0))
		var dur: float = float(tr.get("duration", 1.6))
		var align: String = str(tr.get("align", "center"))
		var ws: float = at - dur * 0.5 if align == "center" else at - dur
		var we: float = at + dur * 0.5 if align == "center" else at
		if t >= ws and t < we:
			_begin_transition(tr, ws, we)
			_apply_transition(t)
			return
	_current_node.set_time(t - _current_local_start)
	_mat.set_shader_parameter("kind", 0)
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("clock", t)


func _begin_transition(tr: Dictionary, ws: float, we: float) -> void:
	_trans_active = true
	_trans_kind = int(tr.get("kind", 0))
	_trans_start = ws
	_trans_end = we
	_trans_to_idx = _current_idx + 1
	_trans_to_node = null
	print("[MV] 转场开始 t=%.3f kind=%d from=%d to=%d" % [ws, _trans_kind, _current_idx, _trans_to_idx])
	var align: String = str(tr.get("align", "center"))
	if align == "center":
		_trans_to_node = _create_segment(_trans_to_idx)
		_vp_b.add_child(_trans_to_node)
		_trans_to_node.set_time(0.0)
	_mat.set_shader_parameter("tex_a", _vp_a.get_texture())
	_mat.set_shader_parameter("tex_b", _vp_b.get_texture())


func _apply_transition(t: float) -> void:
	var progress: float = clampf((t - _trans_start) / maxf(0.001, _trans_end - _trans_start), 0.0, 1.0)
	_current_node.set_time(t - _current_local_start)
	if _trans_to_node != null:
		_trans_to_node.set_time(t - _trans_start)
	_mat.set_shader_parameter("kind", _trans_kind)
	_mat.set_shader_parameter("progress", progress)
	_mat.set_shader_parameter("clock", t)


func _finalize_transition() -> void:
	if _trans_to_node != null:
		# 中央对齐转场：B 段在转场开始时就开始计时 → 移到 A 并保持连续时间
		_vp_b.remove_child(_trans_to_node)
		if _current_node != null and is_instance_valid(_current_node):
			_current_node.queue_free()
		_vp_a.add_child(_trans_to_node)
		_current_node = _trans_to_node
		_current_local_start = _trans_start
	else:
		# 末端对齐（缓慢黑屏 → 结尾）：新段从边界时刻 _trans_end 开始
		var node: Control = _create_segment(_trans_to_idx)
		if _current_node != null and is_instance_valid(_current_node):
			_current_node.queue_free()
		_vp_a.add_child(node)
		_current_node = node
		_current_local_start = _trans_end
	print("[MV] 转场结束 t=%.3f to=%d node=%s" % [_elapsed, _trans_to_idx, str(_current_node)])
	_trans_to_node = null
	_current_idx = _trans_to_idx
	_trans_active = false
	_mat.set_shader_parameter("tex_a", _vp_a.get_texture())
	_mat.set_shader_parameter("tex_b", _vp_b.get_texture())
	_mat.set_shader_parameter("kind", 0)
	_mat.set_shader_parameter("progress", 0.0)
