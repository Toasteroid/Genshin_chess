class_name WaterOverlay
extends Node2D
## 表现层：湖面的金色流动遮罩（地图.md：「浓度随机且具有动态流动效果的金色遮罩」）。
##
## 为什么这样做（性能）：
##   湖有 2000+ 格。逐格一个 Node2D / 每帧 queue_redraw 都会把帧时间打穿，
##   所以这里**只在 setup 时**把每行里连续的水体格合并成矩形（约 100 个），
##   流动效果全部交给 shader 的 TIME —— 运行期 CPU 一次都不重绘。
##
## 数据开关：关卡 JSON 的 "water_overlay"（false/缺省 = 本关不画）。
## 不参与任何规则判定，z_index 压在小人层（7）之下、地形之上。

const SHADER_PATH: String = "res://shaders/gold_water_flow.gdshader"
const CELL: int = BoardInteraction.CELL_SIZE
const DEFAULT_DENSITY: float = 0.55
const DEFAULT_FLOW_SPEED: float = 0.08
const DEFAULT_PATTERN_SCALE: float = 0.014

var _spans: Array[Rect2] = []
var _material: ShaderMaterial = null
var _enabled: bool = false


## 按关卡开关 + 地图水体格铺一块遮罩。map_data 为空 / 本关没开 / 没有水 → 什么都不画。
func setup(map_data: MapData, level: Dictionary) -> void:
	_enabled = false
	_spans.clear()
	if map_data == null:
		return
	# 注意：GDScript 里 Dictionary == bool 会**运行期报错**（Invalid operands），不是返回 false。
	# 所以先判类型，再读字段（缺省/false/非法一律当作"本关不开"）。
	var cfg: Variant = level.get("water_overlay", null)
	if not (cfg is Dictionary):
		return
	if not bool((cfg as Dictionary).get("enabled", true)):
		return
	var density: float = DEFAULT_DENSITY
	var speed: float = DEFAULT_FLOW_SPEED
	var scale: float = DEFAULT_PATTERN_SCALE
	if cfg is Dictionary:
		density = float((cfg as Dictionary).get("density", density))
		speed = float((cfg as Dictionary).get("flow_speed", speed))
		scale = float((cfg as Dictionary).get("pattern_scale", scale))
	_spans = collect_water_spans(map_data)
	if _spans.is_empty():
		push_warning("WaterOverlay: 地图里没有水体格，遮罩不生效")
		return
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader == null:
		push_error("WaterOverlay: 遮罩 shader 读取失败 %s" % SHADER_PATH)
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("density", density)
	_material.set_shader_parameter("flow_speed", speed)
	_material.set_shader_parameter("pattern_scale", scale)
	material = _material
	z_index = 2
	_enabled = true
	queue_redraw()
	print("[湖面] 金色遮罩：%d 个矩形段（%d 格水体）" % [_spans.size(), _cell_count()])


func _draw() -> void:
	if not _enabled:
		return
	for span: Rect2 in _spans:
		draw_rect(span, Color.WHITE, true)


func is_enabled() -> bool:
	return _enabled


func span_count() -> int:
	return _spans.size()


func spans() -> Array[Rect2]:
	return _spans.duplicate()


func has_shader() -> bool:
	return _material != null and _material.shader != null


func material_of() -> ShaderMaterial:
	return _material


func shader_param(name: String) -> Variant:
	return _material.get_shader_parameter(name) if _material != null else null


## 水体格 → 每行连续段（左闭右开像素矩形）。纯函数，供测试直接验。
static func collect_water_spans(map_data: MapData) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if map_data == null or not map_data.has_layer("terrain"):
		return out
	var cells: PackedInt32Array = map_data.decode_layer("terrain")
	var palette: Array = map_data.palette_of("terrain")
	var width: int = map_data.width
	var height: int = map_data.height
	for y: int in height:
		var start: int = -1
		for x: int in width + 1:
			var water: bool = false
			if x < width:
				var index: int = cells[y * width + x]
				if index >= 0 and index < palette.size():
					var tile_name: String = str(palette[index])
					water = tile_name == "ocean" or tile_name.begins_with("water")
			if water and start < 0:
				start = x
			elif not water and start >= 0:
				out.append(Rect2(float(start * CELL), float(y * CELL),
					float((x - start) * CELL), float(CELL)))
				start = -1
	return out


func _cell_count() -> int:
	var total: int = 0
	for span: Rect2 in _spans:
		total += int(span.size.x) / CELL
	return total
