extends SceneTree
## M-12/M-13：扫描地图素材目录，生成两份数据文件。
##   data/mapgen/asset_index.json  —— 素材清单（路径/尺寸/类别/CellKind），编辑器与 Godot 都读它；
##   data/mapgen/tile_colors.json  —— 地基层每张图的平均 RGB，供「色差 ≤ 60」约束使用。
## 语义来源：data/ui/asset_declarations.json（A-31），本脚本不硬编码贴图名。
const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const OUT_DIR: String = "res://data/mapgen/"
const DIRS: Array[String] = [
	"res://assets/tiles",
	"res://assets/ui/plant",
	"res://assets/ui/debris",
	"res://assets/ui/wall",
	"res://assets/ui/furniture",
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var table: Dictionary = AssetDeclarations.load_table()
	var entries: Array = []
	var colors: Dictionary = {}
	for root: String in DIRS:
		_walk(root, table, entries, colors)
	# 碎石只认烘好的三块（源图 debrisstone.png 不进清单）
	var filtered: Array = []
	for entry: Dictionary in entries:
		var path: String = str(entry["path"])
		if path.ends_with("debrisstone.png"):
			continue
		filtered.append(entry)
	var index: Dictionary = {
		"_comment": "地图素材索引（由 tools/sync_map_assets.gd 生成，勿手改）。编辑器与 Godot 共用。",
		"version": 1,
		"cell_px": 32,
		"counts": _counts(filtered),
		"assets": filtered,
	}
	var f: FileAccess = FileAccess.open(OUT_DIR + "asset_index.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(index, "  "))
	f.close()
	var color_file: FileAccess = FileAccess.open(OUT_DIR + "tile_colors.json", FileAccess.WRITE)
	color_file.store_string(JSON.stringify({"_comment": "地基层平均 RGB", "colors": colors}, "  "))
	color_file.close()
	print("索引：%d 条 -> %s" % [filtered.size(), OUT_DIR + "asset_index.json"])
	print("颜色：%d 条 -> %s" % [colors.size(), OUT_DIR + "tile_colors.json"])
	print("分类统计：%s" % str(_counts(filtered)))
	quit(0)


func _walk(dir: String, table: Dictionary, entries: Array, colors: Dictionary) -> void:
	var da: DirAccess = DirAccess.open(dir)
	if da == null:
		push_warning("目录打不开：" + dir)
		return
	da.list_dir_begin()
	var name: String = da.get_next()
	while name != "":
		if name.begins_with("."):
			name = da.get_next()
			continue
		var full: String = dir.path_join(name)
		if da.current_is_dir():
			_walk(full, table, entries, colors)
		elif name.ends_with(".png"):
			_emit(full, table, entries, colors)
		name = da.get_next()
	da.list_dir_end()


func _emit(path: String, table: Dictionary, entries: Array, colors: Dictionary) -> void:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null:
		return
	var size: Vector2i = Vector2i(image.get_width(), image.get_height())
	var decl: Dictionary = AssetDeclarations.resolve(table, path, size)
	var kind: String = str(decl.get("kind", ""))
	var category: String = str(decl.get("category", ""))
	if kind.is_empty():
		# 没有声明的（地基层/草/碎石）按目录给语义
		if path.contains("/assets/tiles/"):
			kind = "OPEN"
			category = "ground"
		elif path.contains("/assets/ui/plant/"):
			kind = "OPEN" if size.x <= 32 else "IMPASSABLE_COVER"
			category = "grass" if size.x <= 32 else "tree"
		elif path.contains("/assets/ui/debris/"):
			kind = "OPEN"
			category = "debris"
		else:
			kind = "OPEN"
			category = "unknown"
	# layer_hint：编辑器里「这个素材应该放到哪一层」——由目录与尺寸决定，不猜语义
	var hint: String = "decor"
	if path.contains("/assets/tiles/"):
		hint = "ground"
	elif path.contains("/assets/ui/plant/"):
		hint = "grass" if size.x <= 32 else "tree"
	elif path.contains("/assets/ui/debris/"):
		hint = "debris"
	elif path.contains("/assets/ui/wall/"):
		hint = "wall"
	elif path.contains("/assets/ui/furniture/"):
		hint = "furniture"
	entries.append({
		"path": path,
		"size": [size.x, size.y],
		"category": category,
		"kind": kind,
		"layer_hint": hint,
	})
	if category == "ground":
		colors[path.get_file().get_basename()] = _average_rgb(image)


func _average_rgb(image: Image) -> Array:
	var w: int = image.get_width()
	var h: int = image.get_height()
	var sum: Vector3 = Vector3.ZERO
	var count: int = 0
	for y: int in h:
		for x: int in w:
			var c: Color = image.get_pixel(x, y)
			if c.a < 0.2:
				continue
			sum += Vector3(c.r, c.g, c.b)
			count += 1
	if count == 0:
		return [0, 0, 0]
	sum /= float(count)
	return [int(round(sum.x * 255.0)), int(round(sum.y * 255.0)), int(round(sum.z * 255.0))]


func _counts(entries: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in entries:
		var key: String = str(entry["category"])
		out[key] = int(out.get(key, 0)) + 1
	return out
