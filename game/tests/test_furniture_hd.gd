extends SceneTree
## B5 家具 HD 守护测试（2026-12-31）。
##
## 口径：B5 top20 按整家具对象重组（14 个对象），每对象 N/E/S 三视图；
##   1×1 对象运行时 256×256，多格（书架 2×1 / 1×2、床 1×2 / 2×1）整件运行时每格 256；
##   MapView 按 item 映射整件 HD 贴图、scale=32/256，找不到 HD 回退旧 32 切片；
##   声明表：家具 HD 半身掩体（target 为 OPEN 练习靶）；不得按 256 像素算成 8×8。
## 所有断言在旧代码（无 HD 映射）上都会红：旧代码会按 pieces 逐片画 32 贴图。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const MAP_VIEW = preload("res://scripts/ui/battle/map_view.gd")
const BattleStyle = preload("res://scripts/ui/battle/battle_style.gd")

const MANIFEST_PATH: String = "res://tools/map_assets/b5_manifest.json"
const RUNTIME_DIR: String = "res://assets/ui/furniture_hd"
const EXPECTED_OBJECTS: Array[String] = ["african_violet", "armchair", "atwood_candles", "barrel_a", "bed", "canister_a",
	"crate_a", "crate_b", "diningchair", "house_plant", "shelf", "tableshort", "target", "water_plant"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== B5 家具 HD（N/E/S 整套 / 整件映射 / 回退） ===")
	var manifest: Dictionary = _read_json(MANIFEST_PATH)
	_check("manifest 可解析", not manifest.is_empty())
	var assets: Array = manifest.get("assets", []) as Array
	_check("对象 14 个（实际 %d：%s）" % [(manifest.get("objects", []) as Array).size(), str(manifest.get("objects", []))],
		(manifest.get("objects", []) as Array).size() == 14 and _same_strings(manifest.get("objects", []) as Array, EXPECTED_OBJECTS))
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
		# 透明底：必须有透明像素，也必须有不透明物体像素（不是全透明/全不透）。
		var transparent: int = 0
		var opaque: int = 0
		for y: int in range(0, image.get_height(), 8):
			for x: int in range(0, image.get_width(), 8):
				var a: float = image.get_pixel(x, y).a
				if a < 0.05:
					transparent += 1
				elif a > 0.95:
					opaque += 1
		if transparent == 0 or opaque == 0:
			bad_alpha.append("%s/%s(t=%d,o=%d)" % [o, v, transparent, opaque])
	_check("manifest 42 张 runtime+master 存在（缺 %d：%s）" % [missing.size(), str(missing.slice(0, 4))], missing.is_empty())
	_check("runtime 尺寸与 manifest 一致（异常 %s）" % str(bad_size), bad_size.is_empty())
	_check("runtime 透明底：有透明也有不透明像素（异常 %s）" % str(bad_alpha), bad_alpha.is_empty())
	_check("每个对象 N/E/S 三视图齐全", seen.size() == 42)

	# 声明表：HD 家具半身掩体、多格占格正确、target 仍是 OPEN 练习靶。
	var table: Dictionary = AssetDeclarations.load_table()
	var t: Dictionary = AssetDeclarations.resolve(table, RUNTIME_DIR + "/target_S.png", Vector2i(256, 256))
	_check("target HD 语义：decor / OPEN / 1×1（实际 %s/%s/%s×%s）" % [str(t.get("category", "")), str(t.get("kind", "")), str(t.get("cells_w", "")), str(t.get("cells_h", ""))],
		str(t.get("category", "")) == "decor" and str(t.get("kind", "")) == "OPEN" and int(t.get("cells_w", 0)) == 1 and int(t.get("cells_h", 0)) == 1)
	for spec: Array in [
		["armchair_N.png", 256, 256, 1, 1], ["shelf_N.png", 512, 256, 2, 1], ["shelf_E.png", 256, 512, 1, 2],
		["bed_N.png", 256, 512, 1, 2], ["bed_E.png", 512, 256, 2, 1]]:
		var name: String = str(spec[0])
		var e: Dictionary = AssetDeclarations.resolve(table, RUNTIME_DIR + "/" + name, Vector2i(int(spec[1]), int(spec[2])))
		_check("%s：half_cover / PASSABLE_COVER / %d×%d（实际 %s/%s/%s×%s）" % [name, int(spec[3]), int(spec[4]), str(e.get("category", "")), str(e.get("kind", "")), str(e.get("cells_w", "")), str(e.get("cells_h", ""))],
			str(e.get("category", "")) == "half_cover" and str(e.get("kind", "")) == "PASSABLE_COVER"
			and int(e.get("cells_w", 0)) == int(spec[3]) and int(e.get("cells_h", 0)) == int(spec[4]))

	# MapView：item → 整件 HD（1 件 sprite，scale=0.125，中心落位）；无 HD 的 item 回退旧 pieces。
	var map: Dictionary = {"id": "b5_rt", "version": 1, "size": [40, 20],
		"palette": {"terrain": ["soil"]}, "layers": {"terrain": [[[800, 0]]]}, "props": []}
	var props: Array = map["props"] as Array
	var items: Array = BattleStyle.FURNITURE_HD_VIEWS.keys()
	items.sort()
	var target_cell: Vector2i = Vector2i(-1, -1)
	for i: int in items.size():
		var item: String = str(items[i])
		# 多格/单格统一按 HD 贴图实际尺寸推 footprint（每格 256）；台球桌默认 2×3。
		var fp: Vector2i = _footprint_of(BattleStyle.furniture_hd_path(item))
		var px: int = (i % 12) * 3
		var py: int = (i / 12) * 4
		if item == "furniture:target":
			target_cell = Vector2i(px, py)
		var kind: String = "OPEN" if item == "furniture:target" else "PASSABLE_COVER"
		props.append({"item": item, "layer": "furniture", "x": px, "y": py, "w": fp.x, "h": fp.y, "kind": kind,
			"pieces": [{"file": "assets/ui/furniture/armchair_back.png", "col": 0, "row": 0}]})
	# 回退样本：map 里不在 HD 映射的 item 仍按旧 pieces 画
	props.append({"item": "furniture:bench", "layer": "furniture", "x": 30, "y": 10, "w": 1, "h": 1, "kind": "PASSABLE_COVER",
		"pieces": [{"file": "assets/ui/furniture/armchair_back.png", "col": 0, "row": 0}]})
	# 镜像样本：2×1 整件 flip_x 只翻贴图，位置仍按 footprint 中心
	props.append({"item": "furniture:shelf_back", "layer": "furniture", "x": 30, "y": 2, "w": 2, "h": 1, "kind": "PASSABLE_COVER",
		"flip_x": true, "pieces": [{"file": "assets/ui/furniture/shelf_back_r0c0.png", "col": 0, "row": 0}]})
	var md: MapData = MapData.from_dict(map)
	_check("测试地图解析干净", md.is_clean())
	var view: MapView = MAP_VIEW.new()
	get_root().add_child(view)
	_check("MapView.build 成功（HD 全映射 + 回退 + 镜像）", view.build(md) and view.errors.is_empty())
	var root: Node = view.get_node_or_null("Props")
	var count: int = root.get_child_count() if root != null else -1
	_check("Props 子节点 = 映射数(%d) + 回退 1 + 镜像 1 = %d（实际 %d）" % [items.size(), items.size() + 2, count], count == items.size() + 2)
	var hd_sprites: int = 0
	var old_sprites: int = 0
	var bad_scale: Array[String] = []
	var bad_pos: Array[String] = []
	var flipped_ok: bool = false
	if root != null:
		for child: Node in root.get_children():
			var sp: Sprite2D = child as Sprite2D
			if sp == null or sp.texture == null:
				continue
			var is_hd: bool = sp.texture.resource_path.contains("/assets/ui/furniture_hd/")
			if is_hd:
				hd_sprites += 1
				if not is_equal_approx(sp.scale.x, 0.125) or not is_equal_approx(sp.scale.y, 0.125):
					bad_scale.append(sp.texture.resource_path.get_file())
				# 中心必须落在 footprint 中心：坐标为 32 的整数倍 + 16/32 的半格补偿
				var ok_pos: bool = absf(fposmod(sp.position.x, 32.0) - 16.0) < 0.01 or absf(fposmod(sp.position.x, 32.0) - 0.0) < 0.01
				if not ok_pos:
					bad_pos.append(sp.texture.resource_path.get_file())
				if sp.flip_h and sp.texture.resource_path.ends_with("shelf_N.png"):
					flipped_ok = true
			elif sp.texture.get_width() == 32:
				old_sprites += 1
	_check("HD sprite 全部 1 件 0.125 缩放（异常 %s）" % str(bad_scale), hd_sprites == items.size() + 1 and bad_scale.is_empty())
	_check("无 HD 的 item 回退旧 32 pieces（实际旧 sprite %d）" % old_sprites, old_sprites == 1)
	_check("2×1 整件 flip_x 生效（shelf_back 镜像）", flipped_ok)
	_check("HD sprite 中心落在 footprint 中心", bad_pos.is_empty())
	# 靶子仍会被“按格擦掉”：HD target 注册在它的实际落位格（随映射数量动态记录）
	_check("HD 靶子已注册到 _prop_sprites（可被 target 销毁擦除）", target_cell.x >= 0 and view._prop_sprites.has(target_cell))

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


## 取 HD 贴图实际像素 / 256 → footprint（测试按真实资源推占格，避免手写 footprint 漂移）。
func _footprint_of(path: String) -> Vector2i:
	if path.is_empty() or not FileAccess.file_exists(path):
		return Vector2i(1, 1)
	var im: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if im == null:
		return Vector2i(1, 1)
	return Vector2i(maxi(1, im.get_width() / 256), maxi(1, im.get_height() / 256))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
