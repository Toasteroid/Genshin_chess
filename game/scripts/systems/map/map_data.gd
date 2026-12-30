class_name MapData
extends RefCounted
## 逻辑层：大地图数据（JSON）的**纯解析结果**（任务清单 M-32）。
##
## 职责边界：
##   只认识「尺寸 / 调色板 / 各层 RLE」，不碰 Node、不碰 TileMapLayer、不碰渲染（§8.1）。
##   校验失败时**收集错误**（validate()），由调用方决定是报错还是拒绝载入 —— 不静默吞掉。
##
## 数据格式（v1，见 doc/大地图部分专题/大地图开发任务清单.md §6）：
##   { id, version, size:[w,h], seed, palette:{layer:[名字...]}, layers:{layer:[[count,value],...] } }

const VALID_LAYERS: Array[String] = ["terrain", "grass", "trees", "debris", "walls", "filth"]

## 「这一格是水面吗」的**唯一**判据（湖面金色遮罩 / 水面底图都用它）。
## 以前 MapView 与 WaterOverlay 各写了一版 tile == ocean or begins_with(water)，
## 改调色板命名时只改一处就会半新半旧（AGENTS §15.5 判例表「水面格」）。
static func is_water_tile(tile_name: String) -> bool:
	return tile_name == "ocean" or tile_name.begins_with("water")

var id: String = ""
var version: int = 1
## 编辑器单文件契约版本（1=旧地图，2=带家具逻辑字段的单文件；>2 拒绝）
var schema_version: int = 1
var width: int = 0
var height: int = 0
var seed: int = 0
## layer -> Array[String]
var palette: Dictionary = {}
## layer -> Array（每行是 [count, value] 对）
var layers: Dictionary = {}
## terrain 层解码缓存（terrain_name_at 用；只读，不参与存档）
var _terrain_decoded: PackedInt32Array = PackedInt32Array()
var options: Dictionary = {}
## 家具/门等道具（编辑器导出）：{item, layer, x, y, tint?, flip_x?, flip_y?, pieces:[{file,col,row}]}
var props: Array = []
## 手绘层的染色：{ walls: { "格下标": "#rrggbb" } }
var tints: Dictionary = {}
## 门旋转：{ "格下标": 1 }（0/缺省=横向，1=纵向）
var door_rotations: Dictionary = {}
## 解析/校验过程中积累的错误（空 = 干净）
var errors: Array[String] = []


static func from_json(path: String) -> MapData:
	if not FileAccess.file_exists(path):
		var bad: MapData = MapData.new()
		bad.errors.append("文件不存在：%s" % path)
		return bad
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		var bad2: MapData = MapData.new()
		bad2.errors.append("打不开：%s" % path)
		return bad2
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is not Dictionary:
		var bad3: MapData = MapData.new()
		bad3.errors.append("不是合法 JSON 对象：%s" % path)
		return bad3
	return from_dict(parsed as Dictionary)


static func from_dict(data: Dictionary) -> MapData:
	var out: MapData = MapData.new()
	out.id = str(data.get("id", ""))
	out.version = int(data.get("version", 1))
	var size: Array = data.get("size", [])
	if size.size() != 2:
		out.errors.append("size 必须是 [宽, 高]")
	else:
		out.width = int(size[0])
		out.height = int(size[1])
	out.seed = int(data.get("seed", 0))
	out.schema_version = int(data.get("schema_version", 1))
	out.options = data.get("options", {}) if data.get("options", {}) is Dictionary else {}
	var raw_palette: Variant = data.get("palette", {})
	if raw_palette is Dictionary:
		for key: Variant in (raw_palette as Dictionary).keys():
			var names: Array = (raw_palette as Dictionary)[key]
			var clean: Array[String] = []
			for entry: Variant in names:
				clean.append(str(entry))
			out.palette[str(key)] = clean
	var raw_layers: Variant = data.get("layers", {})
	if raw_layers is Dictionary:
		for key: Variant in (raw_layers as Dictionary).keys():
			out.layers[str(key)] = (raw_layers as Dictionary)[key]
	var raw_props: Variant = data.get("props", [])
	if raw_props is Array:
		for entry: Variant in (raw_props as Array):
			if entry is Dictionary:
				out.props.append(entry)
			else:
				out.errors.append("props 条目不是对象")
	var raw_tints: Variant = data.get("tints", {})
	if raw_tints is Dictionary:
		out.tints = (raw_tints as Dictionary).duplicate(true)
	var raw_door_rotations: Variant = data.get("door_rotations", {})
	if raw_door_rotations is Dictionary:
		for key: Variant in (raw_door_rotations as Dictionary).keys():
			out.door_rotations[str(key)] = int((raw_door_rotations as Dictionary)[key])
	out._validate()
	return out


