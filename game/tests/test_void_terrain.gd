extends SceneTree
## 镂空地形格 void（用户 2026-12-31）：透明地形贴图 + 声明表 kind=BLOCKER。
## 守护：声明表把 void.png 解析成 ground/BLOCKER（且排在通用 ground 规则之前）；
##       MapLoader 铺出来的 void 格 = BLOCKER（不可通行 + 挡视线 + 无掩体）；MapData/MapView 不报错。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 镂空地形格 void ===")
	var table: Dictionary = AssetDeclarations.load_table()
	var decl: Dictionary = AssetDeclarations.resolve(table, "res://assets/tiles/void.png", Vector2i(32, 32))
	_eq("声明表把 void.png 解析为 ground/BLOCKER", "%s/%s" % [str(decl.get("category", "")), str(decl.get("kind", ""))], "ground/BLOCKER")
	_check("void.png 存在且 32×32 全透明", _void_is_transparent())
	## 20×20：最上面一行是 void（镂空），其余 flagstone。
	var rows: Array = [[[20, 0]]]
	for _i: int in 19:
		rows.append([[20, 1]])
	var data: MapData = MapData.from_dict({
		"id": "void_probe", "version": 1, "size": [20, 20],
		"palette": {"terrain": ["void", "flagstone"]},
		"layers": {"terrain": rows},
	})
	_check("MapData 解析干净（%s）" % str(data.errors), data.is_clean())
	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 载入成功", grid != null)
	if grid != null:
		_eq("void 格 (0,0) = BLOCKER", grid.get_cell_kind(Vector2i(0, 0)), CellKind.Type.BLOCKER)
		_eq("void 格 (19,0) = BLOCKER", grid.get_cell_kind(Vector2i(19, 0)), CellKind.Type.BLOCKER)
		_eq("flagstone 格 (1,1) = OPEN", grid.get_cell_kind(Vector2i(1, 1)), CellKind.Type.OPEN)
		_check("void 格不可通行", CellKind.blocks_movement(grid.get_cell_kind(Vector2i(7, 0))))
		_check("void 格挡视线", CellKind.blocks_los(grid.get_cell_kind(Vector2i(7, 0))))
		_check("void 格不是掩体（无闪避加成）", not CellKind.is_cover(grid.get_cell_kind(Vector2i(7, 0))))
	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView 铺 void 地图成功", view.build(data))
	_check("MapView 无错误（%s）" % str(view.errors), view.errors.is_empty())
	if view.terrain_layer != null:
		_eq("地形层格数 = 400（void 也铺成透明 tile，不跳过）", view.terrain_layer.get_used_cells().size(), 400)
	_finish()


func _void_is_transparent() -> bool:
	var path: String = "res://assets/tiles/void.png"
	if not ResourceLoader.exists(path):
		return false
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return false
	var image: Image = texture.get_image()
	if image == null:
		return false
	if image.get_width() != 32 or image.get_height() != 32:
		return false
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				return false
	return true


func _eq(label: String, actual: Variant, expected: Variant) -> void:
	_checks += 1
	if actual == expected:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] %s（实际 %s，期望 %s）" % [label, str(actual), str(expected)])


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	if _failures > 0:
		print("RESULT: FAIL")
		quit(1)
	else:
		print("RESULT: PASS")
		quit(0)
