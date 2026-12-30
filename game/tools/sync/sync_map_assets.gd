extends SceneTree
## 生成 data/mapgen/asset_index.json 与 tile_colors.json。
## 唯一的构造实现在 tools/sync/asset_index_builder.gd（生成器与守卫共用同一份实现）。
## 用法：godot --headless --path game -s res://tools/sync/sync_map_assets.gd
const AssetIndexBuilder = preload("res://tools/sync/asset_index_builder.gd")
const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const OUT_DIR: String = "res://data/mapgen/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var built: Dictionary = AssetIndexBuilder.build(AssetDeclarations.load_table())
	var index: Dictionary = built["index"] as Dictionary
	var colors: Dictionary = built["colors"] as Dictionary
	var f: FileAccess = FileAccess.open(OUT_DIR + "asset_index.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(index, "  "))
	f.close()
	var color_file: FileAccess = FileAccess.open(OUT_DIR + "tile_colors.json", FileAccess.WRITE)
	color_file.store_string(JSON.stringify(colors, "  "))
	color_file.close()
	var entries: Array = index.get("assets", []) as Array
	print("索引：%d 条 -> %s" % [entries.size(), OUT_DIR + "asset_index.json"])
	print("颜色：%d 条 -> %s" % [(colors.get("colors", {}) as Dictionary).size(), OUT_DIR + "tile_colors.json"])
	print("分类统计：%s" % str(index.get("counts", {})))
	quit(0)
