extends SceneTree
## 用**真实贴图**把地图 JSON 渲染成 PNG（每格 N 像素），用于验收与文档。
## 用法：godot --headless --path game -s res://tools/render_map_textured.gd -- <地图路径> <每格像素> <输出路径>
const DEFAULT_PX: int = 12


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var map_path: String = args[0] if args.size() > 0 else "res://data/maps/fairy_village.json"
	var cell_px: int = int(args[1]) if args.size() > 1 else DEFAULT_PX
	var out_path: String = args[2] if args.size() > 2 else "user://map_textured.png"
	var data: MapData = MapData.from_json(map_path)
	if not data.is_clean():
		push_error("地图数据有误：" + str(data.errors))
		quit(1)
		return
	var terrain: PackedInt32Array = data.decode_layer("terrain")
	var palette: Array = data.palette_of("terrain")
	var grass: PackedInt32Array = data.decode_layer("grass") if data.has_layer("grass") else PackedInt32Array()
	var trees: PackedInt32Array = data.decode_layer("trees") if data.has_layer("trees") else PackedInt32Array()
	var debris: PackedInt32Array = data.decode_layer("debris") if data.has_layer("debris") else PackedInt32Array()
	var img: Image = Image.create(data.width * cell_px, data.height * cell_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.07, 0.08, 0.1))
	# 地面
	for index: int in terrain.size():
		if terrain[index] < 0:
			continue
		var tile: String = str(palette[terrain[index]])
		_blit(img, "res://assets/tiles/%s.png" % tile, index % data.width, index / data.width, cell_px, cell_px)
	# 草 / 碎石
	_blit_layer(img, grass, "res://assets/ui/plant/grass/grassa.png", data.width, cell_px, cell_px)
	_blit_layer(img, debris, "res://assets/ui/debris/debrisstone_a.png", data.width, cell_px, cell_px)
	# 树：64×64，占 2×2 视觉（格心对齐）
	for index: int in trees.size():
		if trees[index] < 0:
			continue
		var cx: int = index % data.width
		var cy: int = index / data.width
		_blit(img, "res://assets/ui/plant/treeoak/treeoaka.png", cx, cy, cell_px * 2, cell_px * 2, -cell_px / 2, -cell_px / 2)
	var abs_path: String = ProjectSettings.globalize_path(out_path)
	img.save_png(abs_path)
	print("渲染完成：%d×%d（每格 %dpx）-> %s" % [data.width, data.height, cell_px, abs_path])
	quit(0)


func _blit_layer(img: Image, cells: PackedInt32Array, texture_path: String, width: int, w: int, h: int) -> void:
	for index: int in cells.size():
		if cells[index] < 0:
			continue
		_blit(img, texture_path, index % width, index / width, w, h)


func _blit(img: Image, texture_path: String, cell_x: int, cell_y: int, w: int, h: int, offset_x: int = 0, offset_y: int = 0) -> void:
	var texture: Texture2D = load(texture_path) as Texture2D
	if texture == null:
		return
	var src: Image = texture.get_image()
	if src == null:
		return
	var scaled: Image = src.duplicate()
	scaled.resize(w, h, Image.INTERPOLATE_NEAREST)
	var at: Vector2i = Vector2i(cell_x * w + offset_x, cell_y * h + offset_y)
	img.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), at)
