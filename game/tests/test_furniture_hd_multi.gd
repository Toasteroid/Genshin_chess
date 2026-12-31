extends SceneTree
## B7 多格家具 HD 守护测试（2026-12-31）。
##
## 口径：B6 后剩余 14 个多格对象（含用户已批准的 doublebed 2×2）× N/E/S = 42 张；
##   运行时每格 256（2×2=512²、2×1=512×256、1×2=256×512、3×1=768×256、1×3=256×768、
##   2×3=512×768、3×2=768×512）；整件 Sprite2D scale=0.125、按 footprint 中心、注册全部格；
##   台球桌按 w/h 选 N/E/S（2×3→S、3×2→E）；无 HD 回退旧 32 pieces。
## 旧代码（无 B7 映射）上会红：doublebed/台球桌等会按旧 32 pieces 逐片画。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const MAP_VIEW = preload("res://scripts/ui/battle/map_view.gd")
const BattleStyle = preload("res://scripts/ui/battle/battle_style.gd")

const MANIFEST_PATH: String = "res://tools/map_assets/b7_manifest.json"
const RUNTIME_DIR: String = "res://assets/ui/furniture_hd"
const EXPECTED: Array[String] = ["barrel_b", "billiardstable", "bundle_a", "bundle_b", "bundle_c", "crate_c", "crate_d", "crate_e",
	"doublebed", "flatscreentelevision", "tablelong", "tablesculpting", "tablesmithingfueled", "tablestovefueled"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== B7 多格家具 HD（14 对象 × N/E/S / 整件映射 / 台球桌 footprint 选视） ===")
	var manifest: Dictionary = _read_json(MANIFEST_PATH)
	var assets: Array = manifest.get("assets", []) as Array
	_check("manifest 可解析", not manifest.is_empty())
	_check("对象 14 个（%s）" % str(manifest.get("objects", [])), (manifest.get("objects", []) as Array).size() == 14)
	_check("manifest 42 张（14 对象 × N/E/S）", assets.size() == 42)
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
		var px: Array = row.get("size", [0, 0]) as Array
		var image: Image = Image.load_from_file(ProjectSettings.globalize_path(runtime))
		if image == null or image.get_width() != int(px[0]) or image.get_height() != int(px[1]):
			bad_size.append("%s/%s" % [o, v])
			continue
		var transparent: int = 0
		var opaque: int = 0
		for y: int in range(0, image.get_height(), 16):
			for x: int in range(0, image.get_width(), 16):
				var a: float = image.get_pixel(x, y).a
				if a < 0.05:
					transparent += 1
				elif a > 0.95:
					opaque += 1
		if transparent == 0 or opaque == 0:
			bad_alpha.append("%s/%s" % [o, v])
	_check("42 张 runtime+master 存在（缺 %s）" % str(missing), missing.is_empty())
	_check("runtime 尺寸与 manifest 一致（异常 %s）" % str(bad_size), bad_size.is_empty())
	_check("透明底：有透明也有不透明（异常 %s）" % str(bad_alpha), bad_alpha.is_empty())
	_check("14 对象 N/E/S 齐全", seen.size() == 42)
	_check("多格对象集合与剩余清单一致", _same_strings(manifest.get("objects", []) as Array, EXPECTED))

	# 声明表：多格整件 footprint（不能按像素算成 8×8/12×12）
	var table: Dictionary = AssetDeclarations.load_table()
	for spec: Array in [
		["doublebed_S.png", 512, 512, 2, 2], ["tablelong_N.png", 256, 768, 1, 3], ["tablelong_E.png", 768, 256, 3, 1],
		["billiardstable_N.png", 512, 768, 2, 3], ["billiardstable_E.png", 768, 512, 3, 2],
		["bundle_a_S.png", 512, 512, 2, 2], ["flatscreentelevision_E.png", 256, 512, 1, 2],
		["barrel_b_S.png", 256, 512, 1, 2], ["crate_e_S.png", 512, 512, 2, 2]]:
		var name: String = str(spec[0])
		var e: Dictionary = AssetDeclarations.resolve(table, RUNTIME_DIR + "/" + name, Vector2i(int(spec[1]), int(spec[2])))
		_check("%s：half_cover/PASSABLE_COVER/%d×%d（实际 %s/%s/%s×%s）" % [name, int(spec[3]), int(spec[4]), str(e.get("category", "")), str(e.get("kind", "")), str(e.get("cells_w", "")), str(e.get("cells_h", ""))],
			str(e.get("category", "")) == "half_cover" and str(e.get("kind", "")) == "PASSABLE_COVER"
			and int(e.get("cells_w", 0)) == int(spec[3]) and int(e.get("cells_h", 0)) == int(spec[4]))

	# 映射：整床、电视、长桌/柜台、单视图多格；台球桌按 footprint 选视
	for pair: Array in [
		["furniture:doublebed_back", "doublebed_N.png"], ["furniture:doublebed_side", "doublebed_E.png"], ["furniture:doublebed_front", "doublebed_S.png"],
		["furniture:flatscreentelevision_back", "flatscreentelevision_N.png"], ["furniture:flatscreentelevision_side", "flatscreentelevision_E.png"], ["furniture:flatscreentelevision_front", "flatscreentelevision_S.png"],
		["furniture:tablelong_back", "tablelong_N.png"], ["furniture:tablelong_side", "tablelong_E.png"],
		["furniture:tablestovefueled_side", "tablestovefueled_E.png"], ["furniture:tablesmithingfueled_side", "tablesmithingfueled_E.png"], ["furniture:tablesculpting_side", "tablesculpting_E.png"],
		["furniture:barrel_b", "barrel_b_S.png"], ["furniture:bundle_a", "bundle_a_S.png"], ["furniture:bundle_b", "bundle_b_S.png"], ["furniture:bundle_c", "bundle_c_S.png"],
		["furniture:crate_c", "crate_c_S.png"], ["furniture:crate_d", "crate_d_S.png"], ["furniture:crate_e", "crate_e_S.png"]]:
		var path: String = BattleStyle.furniture_hd_path(str(pair[0]))
		_check("%s → %s" % [str(pair[0]), path.get_file()], path.ends_with("/" + str(pair[1])))
	_check("台球桌 2×3 → billiardstable_S", BattleStyle.furniture_hd_path("furniture:billiardstable", 2, 3).ends_with("/billiardstable_S.png"))
	_check("台球桌 3×2 → billiardstable_E", BattleStyle.furniture_hd_path("furniture:billiardstable", 3, 2).ends_with("/billiardstable_E.png"))

	# MapView：整件 scale=0.125、中心按 footprint、doublebed 注册 4 格、台球桌按 w/h 取视、旧回退
	var map: Dictionary = {"id": "b7_rt", "version": 1, "size": [44, 24],
		"palette": {"terrain": ["soil"]}, "layers": {"terrain": [[[1056, 0]]]}, "props": []}
	var props: Array = map["props"] as Array
	props.append({"item": "furniture:doublebed_back", "layer": "furniture", "x": 2, "y": 2, "w": 2, "h": 2, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/doublebed_back_r0c0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:billiardstable", "layer": "furniture", "x": 10, "y": 2, "w": 2, "h": 3, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/misc_baked/billiardstable_r0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:billiardstable", "layer": "furniture", "x": 14, "y": 2, "w": 3, "h": 2, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/misc_baked/billiardstable_r1.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:tablelong_side", "layer": "furniture", "x": 20, "y": 4, "w": 3, "h": 1, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/tablelong_side_r0c0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:flatscreentelevision_front", "layer": "furniture", "x": 26, "y": 4, "w": 2, "h": 1, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/flatscreentelevision_front_r0c0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:barrel_b", "layer": "furniture", "x": 30, "y": 2, "w": 1, "h": 2, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/misc_baked/barrel_b_r0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:bundle_a", "layer": "furniture", "x": 34, "y": 2, "w": 2, "h": 2, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/misc_baked/bundle_a_r0.png", "col": 0, "row": 0}]})
	props.append({"item": "furniture:bench", "layer": "furniture", "x": 36, "y": 14, "w": 1, "h": 1, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/armchair_back.png", "col": 0, "row": 0}]})
	var md: MapData = MapData.from_dict(map)
	_check("测试地图解析干净", md.is_clean())
	var view: MapView = MAP_VIEW.new()
	get_root().add_child(view)
	_check("MapView.build 成功", view.build(md) and view.errors.is_empty())
	var root: Node = view.get_node_or_null("Props")
	_check("Props 子节点 = 7 多格 HD + 1 旧回退（实际 %d）" % (root.get_child_count() if root != null else -1), root != null and root.get_child_count() == 8)
	var hd: int = 0
	var old: int = 0
	var billiard_views: Array[String] = []
	var doublebed_ok: bool = false
	if root != null:
		for child: Node in root.get_children():
			var sp: Sprite2D = child as Sprite2D
			if sp == null or sp.texture == null:
				continue
			if sp.texture.resource_path.contains("/assets/ui/furniture_hd/"):
				hd += 1
				var file: String = sp.texture.resource_path.get_file()
				if not is_equal_approx(sp.scale.x, 0.125) or not is_equal_approx(sp.scale.y, 0.125):
					_check("多格 HD %s scale=0.125" % file, false)
				if file.begins_with("billiardstable_"):
					billiard_views.append(file.replace("billiardstable_", "").replace(".png", ""))
				if file == "doublebed_N.png":
					# 2×2 中心 (2+1)*32,(2+1)*32 = (96,96)
					doublebed_ok = is_equal_approx(sp.position.x, 96.0) and is_equal_approx(sp.position.y, 96.0) and sp.texture.get_width() == 512
			elif sp.texture.get_width() == 32:
				old += 1
	_check("7 个多格 HD + 1 个旧 32 回退（HD=%d 旧=%d）" % [hd, old], hd == 7 and old == 1)
	billiard_views.sort()
	_check("台球桌按 footprint 选视：2×3→S、3×2→E（实际 %s）" % str(billiard_views), billiard_views == ["E", "S"])
	_check("doublebed 2×2：512×512、中心 (96,96) 按 footprint", doublebed_ok)
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]:
		_check("doublebed 已注册格 %s 到 _prop_sprites" % str(cell), view._prop_sprites.has(cell))
	_check("billiardstable 2×3 已注册 6 格（x=10..11,y=2..4）", view._prop_sprites.has(Vector2i(10, 2)) and view._prop_sprites.has(Vector2i(11, 4)))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}


func _same_strings(a: Array, b: Array[String]) -> bool:
	if a.size() != b.size():
		return false
	var list: Array[String] = []
	for x: Variant in a:
		list.append(str(x))
	list.sort()
	var want: Array[String] = b.duplicate()
	want.sort()
	return list == want


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
