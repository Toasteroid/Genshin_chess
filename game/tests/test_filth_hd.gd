extends SceneTree
## B9 污渍 filth HD 守护测试（2026-12-31）。
##
## 口径：B9 已上场 10 个污渍（ash a/b/c、rubblea、slagbitsa、sandbagsa、bile a/b/c、liquidfuela）换成 256 HD 贴花；
##   旧 64/128 备份在 assets_map_rollback/filth/；未上场 spatter/grainy/poolsoft/rubbleslag 保持旧图；
##   MapView 的 filth 层由 MapHdLod 统一到 256 / scale 0.125（视觉仍 32×32/格）；
##   语义仍是纯装饰 OPEN / 1×1（filth 规则不变）。
## 旧代码（无 HD filth）上会红：filth 层不会有 256 tile_size / 0.125 scale；文件仍是 64/128。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const MAP_VIEW = preload("res://scripts/ui/battle/map_view.gd")
const MapHdLodClass = preload("res://scripts/ui/battle/map_hd_lod.gd")

const MANIFEST_PATH: String = "res://tools/map_assets/b9_manifest.json"
const RUNTIME_DIR: String = "res://assets/filth/"
const EXPECTED: Array[String] = ["asha", "ashb", "ashc", "rubblea", "slagbitsa", "sandbagsa", "bilea", "bileb", "bilec", "liquidfuela"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== B9 污渍 filth HD（10 个 / 256 / 品红抠像 / MapHdLod） ===")
	var manifest: Dictionary = _read_json(MANIFEST_PATH)
	var assets: Array = manifest.get("assets", []) as Array
	_check("manifest 可解析", not manifest.is_empty())
	_check("manifest 10 条（B9 已上场 10 个）", assets.size() == 10)
	var names: Array[String] = []
	var missing: Array[String] = []
	var bad_size: Array[String] = []
	var bad_alpha: Array[String] = []
	for row_raw: Variant in assets:
		var row: Dictionary = row_raw as Dictionary
		var o: String = str(row.get("object", ""))
		names.append(o)
		var runtime: String = str(row.get("runtime", ""))
		var master: String = str(row.get("master", ""))
		var old: String = str(row.get("old", ""))
		if not FileAccess.file_exists(runtime) or not FileAccess.file_exists(master) or not FileAccess.file_exists(old):
			missing.append(o)
			continue
		var image: Image = Image.load_from_file(ProjectSettings.globalize_path(runtime))
		if image == null or image.get_width() != 256 or image.get_height() != 256:
			bad_size.append(o)
			continue
		var im_master: Image = Image.load_from_file(ProjectSettings.globalize_path(master))
		if im_master == null or im_master.get_width() != 1024 or im_master.get_height() != 1024:
			bad_size.append(o + ":master")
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
			bad_alpha.append("%s(t=%d,o=%d)" % [o, transparent, opaque])
	_check("10 条 runtime(256)+master(1024)+旧备份 存在（缺 %s）" % str(missing), missing.is_empty())
	_check("runtime 均 256×256、master 均 1024×1024（异常 %s）" % str(bad_size), bad_size.is_empty())
	_check("透明底：有透明也有不透明（异常 %s）" % str(bad_alpha), bad_alpha.is_empty())
	names.sort()
	var want: Array[String] = EXPECTED.duplicate()
	want.sort()
	_check("对象集合 = B9 已上场 10 个（%s）" % str(names), names == want)

	# 旧备份是 64（liquidfuela 128）；未上场 filth 仍是旧尺寸（不误改）
	for pair: Array in [["res://assets_map_rollback/filth/ash/asha.png", 64], ["res://assets_map_rollback/filth/liquidfuel/liquidfuela.png", 128],
			["res://assets/filth/spatter/spattera.png", 64], ["res://assets/filth/poolsoft/poolsofta.png", 64]]:
		var p: String = str(pair[0])
		var im2: Image = Image.load_from_file(ProjectSettings.globalize_path(p)) if FileAccess.file_exists(p) else null
		_check("旧图保持旧尺寸 %s（%s×%s）" % [p.get_file(), str(im2.get_width()) if im2 != null else "?", str(im2.get_height()) if im2 != null else "?"],
			im2 != null and im2.get_width() == int(pair[1]))
	# 10 个 runtime 都是 256 HD（未上场不误改）
	for pair2: Array in [["res://assets/filth/ash/asha.png", 256], ["res://assets/filth/corpsebile/bileb.png", 256], ["res://assets/filth/liquidfuel/liquidfuela.png", 256]]:
		var p2: String = str(pair2[0])
		var im3: Image = Image.load_from_file(ProjectSettings.globalize_path(p2)) if FileAccess.file_exists(p2) else null
		_check("已上场换 256：%s" % p2.get_file(), im3 != null and im3.get_width() == 256 and im3.get_height() == 256)

	# 声明表：filth 仍是纯装饰 OPEN / 1×1（规则未变，能解析 256 新图）
	var table: Dictionary = AssetDeclarations.load_table()
	var decl: Dictionary = AssetDeclarations.resolve(table, RUNTIME_DIR + "ash/asha.png", Vector2i(256, 256))
	_check("filth 语义仍 decor/OPEN/1×1（%s/%s/%s×%s）" % [str(decl.get("category", "")), str(decl.get("kind", "")), str(decl.get("cells_w", "")), str(decl.get("cells_h", ""))],
		str(decl.get("category", "")) == "decor" and str(decl.get("kind", "")) == "OPEN" and int(decl.get("cells_w", 0)) == 1 and int(decl.get("cells_h", 0)) == 1)

	# MapView：filth 层含 256 HD → MapHdLod 配成 256 / scale 0.125；视觉仍是 32/格
	var map: Dictionary = {"id": "b9_filth", "version": 1, "size": [20, 20],
		"palette": {"terrain": ["soil"], "filth": ["res://assets/filth/ash/asha.png", "res://assets/filth/corpsebile/bileb.png"]},
		"layers": {"terrain": [[[400, 0]]], "filth": [[[400, 0]]]}, "props": []}
	var md: MapData = MapData.from_dict(map)
	_check("测试地图解析干净", md.is_clean())
	var view: MapView = MAP_VIEW.new()
	get_root().add_child(view)
	_check("MapView.build 成功", view.build(md) and view.errors.is_empty())
	var fl: TileMapLayer = view.filth_layer
	_check("filth 层存在", fl != null)
	_check("filth 层 tile_size=256（实际 %s）" % str(fl.tile_set.tile_size if fl != null else "?"), fl != null and fl.tile_set.tile_size == Vector2i(256, 256))
	_check("filth 层 scale=0.125（实际 %s）" % str(fl.scale if fl != null else "?"), fl != null and is_equal_approx(fl.scale.x, 0.125) and is_equal_approx(fl.scale.y, 0.125))
	_check("filth 层铺出 400 格（实际 %d）" % (fl.get_used_cells().size() if fl != null else -1), fl != null and fl.get_used_cells().size() == 400)
	_check("filth 已启用 MapHdLod 过滤（LINEAR_WITH_MIPMAPS）", fl != null and fl.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)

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
