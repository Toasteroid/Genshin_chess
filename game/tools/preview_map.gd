extends SceneTree
## 预览：把地图 JSON 画成 PNG（1 像素 = 1 格），用于肉眼验收生成结果。
## 用法：godot --headless --path game -s res://tools/preview_map.gd -- <地图路径>
const TILE_COLORS: String = "res://data/mapgen/tile_colors.json"
const DEFAULT_MAP: String = "res://data/mapgen/sample_map.json"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var map_path: String = args[0] if args.size() > 0 else DEFAULT_MAP
	var colors: Dictionary = _load_json(TILE_COLORS).get("colors", {})
	var map: Dictionary = _load_json(map_path)
	var size: Array = map.get("size", [0, 0])
	var w: int = int(size[0])
	var h: int = int(size[1])
	var palette: Array = map.get("palette", {}).get("terrain", [])
	var layers: Dictionary = map.get("layers", {})
	# 一次性解码所有层（逐格解码会 O(n²) 卡死）
	var terrain: Array = _rle(w, h, layers.get("terrain", []))
	var grass: Array = _rle(w, h, layers.get("grass", []))
	var trees: Array = _rle(w, h, layers.get("trees", []))
	var debris: Array = _rle(w, h, layers.get("debris", []))
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var i: int = y * w + x
			var v: int = int(terrain[i])
			var rgb: Array = [40, 40, 40]
			if v >= 0 and v < palette.size():
				rgb = colors.get(str(palette[v]), [128, 128, 128])
			var col: Color = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
			if int(grass[i]) >= 0:
				col = col.lerp(Color8(90, 175, 70), 0.55)
			if int(debris[i]) >= 0:
				col = col.lerp(Color8(160, 150, 140), 0.75)
			if int(trees[i]) >= 0:
				col = col.lerp(Color8(20, 70, 30), 0.9)
			img.set_pixel(x, y, col)
	var out_path: String = "user://map_preview.png"
	img.save_png(ProjectSettings.globalize_path(out_path))
	print("预览已保存：%s（%d×%d）" % [ProjectSettings.globalize_path(out_path), w, h])
	print("地形贴图种类：%d" % palette.size())
	quit(0)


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