## 解码某一层为「每格一个 palette 下标（-1 = 空）」的数组。
## 长度不对会记错误并返回空数组（调用方必须检查 is_empty()）。
func decode_layer(layer_name: String) -> PackedInt32Array:
	var rows: Variant = layers.get(layer_name, [])
	if not (rows is Array):
		errors.append("层 %s 不是数组" % layer_name)
		return PackedInt32Array()
	var total: int = width * height
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(total)
	out.fill(-1)
	var index: int = 0
	for row: Variant in (rows as Array):
		if not (row is Array):
			errors.append("层 %s 的某一行不是数组" % layer_name)
			return PackedInt32Array()
		for pair: Variant in (row as Array):
			if not (pair is Array) or (pair as Array).size() != 2:
				errors.append("层 %s 的 RLE 项不是 [数, 值]" % layer_name)
				return PackedInt32Array()
			var count: int = int((pair as Array)[0])
			var value: int = int((pair as Array)[1])
			if count < 0 or index + count > total:
				errors.append("层 %s 的 RLE 溢出（index=%d count=%d 总格=%d）" % [layer_name, index, count, total])
				return PackedInt32Array()
			for i: int in count:
				out[index + i] = value
			index += count
	if index != total:
		errors.append("层 %s 解码后格数 %d != %d" % [layer_name, index, total])
		return PackedInt32Array()
	return out


func palette_of(layer_name: String) -> Array:
	var names: Variant = palette.get(layer_name, [])
	return names if names is Array else []


## 某格的地形贴图名（terrain 层；越界/空格返回空串）。
## 只读查询：脚底抹油（浅水/沙地）这类「按地形判断」的规则统一走这里。
func terrain_name_at(cell: Vector2i) -> String:
	if _terrain_decoded.is_empty():
		_terrain_decoded = decode_layer("terrain")
	if width <= 0 or height <= 0 or _terrain_decoded.is_empty():
		return ""
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return ""
	var index: int = cell.y * width + cell.x
	if index < 0 or index >= _terrain_decoded.size():
		return ""
	var value: int = _terrain_decoded[index]
	var names: Array = palette_of("terrain")
	if value < 0 or value >= names.size():
		return ""
	return str(names[value])


func has_layer(layer_name: String) -> bool:
	return layers.has(layer_name)


func _validate() -> void:
	if width <= 0 or height <= 0:
		errors.append("尺寸非法：%d×%d" % [width, height])
	elif width < 20 or height < 20:
		errors.append("尺寸过小（<20）：%d×%d" % [width, height])
	if version != 1:
		errors.append("不支持的版本：%d" % version)
	if schema_version < 1 or schema_version > 2:
		errors.append("不支持的单文件 schema_version：%d" % schema_version)
	for layer_name: String in layers.keys():
		if not VALID_LAYERS.has(layer_name):
			errors.append("未知的层：%s" % layer_name)
	var total_cells: int = width * height
	for key: Variant in door_rotations.keys():
		var index: int = int(str(key))
		var rotation: int = int(door_rotations[key])
		if index < 0 or index >= total_cells:
			errors.append("door_rotations 下标越界：%s" % str(key))
		elif rotation < 0 or rotation > 1:
			errors.append("door_rotations 旋转只能是 0/1：%s=%d" % [str(key), rotation])
	for layer_name: String in VALID_LAYERS:
		if not layers.has(layer_name):
			continue
		var names: Array = palette_of(layer_name)
		if names.is_empty():
			errors.append("层 %s 缺少 palette" % layer_name)
			continue
		var decoded: PackedInt32Array = decode_layer(layer_name)
		if decoded.is_empty():
			continue   # decode_layer 已经记下原因
		var out_of_range: int = 0
		for value: int in decoded:
			if value < -1 or value >= names.size():
				out_of_range += 1
		if out_of_range > 0:
			errors.append("层 %s 有 %d 格引用了越界的 palette 下标" % [layer_name, out_of_range])


func is_clean() -> bool:
	return errors.is_empty()


func summary() -> String:
	var parts: Array[String] = []
	for layer_name: String in VALID_LAYERS:
		if layers.has(layer_name):
			parts.append("%s:%d种" % [layer_name, palette_of(layer_name).size()])
	return "%s %d×%d seed=%d [%s]" % [id, width, height, seed, ", ".join(parts)]
