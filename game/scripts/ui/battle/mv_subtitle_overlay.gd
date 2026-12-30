class_name MvSubtitleOverlay
extends Control
## 结尾 MV 的中英双语台词字幕层（不烘进视频；与视频开始同一时刻按时间轴叠加）。
## 数据来自剧本 video 动作的 subtitles 数组（[{from,to,cn,en}]，单位秒，MV 绝对时间）。
## 每条台词一张烘焙好的字幕条贴图（res://assets/video/subtitles/sub_XX.png，带血迹/铁锈/金色阳光底版），
## 入场 = 金线横扫显形 + 轻微扭曲；退场 = 火焰燃尽（shader: res://shaders/mv_subtitle_fx.gdshader）。
## 只负责表现；无任何战斗/剧本逻辑。

const CARD_DIR: String = "res://assets/video/subtitles/"
const SHADER_PATH: String = "res://shaders/mv_subtitle_fx.gdshader"
const CARD_W: float = 1600.0
const CARD_H: float = 230.0
const BOTTOM_MARGIN: float = 54.0
## 入场显形时长 / 退场燃尽时长（秒）；两条台词首尾相接，前一条在 to 前烧尽、后一条在 from 准时显形。
const REVEAL_SECONDS: float = 0.45
const BURN_SECONDS: float = 0.55
const SHADER_PARAM_TIME: StringName = &"time_sec"

var _lines: Array = []
var _card: TextureRect = null
var _material: ShaderMaterial = null
var _textures: Dictionary = {}
var _active: int = -1
var _reveal: float = 0.0
var _burn: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_card()


func _build_card() -> void:
	if _card != null:
		return
	_card = TextureRect.new()
	_card.name = "SubtitleCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card.stretch_mode = TextureRect.STRETCH_SCALE
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.offset_left = -CARD_W * 0.5
	_card.offset_right = CARD_W * 0.5
	_card.offset_top = -(BOTTOM_MARGIN + CARD_H)
	_card.offset_bottom = -BOTTOM_MARGIN
	_card.visible = false
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader != null:
		_material = ShaderMaterial.new()
		_material.shader = shader
		_card.material = _material
	else:
		push_warning("MvSubtitleOverlay: 字幕特效 shader 加载失败：%s" % SHADER_PATH)
	add_child(_card)


## 绑定字幕数据（[{from,to,cn,en}]）。非对象/缺字段的条目直接忽略（剧本端口已校验）。
func setup(lines: Array) -> void:
	_lines = []
	for raw: Variant in lines:
		if not (raw is Dictionary):
			continue
		var item: Dictionary = raw as Dictionary
		var from_t: float = float(item.get("from", -1.0))
		var to_t: float = float(item.get("to", -1.0))
		if from_t < 0.0 or to_t <= from_t:
			continue
		_lines.append({"from": from_t, "to": to_t, "cn": str(item.get("cn", "")), "en": str(item.get("en", ""))})
	_build_card()
	if _lines.is_empty():
		if _card != null:
			_card.visible = false
		_active = -1
		return
	update_time(0.0)


func line_count() -> int:
	return _lines.size()


func active_index() -> int:
	return _active


func reveal_progress() -> float:
	return _reveal


func burn_progress() -> float:
	return _burn


func texture_path_of(index: int) -> String:
	return CARD_DIR + "sub_%02d.png" % (index + 1)


## 某一时刻 t（距视频开始的秒数）应当显示哪条台词以及入场/退场进度。
## 纯计算，不触碰节点（测试可直接调用）。
func state_at(t: float) -> Dictionary:
	for i: int in _lines.size():
		var line: Dictionary = _lines[i] as Dictionary
		var from_t: float = float(line["from"])
		var to_t: float = float(line["to"])
		if t < from_t or t >= to_t:
			continue
		var reveal: float = clampf((t - from_t) / REVEAL_SECONDS, 0.0, 1.0)
		var burn: float = clampf((t - (to_t - BURN_SECONDS)) / BURN_SECONDS, 0.0, 1.0)
		return {"index": i, "visible": true, "reveal": reveal, "burn": burn, "texture": texture_path_of(i)}
	return {"index": -1, "visible": false, "reveal": 0.0, "burn": 0.0, "texture": ""}


## 由播放器逐帧调用：按视频已经播放的秒数刷新字幕。
func update_time(t: float) -> void:
	_build_card()
	var state: Dictionary = state_at(t)
	_active = int(state["index"])
	_reveal = float(state["reveal"])
	_burn = float(state["burn"])
	if _card == null:
		return
	if _active < 0:
		_card.visible = false
		return
	var path: String = str(state["texture"])
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	var tex: Texture2D = _textures.get(path, null) as Texture2D
	_card.texture = tex
	_card.visible = tex != null
	if _material != null:
		_material.set_shader_parameter("reveal", _reveal)
		_material.set_shader_parameter("burn", _burn)
		_material.set_shader_parameter(SHADER_PARAM_TIME, t)
