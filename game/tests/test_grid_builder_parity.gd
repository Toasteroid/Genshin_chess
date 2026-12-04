extends SceneTree
## 格子构造等价性：同一组贴图/单元格输入，MapLoader 与 TileMapBoardBuilder
## 必须产出完全相同的 GridState（尺寸 + 每格 CellKind）。
## 这是「地图只提供 GridState，不改变战斗规则」的最底层守卫。

var _checks: int = 0
var _failures: int = 0

const W: int = 20
const H: int = 20
const PATHS: Array[String] = [
	"res://assets/tiles/genericfloortile.png",
	"res://assets/ui/wall/sandbags_atlas/r0c0.png",
	"res://assets/ui/wall/rock_atlas/r0c0.png",
	"res://assets/ui/wall/rockflecked_atlas_m/r0c0.png",
	"res://assets/tiles/waterdeepramp.png",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 地图构造器等价性 ===")
	# 2D 图案：五种 CellKind 交替，保证每个值都出现在网格里。
	var flat: Array[int] = []
	for y: int in H:
		for x: int in W:
			flat.append((x + y * 3) % PATHS.size())
	var map: MapData = MapData.from_dict({
		"id": "builder_parity", "version": 1, "schema_version": 1,
		"size": [W, H],
		"palette": {"terrain": PATHS},
		"layers": {"terrain": _rle_rows(flat)},
	})
	_check("MapData 校验干净（%s）" % str(map.errors), map.is_clean())
	var map_grid: GridState = MapLoader.load_grid(map)
	_check("MapLoader 产出 GridState", map_grid != null)
	if map_grid == null:
		_finish()
		return

	var layer: TileMapLayer = _make_layer()
	var tile_grid: GridState = TileMapBoardBuilder.build_layers([layer])
	layer.free()
	_check("TileMapBoardBuilder 产出 GridState", tile_grid != null)
	if tile_grid == null:
		_finish()
		return

	_check("尺寸一致（%s / %s）" % [str(map_grid.get_grid_size()), str(tile_grid.get_grid_size())],
		map_grid.get_grid_size() == tile_grid.get_grid_size())
	var mismatches: int = 0
	var first: String = ""
	for y: int in H:
		for x: int in W:
			var cell: Vector2i = Vector2i(x, y)
			var a: int = map_grid.get_cell_kind(cell)
			var b: int = tile_grid.get_cell_kind(cell)
			if a != b:
				if mismatches == 0:
					first = "%s map=%d tile=%d" % [str(cell), a, b]
				mismatches += 1
	_check("逐格 CellKind 一致（mismatches=%d %s）" % [mismatches, first], mismatches == 0)
	_finish()


func _make_layer() -> TileMapLayer:
	var tile_set: TileSet = TileSet.new()
	var source_ids: Array[int] = []
	for path: String in PATHS:
		var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
		atlas.texture = load(path) as Texture2D
		atlas.texture_region_size = Vector2i(32, 32)
		atlas.create_tile(Vector2i.ZERO)
		source_ids.append(tile_set.add_source(atlas))
	var layer: TileMapLayer = TileMapLayer.new()
	layer.tile_set = tile_set
	for y: int in H:
		for x: int in W:
			var value: int = (x + y * 3) % PATHS.size()
			layer.set_cell(Vector2i(x, y), source_ids[value], Vector2i.ZERO)
	return layer


func _rle_rows(flat: Array[int]) -> Array:
	var rows: Array = []
	for y: int in H:
		var row: Array = []
		var x: int = 0
		while x < W:
			var value: int = flat[y * W + x]
			var run: int = 1
			while x + run < W and flat[y * W + x + run] == value:
				run += 1
			row.append([run, value])
			x += run
		rows.append(row)
	return rows


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
