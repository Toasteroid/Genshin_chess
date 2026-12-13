class_name WaterOverlay
extends Node2D
## 表现层：湖面的金色流动遮罩（地图.md：「浓度随机且具有动态流动效果的金色遮罩」）。
##
## 2026-12-13 用户口径修正：
##   · 半透明（之前整片不透明）；
##   · **湖边几格保持原样**，越往湖心金色越浓 —— 用「离岸深度」做向心渐变：
##     每格算一次 BFS 离岸距离 → 归一化成 0..1 的浓度 → 烘成一张 W×H 的小贴图，
##     shader 逐像素采样，于是渐变是连续的（不是一格一格的色块）。
##
## 性能：矩形段只在 setup 时算一次（2370 格 → 51 段），流动全在 shader 里（TIME），
##       运行期 CPU 一次都不重绘。

const SHADER_PATH: String = "res://shaders/gold_water_flow.gdshader"
const CELL: int = BoardInteraction.CELL_SIZE
const DEFAULT_DENSITY: float = 0.45
const DEFAULT_FLOW_SPEED: float = 0.08
const DEFAULT_PATTERN_SCALE: float = 0.014
## 湖边保持原样的圈数：离岸 1~2 圈的格子 alpha 仍为 0
const SHORE_RINGS: int = 2

var _spans: Array[Rect2] = []
var _material: ShaderMaterial = null
var _enabled: bool = false
## 每格离岸深度（-1 = 不是水体）
var _depth: PackedInt32Array = PackedInt32Array()
## 每格浓度 0..1（与 depth 同尺寸）
var _level: PackedFloat32Array = PackedFloat32Array()
var _map_size: Vector2i = Vector2i.ZERO
var _max_depth: int = 0
var _depth_texture: ImageTexture = null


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
	# 半透明是硬要求：把非法/过大的浓度夹在 [0, 0.85]
	density = clampf(density, 0.0, 0.85)
	_map_size = Vector2i(map_data.width, map_data.height)
	_spans = collect_water_spans(map_data)
	if _spans.is_empty():
		push_warning("WaterOverlay: 地图里没有水体格，遮罩不生效")
		return
	if not _build_depth(map_data):
		push_warning("WaterOverlay: 算不出离岸深度，遮罩不生效")
		return
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader == null:
		push_error("WaterOverlay: 遮罩 shader 读取失败 %s" % SHADER_PATH)
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("depth_tex", _depth_texture)
	_material.set_shader_parameter("map_size", Vector2(_map_size))
	_material.set_shader_parameter("cell_px", float(CELL))
	_material.set_shader_parameter("density", density)
	_material.set_shader_parameter("flow_speed", speed)
	_material.set_shader_parameter("pattern_scale", scale)
	material = _material
	position = Vector2.ZERO
	z_index = 2
	_enabled = true
	queue_redraw()
	print("[湖面] 金色遮罩：%d 段 / %d 格水体 / 最大离岸深度 %d / 浓度 %.2f" % [
		_spans.size(), _cell_count(), _max_depth, density])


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


func depth_texture() -> ImageTexture:
	return _depth_texture


func max_depth() -> int:
	return _max_depth


## 某格的离岸深度（-1 = 不是水体）。
func depth_of(cell: Vector2i) -> int:
	if _map_size == Vector2i.ZERO or cell.x < 0 or cell.y < 0 \
			or cell.x >= _map_size.x or cell.y >= _map_size.y:
		return -1
	return _depth[cell.y * _map_size.x + cell.x]


## 某格的颜色浓度 0..1（0 = 湖边保持原样，1 = 湖心最浓）。
func level_of(cell: Vector2i) -> float:
	if _map_size == Vector2i.ZERO or cell.x < 0 or cell.y < 0 \
			or cell.x >= _map_size.x or cell.y >= _map_size.y:
		return 0.0
	return _level[cell.y * _map_size.x + cell.x]


## 某格实际的不透明度（浓度 × 关卡配置的 density）。
func alpha_of(cell: Vector2i) -> float:
	if _material == null:
		return 0.0
	return level_of(cell) * float(_material.get_shader_parameter("density"))


# ---------------------------------------------------------------- 计算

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


## 算每格的离岸深度（BFS：陆地 = 0，水面逐圈 +1），再归一化成浓度贴图。
## 返回 false = 地图里没有水体格。
func _build_depth(map_data: MapData) -> bool:
	var width: int = map_data.width
	var height: int = map_data.height
	var total: int = width * height
	_depth = PackedInt32Array()
	_depth.resize(total)
	_level = PackedFloat32Array()
	_level.resize(total)
	for index: int in total:
		_depth[index] = -1
		_level[index] = 0.0
	var cells: PackedInt32Array = map_data.decode_layer("terrain")
	var palette: Array = map_data.palette_of("terrain")
	var water_cells: Array[Vector2i] = []
	for y: int in height:
		for x: int in width:
			var index: int = y * width + x
			var cell_index: int = cells[index]
			if cell_index < 0 or cell_index >= palette.size():
				continue
			var tile_name: String = str(palette[cell_index])
			if tile_name == "ocean" or tile_name.begins_with("water"):
				water_cells.append(Vector2i(x, y))
				_depth[index] = 0
	if water_cells.is_empty():
		return false
	# 多源 BFS：从「非水体格」出发不行（它们不在水里），改成从**贴着陆地的水格**起算，
	# 距离 = 离岸深度；地图边界外也算陆地。
	var frontier: Array[Vector2i] = []
	var is_water := func(cell: Vector2i) -> bool:
		if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
			return false
		return _depth[cell.y * width + cell.x] >= 0
	for water: Vector2i in water_cells:
		var touches_land: bool = false
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not bool(is_water.call(water + offset)):
				touches_land = true
				break
		if touches_land:
			_depth[water.y * width + water.x] = 1
			frontier.append(water)
	_max_depth = 1
	while not frontier.is_empty():
		var next: Array[Vector2i] = []
		for current: Vector2i in frontier:
			var current_depth: int = _depth[current.y * width + current.x]
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var neighbor: Vector2i = current + offset
				if neighbor.x < 0 or neighbor.y < 0 or neighbor.x >= width or neighbor.y >= height:
					continue
				var index: int = neighbor.y * width + neighbor.x
				if _depth[index] != 0:
					continue
				_depth[index] = current_depth + 1
				_max_depth = maxi(_max_depth, current_depth + 1)
				next.append(neighbor)
		frontier = next
	# 浓度：离岸 1~SHORE_RINGS 圈的格子仍然 0（湖边保持原样），之后平滑爬升到 1
	var span: float = maxf(1.0, float(_max_depth - SHORE_RINGS))
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y: int in height:
		for x: int in width:
			var index: int = y * width + x
			var raw_depth: int = _depth[index]
			var level: float = 0.0
			if raw_depth > SHORE_RINGS:
				level = clampf(float(raw_depth - SHORE_RINGS) / span, 0.0, 1.0)
				# 平方一下：近岸更淡、湖心更快到浓，避免"半片湖都是同一种黄"
				level = level * level
			_level[index] = level
			image.set_pixel(x, y, Color(level, level, level, 1.0))
	_depth_texture = ImageTexture.create_from_image(image)
	return true


## 矩形段覆盖的水体格数（日志/测试用）。
func _cell_count() -> int:
	var total: int = 0
	for span: Rect2 in _spans:
		total += int(span.size.x) / CELL
	return total
