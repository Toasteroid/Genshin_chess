extends SceneTree
## 预览：把地图 JSON（地形/草/树/碎石/墙/门/家具）画成 PNG，用于肉眼看生成结果。
## 用法：godot --headless --path game -s res://tools/godot_tools/render_village_preview.gd -- <地图路径> <每格像素> <输出png>

const CELL: int = 32

var _px: int = 10
var _crop: Rect2i = Rect2i(0, 0, 0, 0)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var map_path: String = args[0] if args.size() > 0 else "res://data/maps/fairy_village.json"
	_px = int(args[1]) if args.size() > 1 else 10
	var out_path: String = args[2] if args.size() > 2 else "user://village_preview.png"
	# 可选裁剪：args[3..6] = x0 y0 x1 y1（格坐标，含端点）
	_crop = Rect2i(0, 0, 0, 0)
	if args.size() >= 7:
		_crop = Rect2i(int(args[3]), int(args[4]), int(args[5]) - int(args[3]) + 1, int(args[6]) - int(args[4]) + 1)
	var data: MapData = MapData.from_json(map_path)
	if not data.is_clean():
		push_error("地图数据有误：" + str(data.errors))
		quit(1)
		return
	var img: Image = Image.create(data.width * _px, data.height * _px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.06, 0.07))
	var terrain: PackedInt32Array = data.decode_layer("terrain")
	var palette: Array = data.palette_of("terrain")
	for index: int in terrain.size():
		if terrain[index] < 0:
			continue
		_blit(img, "res://assets/tiles/%s.png" % str(palette[terrain[index]]), index % data.width, index / data.width, _px, _px)
	_layer(img, data, "grass")
	_layer(img, data, "debris")
	if data.has_layer("trees"):
		var trees: PackedInt32Array = data.decode_layer("trees")
		var tree_palette: Array = data.palette_of("trees")
		for index: int in trees.size():
			if trees[index] < 0:
				continue
			_blit(img, _res(tree_palette[trees[index]]), index % data.width, index / data.width, _px * 2, _px * 2, -_px / 2, -_px / 2)
	if data.has_layer("walls"):
		var walls: PackedInt32Array = data.decode_layer("walls")
		var wall_palette: Array = data.palette_of("walls")
		for index: int in walls.size():
			if walls[index] < 0:
				continue
			var file: String = _res(wall_palette[walls[index]])
			var cx: int = index % data.width
			var cy: int = index / data.width
			if file.contains("/door_") and int(data.door_rotations.get(str(index), 0)) == 1:
				_blit_rotated(img, file, cx, cy)
			else:
				_blit(img, file, cx, cy, _px, _px)
	# 染色（与 MapView 同口径：45% 透明度覆盖）—— 地形染色先画，墙面染色后画
	for layer_key: String in ["terrain", "walls"]:
		var layer_tints: Dictionary = data.tints.get(layer_key, {})
		for key: Variant in layer_tints.keys():
			var cell_index: int = int(str(key))
			var hex: String = str(layer_tints[key])
			if not Color.html_is_valid(hex):
				continue
			var tint: Color = Color.html(hex)
			tint.a = 0.45
			var chip: Image = Image.create(_px, _px, false, Image.FORMAT_RGBA8)
			chip.fill(tint)
			img.blend_rect(chip, Rect2i(Vector2i.ZERO, chip.get_size()),
				Vector2i((cell_index % data.width) * _px, (cell_index / data.width) * _px))

	for entry: Dictionary in data.props:
		var ax: int = int(entry.get("x", 0))
		var ay: int = int(entry.get("y", 0))
		var pw: int = int(entry.get("w", 1))
		var ph: int = int(entry.get("h", 1))
		for piece: Variant in entry.get("pieces", []):
			if not (piece is Dictionary):
				continue
			var file: String = _res((piece as Dictionary).get("file", ""))
			if file.is_empty():
				continue
			var tex: Texture2D = load(file) as Texture2D
			if tex == null:
				continue
			if tex.get_width() > CELL or tex.get_height() > CELL:
				_blit(img, file, ax, ay, pw * _px, ph * _px)
			else:
				_blit(img, file, ax + int((piece as Dictionary).get("col", 0)), ay + int((piece as Dictionary).get("row", 0)), _px, _px)
	if _crop.size.x > 0 and _crop.size.y > 0:
		img = img.get_region(Rect2i(_crop.position * _px, _crop.size * _px))
	var abs_path: String = ProjectSettings.globalize_path(out_path) if out_path.begins_with("user://") else out_path
	img.save_png(abs_path)
	print("预览已保存：%s（%d×%d，每格 %dpx）" % [abs_path, data.width, data.height, _px])
	print("统计：props=%d 墙/门/栅栏种类=%d 竖门=%d" % [data.props.size(), data.palette_of("walls").size(), data.door_rotations.size()])
	quit(0)


func _res(name: Variant) -> String:
	var text: String = str(name)
	return text if text.begins_with("res://") else ("res://" + text)


func _layer(img: Image, data: MapData, layer: String) -> void:
	if not data.has_layer(layer):
		return
	var cells: PackedInt32Array = data.decode_layer(layer)
	var palette: Array = data.palette_of(layer)
	for index: int in cells.size():
		if cells[index] < 0:
			continue
		_blit(img, _res(palette[cells[index]]), index % data.width, index / data.width, _px, _px)


func _blit(img: Image, path: String, cx: int, cy: int, w_px: int, h_px: int, off_x: int = 0, off_y: int = 0) -> void:
	var patch: Image = _load_patch(path, w_px, h_px)
	if patch == null:
		return
	img.blend_rect(patch, Rect2i(Vector2i.ZERO, patch.get_size()), Vector2i(cx * _px + off_x, cy * _px + off_y))


func _blit_rotated(img: Image, path: String, cx: int, cy: int) -> void:
	var patch: Image = _load_patch(path, CELL, CELL)
	if patch == null:
		return
	patch.rotate_90(CLOCKWISE)
	patch.resize(_px, _px, Image.INTERPOLATE_NEAREST)
	img.blend_rect(patch, Rect2i(Vector2i.ZERO, patch.get_size()), Vector2i(cx * _px, cy * _px))


func _load_patch(path: String, w_px: int, h_px: int) -> Image:
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		push_warning("预览：贴图加载失败 " + path)
		return null
	var patch: Image = tex.get_image()
	if patch == null:
		return null
	if patch.get_format() != Image.FORMAT_RGBA8:
		patch.convert(Image.FORMAT_RGBA8)
	if patch.get_width() != w_px or patch.get_height() != h_px:
		patch.resize(maxi(1, w_px), maxi(1, h_px), Image.INTERPOLATE_NEAREST)
	return patch
