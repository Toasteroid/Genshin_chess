extends SceneTree
## B6 单格家具 HD 守护测试（2026-12-31）。
##
## 口径：B6 剩余 4 个单格对象（aquarium / aquarium_basic / chesstable / stool_side）各 N/E/S；
##   运行时 256×256，整件映射默认 S；多格 doublebed 仅出样张、未经批准不得进入运行时/映射。
## 旧代码（无 B6 HD 映射）上会红：MapView 会按 pieces 画旧 32 贴图。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const MAP_VIEW = preload("res://scripts/ui/battle/map_view.gd")
const BattleStyle = preload("res://scripts/ui/battle/battle_style.gd")

const MANIFEST_PATH: String = "res://tools/map_assets/b6_manifest.json"
const RUNTIME_DIR: String = "res://assets/ui/furniture_hd"
const EXPECTED: Array[String] = ["aquarium", "aquarium_basic", "chesstable", "stool_side"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== B6 单格家具 HD（4 对象 × N/E/S / 默认 S 映射 / 多格未接入） ===")
	var manifest: Dictionary = _read_json(MANIFEST_PATH)
	var assets: Array = manifest.get("assets", []) as Array
	_check("manifest 可解析", not manifest.is_empty())
	_check("对象 4 个（%s）" % str(manifest.get("objects", [])), (manifest.get("objects", []) as Array).size() == 4)
	_check("manifest 12 张（4 对象 × N/E/S）", assets.size() == 12)
	var missing: Array[String] = []
	var bad_size: Array[String] = []
	var bad_alpha: Array[String] = []
	var seen: Dictionary = {}
	for row_raw: Variant in assets:
		var row: Dictionary = row_raw as Dictionary
		var o: String = str(row.get("object", ""))
		var v: String = str(row.get("view", ""))
		seen["%s:%s" % [o, v]] = true
		var runtime: String = str(row.get("runtime", ""))
		var master: String = str(row.get("master", ""))
		if not FileAccess.file_exists(runtime) or not FileAccess.file_exists(master):
			missing.append("%s/%s" % [o, v])
			continue
		var image: Image = Image.load_from_file(ProjectSettings.globalize_path(runtime))
		if image == null or image.get_width() != 256 or image.get_height() != 256:
			bad_size.append("%s/%s" % [o, v])
			continue
		var transparent: int = 0
		var opaque: int = 0
		for y: int in range(0, 256, 8):
			for x: int in range(0, 256, 8):
				var a: float = image.get_pixel(x, y).a
				if a < 0.05:
					transparent += 1
				elif a > 0.95:
					opaque += 1
		if transparent == 0 or opaque == 0:
			bad_alpha.append("%s/%s" % [o, v])
	_check("12 张 runtime+master 存在（缺 %s）" % str(missing), missing.is_empty())
	_check("runtime 均 256×256（异常 %s）" % str(bad_size), bad_size.is_empty())
	_check("透明底：有透明也有不透明（异常 %s）" % str(bad_alpha), bad_alpha.is_empty())
	_check("4 对象 N/E/S 齐全", seen.size() == 12)

	var table: Dictionary = AssetDeclarations.load_table()
	for o: String in EXPECTED:
		var e: Dictionary = AssetDeclarations.resolve(table, RUNTIME_DIR + "/" + o + "_S.png", Vector2i(256, 256))
		_check("%s_S：half_cover / PASSABLE_COVER / 1×1（实际 %s/%s/%s×%s）" % [o, str(e.get("category", "")), str(e.get("kind", "")), str(e.get("cells_w", "")), str(e.get("cells_h", ""))],
			str(e.get("category", "")) == "half_cover" and str(e.get("kind", "")) == "PASSABLE_COVER"
			and int(e.get("cells_w", 0)) == 1 and int(e.get("cells_h", 0)) == 1)

	# 默认 S 映射；多格 doublebed 不得在批准前进入映射/运行时
	for item: String in ["furniture:aquarium", "furniture:aquarium_basic", "furniture:chesstable", "furniture:stool_side"]:
		var path: String = BattleStyle.furniture_hd_path(item)
		_check("%s → %s" % [item, path.get_file()], path.ends_with("/%s_S.png" % item.replace("furniture:", "")))
	# 2026-12-31 用户批准 doublebed 小样后，多格已按 B7 接入（见 test_furniture_hd_multi）；此处只守已映射。
	for pair: Array in [["furniture:doublebed_back", "doublebed_N.png"], ["furniture:doublebed_side", "doublebed_E.png"], ["furniture:doublebed_front", "doublebed_S.png"]]:
		var path2: String = BattleStyle.furniture_hd_path(str(pair[0]))
		_check("多格已批准接入：%s → %s" % [str(pair[0]), path2.get_file()], path2.ends_with("/" + str(pair[1])))

	# MapView：4 个单格各画 1 个 HD 整件（0.125）+ 1 个旧回退
	var map: Dictionary = {"id": "b6_rt", "version": 1, "size": [40, 20],
		"palette": {"terrain": ["soil"]}, "layers": {"terrain": [[[800, 0]]]}, "props": []}
	var props: Array = map["props"] as Array
	var items: Array[String] = ["furniture:aquarium", "furniture:aquarium_basic", "furniture:chesstable", "furniture:stool_side"]
	for i: int in items.size():
		props.append({"item": items[i], "layer": "furniture", "x": 2 + i * 3, "y": 4, "w": 1, "h": 1, "kind": "PASSABLE_COVER",
			"pieces": [{"file": "assets/misc_baked/aquarium_r0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:bench", "layer": "furniture", "x": 30, "y": 10, "w": 1, "h": 1, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/armchair_back.png", "col": 0, "row": 0}]})
	var md: MapData = MapData.from_dict(map)
	_check("测试地图解析干净", md.is_clean())
	var view: MapView = MAP_VIEW.new()
	get_root().add_child(view)
	_check("MapView.build 成功", view.build(md) and view.errors.is_empty())
	var root: Node = view.get_node_or_null("Props")
	_check("Props 子节点 = 4 单格 + 1 旧回退（实际 %d）" % (root.get_child_count() if root != null else -1), root != null and root.get_child_count() == 5)
	var hd: int = 0
	var old: int = 0
	if root != null:
		for child: Node in root.get_children():
			var sp: Sprite2D = child as Sprite2D
			if sp == null or sp.texture == null:
				continue
			if sp.texture.resource_path.contains("/assets/ui/furniture_hd/"):
				hd += 1
				_check("HD %s：scale=0.125、位置按格（%.0f,%.0f）" % [sp.texture.resource_path.get_file(), sp.position.x, sp.position.y],
					is_equal_approx(sp.scale.x, 0.125) and is_equal_approx(sp.scale.y, 0.125)
					and absf(fposmod(sp.position.x, 32.0) - 16.0) < 0.01 and absf(fposmod(sp.position.y, 32.0) - 16.0) < 0.01)
			elif sp.texture.get_width() == 32:
				old += 1
	_check("4 个 HD 整件 + 1 个旧 32 回退（HD=%d 旧=%d）" % [hd, old], hd == 4 and old == 1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
