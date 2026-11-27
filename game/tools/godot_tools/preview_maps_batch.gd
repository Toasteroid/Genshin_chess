extends SceneTree
## 批量预览：把 res://data/mapgen/demo10/*.json 各画成一张 PNG（缩放到宽度 300，最近邻）。
const DIR: String = "res://data/mapgen/demo10"
const OUT_DIR: String = "user://demo10"
const TILE_COLORS: String = "res://data/mapgen/tile_colors.json"
const TARGET_W: int = 300


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var colors: Dictionary = _load_json(TILE_COLORS).get("colors", {})
	var files: Array[String] = []
	var da: DirAccess = DirAccess.open(DIR)
	if da == null:
		push_error("打不开目录 " + DIR)
		quit(1)
		return
	da.list_dir_begin()
	var name: String = da.get_next()
	while name != "":
		if name.ends_with(".json") and name != "manifest.json":
			files.append(name)
		name = da.get_next()
	da.list_dir_end()
	files.sort()
	for file_name: String in files:
		_render(DIR.path_join(file_name), colors, file_name.get_basename())
	print("共渲染 %d 张 -> %s" % [files.size(), ProjectSettings.globalize_path(OUT_DIR)])
	quit(0)


func _render(path: String, colors: Dictionary, id: String) -> void:
	var map: Dictionary = _load_json(path)
	var size: Array = map.get("size", [0, 0])
	var w: int = int(size[0])
	var h: int = int(size[1])
	var palette: Array = map.get("palette", {}).get("terrain", [])
	var layers: Dictionary = map.get("layers", {})
	var terrain: Array = _rle(w, h, layers.get("terrain", []))
	var grass: Array = _rle(w, h, layers.get("grass", []))
	var trees: Array = _rle(w, h, layers.get("trees", []))
	var debris: Array = _rle(w, h, layers.get("debris", []))
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var i: int = y * w + x
			var v: int = int(terrain[i])
			var rgb: Array = [30, 30, 30]
			if v >= 0 and v < palette.size():
				rgb = colors.get(str(palette[v]), [128, 128, 128])
			var col: Color = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
			if int(grass[i]) >= 0:
				col = col.lerp(Color8(95, 180, 75), 0.5)
			if int(debris[i]) >= 0:
				col = col.lerp(Color8(165, 155, 145), 0.75)
			if int(trees[i]) >= 0:
				col = col.lerp(Color8(15, 65, 30), 0.92)
			img.set_pixel(x, y, col)
	var scale: float = float(TARGET_W) / float(w)
	img.resize(TARGET_W, maxi(1, int(round(h * scale))), Image.INTERPOLATE_NEAREST)
	img.save_png(ProjectSettings.globalize_path(OUT_DIR.path_join(id + ".png")))


func _rle(w: int, h: int, rows: Array) -> Array:
	var out: Array = []
	out.resize(w * h)
	out.fill(-1)
	var i: int = 0
	for y: int in mini(h, rows.size()):
		for pair: Array in rows[y]:
			var count: int = int(pair[0])
			var value: int = int(pair[1])
			for k: int in count:
				if i < out.size():
					out[i] = value
				i += 1
	return out


func _load_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("打不开 " + path)
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return data if data is Dictionary else {}
