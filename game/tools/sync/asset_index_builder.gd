extends RefCounted
## 地图素材索引的**唯一**构造实现（原在 tools/sync/sync_map_assets.gd 里内联）。
##
## 位置：放在 tools/sync/ 而不是 scripts/systems/ —— 它要扫 res://assets/ui/… 这些编辑器素材目录，
## 而 ARCH_GUARD 1c 规定 core/systems 不得持有 UI 素材路径（素材索引是地图编辑器工具链的产物契约，不是游戏逻辑）。
##
## 为什么单独成类（2026-12-31）：以前索引只由工具脚本内联生成、没有守卫断言它和
## `asset_declarations.json` + 素材树一致 —— 声明表改过（门的语义改成 kind=IMPASSABLE_COVER + door:true）
## 而索引没有重生成，生成了「过期索引」并被编辑器当成真相用了很久（见 REGRESSIONS 四十三）。
## 现在：生成器（tools/sync/sync_map_assets.gd）与守卫（tests/test_asset_index_fresh.gd）**共用这一份实现**，
## 守卫重新算一遍并与仓库里的 asset_index.json / tile_colors.json 逐字比对 → 过期立刻红。
##
## 语义来源：`res://data/ui/asset_declarations.json`（AssetDeclarations.resolve）。
## 这里**只物化**，不发明语义：声明表给什么字段就带什么字段（category / kind / door / 占地 / overflow）。
## layer_hint（编辑器里的「放哪一层」）由素材所在目录与像素尺寸推导 —— 这是页签归属，不是格子语义。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")

const DIRS: Array[String] = [
	"res://assets/tiles",
	"res://assets/ui/plant",
	"res://assets/ui/debris",
	"res://assets/ui/wall",
	"res://assets/ui/furniture",
	"res://assets/ui/furniture_hd",
]


## 构造索引与色表。返回 {"index": Dictionary, "colors": Dictionary}。
## 两份结构都带 _comment / version，与旧格式兼容（只多出 door / cells_w / cells_h / overflow 字段）。
static func build(table: Dictionary) -> Dictionary:
	var entries: Array = []
	var colors: Dictionary = {}
	for root: String in DIRS:
		_walk(root, table, entries, colors)
	# 碎石只认烘好的三块（源图 debrisstone.png 不进清单）
	var filtered: Array = []
	for entry: Dictionary in entries:
		if str(entry["path"]).ends_with("debrisstone.png"):
			continue
		filtered.append(entry)
	var index: Dictionary = {
		"_comment": "地图素材索引（由 tools/sync/sync_map_assets.gd 生成，勿手改）。编辑器与 Godot 共用。",
		"version": 1,
		"cell_px": 32,
		"counts": _counts(filtered),
		"assets": filtered,
	}
	var color_file: Dictionary = {"_comment": "地基层平均 RGB", "colors": colors}
	return {"index": index, "colors": color_file}


static func _walk(dir: String, table: Dictionary, entries: Array, colors: Dictionary) -> void:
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


static func _emit(path: String, table: Dictionary, entries: Array, colors: Dictionary) -> void:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null:
		return
	var size: Vector2i = Vector2i(image.get_width(), image.get_height())
	var decl: Dictionary = AssetDeclarations.resolve(table, path, size)
	var kind: String = str(decl.get("kind", ""))
	var category: String = str(decl.get("category", ""))
	if kind.is_empty():
		# 未声明的素材：按目录兜底（test_asset_declarations 会保证「未声明 = 0」，这里只是不静默丢条目）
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
	# layer_hint：编辑器里「这个素材应该放到哪一层」——由目录与声明表语义决定。
	# P2 起草/树有 HD 256/512，不能再按「像素 > 32 就是树」判断；用声明的 category/overflow。
	var hint: String = "decor"
	if path.contains("/assets/tiles/"):
		hint = "ground"
	elif path.contains("/assets/ui/plant/"):
		hint = "tree" if (category == "full_cover" or str(decl.get("overflow", "")) == "up") else "grass"
	elif path.contains("/assets/ui/debris/"):
		hint = "debris"
	elif path.contains("/assets/ui/wall/"):
		hint = "wall"
	elif path.contains("/assets/ui/furniture_hd/"):
		hint = "furniture_hd"
	elif path.contains("/assets/ui/furniture/"):
		hint = "furniture"
	# 声明表的语义字段**全部物化**（含 door —— 以前这里只写 5 个字段把 door 丢了，
	# 编辑器只好拿 kind==OPEN 当「门」的代理，声明改成 IMPASSABLE_COVER 后这条代理就失效了）。
	entries.append({
		"path": path,
		"size": [size.x, size.y],
		"category": category,
		"kind": kind,
		"door": bool(decl.get("door", false)),
		"cells_w": int(decl.get("cells_w", maxi(1, size.x / AssetDeclarations.cell_px(table)))),
		"cells_h": int(decl.get("cells_h", maxi(1, size.y / AssetDeclarations.cell_px(table)))),
		"overflow": str(decl.get("overflow", "none")),
		"layer_hint": hint,
	})
	if category == "ground":
		colors[path.get_file().get_basename()] = _average_rgb(image)


static func _average_rgb(image: Image) -> Array:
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


static func _counts(entries: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in entries:
		var key: String = str(entry["category"])
		out[key] = int(out.get(key, 0)) + 1
	return out
