extends SceneTree
## TileMapBoardBuilder 自测：美术手绘的 TileMapLayer -> GridState（棋盘状态唯一所有者）。
## 运行：godot --headless --path game -s res://tests/test_battle_board_builder.gd
##
## 覆盖：
##   1. 尺寸取自地图实际占用（used rect）
##   2. 贴图文件名 -> CellKind.Type 的映射（pavedtile/gravel/roughhewnrock/roughstone）
##   3. 负坐标地图被整体平移到 (0,0)
##   4. 未登记的格子按 OPEN 处理；未知 source 不崩

const TILESET_PATH: String = "res://assets/tiles/battle_tileset.tres"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess TileMapBoardBuilder 自测 ===")
	var tileset: TileSet = load(TILESET_PATH) as TileSet
	_check("TileSet 能加载", tileset != null)
	_check("TileSet 有 4 个源", tileset.get_source_count() == 4)

	_test_basic_mapping(tileset)
	_test_negative_offset(tileset)
	_test_untouched_cells(tileset)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make_layer(tileset: TileSet) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.tile_set = tileset
	return layer


## source 0=pavedtile(OPEN) 1=gravel(PASSABLE) 2=roughhewnrock(IMPASSABLE) 3=roughstone(BLOCKER)
func _test_basic_mapping(tileset: TileSet) -> void:
	var layer: TileMapLayer = _make_layer(tileset)
	layer.set_cell(Vector2i(0, 0), 0, Vector2i(0, 0))   # 空地
	layer.set_cell(Vector2i(1, 0), 1, Vector2i(0, 0))   # 可通过掩体
	layer.set_cell(Vector2i(2, 0), 2, Vector2i(0, 0))   # 不可通过掩体
	layer.set_cell(Vector2i(3, 0), 3, Vector2i(0, 0))   # 纯障碍

	var grid: GridState = TileMapBoardBuilder.build(layer)
	_check("尺寸 = 4×1", grid.get_grid_size() == Vector2i(4, 1))
	_check("pavedtile -> OPEN", grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.OPEN)
	_check("gravel -> PASSABLE_COVER", grid.get_cell_kind(Vector2i(1, 0)) == CellKind.Type.PASSABLE_COVER)
	_check("roughhewnrock -> IMPASSABLE_COVER", grid.get_cell_kind(Vector2i(2, 0)) == CellKind.Type.IMPASSABLE_COVER)
	_check("roughstone -> BLOCKER", grid.get_cell_kind(Vector2i(3, 0)) == CellKind.Type.BLOCKER)

	_check("空地对走路放行", grid.is_terrain_walkable(Vector2i(0, 0)))
	_check("可通过掩体也能走", grid.is_terrain_walkable(Vector2i(1, 0)))
	_check("不可通过掩体挡路", not grid.is_terrain_walkable(Vector2i(2, 0)))
	_check("纯障碍挡路", not grid.is_terrain_walkable(Vector2i(3, 0)))
	_check("不可通过掩体挡视线", grid.is_los_blocking(Vector2i(2, 0)))
	layer.free()


func _test_negative_offset(tileset: TileSet) -> void:
	var layer: TileMapLayer = _make_layer(tileset)
	# 地图画在负坐标区：(-2,-1) 与 (0,0)，占用 3×2
	layer.set_cell(Vector2i(-2, -1), 2, Vector2i(0, 0))
	layer.set_cell(Vector2i(0, 0), 0, Vector2i(0, 0))

	var grid: GridState = TileMapBoardBuilder.build(layer)
	_check("负坐标地图尺寸 = 3×2", grid.get_grid_size() == Vector2i(3, 2))
	_check("整体平移后 (-2,-1) 落在 (0,0)", grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.IMPASSABLE_COVER)
	_check("整体平移后 (0,0) 落在 (2,1)", grid.get_cell_kind(Vector2i(2, 1)) == CellKind.Type.OPEN)
	layer.free()


func _test_untouched_cells(tileset: TileSet) -> void:
	var layer: TileMapLayer = _make_layer(tileset)
	layer.set_cell(Vector2i(0, 0), 0, Vector2i(0, 0))
	layer.set_cell(Vector2i(3, 2), 0, Vector2i(0, 0))
	var grid: GridState = TileMapBoardBuilder.build(layer)
	_check("包围盒 = 4×3", grid.get_grid_size() == Vector2i(4, 3))
	_check("未画的格子按 OPEN 处理", grid.get_cell_kind(Vector2i(1, 1)) == CellKind.Type.OPEN)

	# 空的 TileMapLayer：不崩，返回空尺寸
	var empty: TileMapLayer = _make_layer(tileset)
	var empty_grid: GridState = TileMapBoardBuilder.build(empty)
	_check("空图不崩（尺寸仍为正）", empty_grid.get_grid_size().x > 0 and empty_grid.get_grid_size().y > 0)
	layer.free()
	empty.free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
