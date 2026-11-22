extends SceneTree
## TileMapBoardBuilder 自测：美术手绘的 TileMapLayer -> GridState（棋盘状态唯一所有者）。
## 运行：godot --headless --path game -s res://tests/test_battle_board_builder.gd
##
## 2026-11-22 改口径（A-31 + 用户五条原则）：
##   ① **所有地表贴图都是 OPEN** —— 以前用 gravel/roughhewnrock/roughstone 冒充掩体，
##      那是素材不足时的测试手段；现在掩体/障碍一律由物件层（wall / furniture / plant）提供。
##   ② 类型与占格**全部来自声明表**，builder 不再硬编码贴图名。
##   ③ 支持多层（地表层 + 物件层），后面的层覆盖前面的层。
##   ④ 多格物件按锚点（左上）向右下展开。

const TILESET_PATH: String = "res://assets/tiles/battle_tileset.tres"
const PAVE: int = 0        # source 0 = pavedtile
const GRAVEL: int = 1      # source 1 = gravel
const ROUGHHEWN: int = 2   # source 2 = roughhewnrock
const ROUGHSTONE: int = 3  # source 3 = roughstone

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== Genshin_Chess TileMapBoardBuilder 自测 ===")
	var tileset: TileSet = load(TILESET_PATH) as TileSet
	_check("地表 TileSet 能加载", tileset != null)
	if tileset == null:
		quit(1)
		return
	_check("地表 TileSet 有 35 个源（31 张新地表 + 原 4 张）", tileset.get_source_count() == 35)
	_check("source 0..3 仍是 pavedtile/gravel/roughhewnrock/roughstone（手绘地图按 id 存数据）",
		_texture_name(tileset, PAVE) == "pavedtile.png"
		and _texture_name(tileset, GRAVEL) == "gravel.png"
		and _texture_name(tileset, ROUGHHEWN) == "roughhewnrock.png"
		and _texture_name(tileset, ROUGHSTONE) == "roughstone.png")

	_test_ground_all_open(tileset)
	_test_props_layer()
	_test_multicell_footprint()
	_test_layer_override(tileset)
	_test_negative_offset(tileset)
	_test_untouched_and_empty(tileset)
	_test_undeclared_texture()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## ① 四张老地表图现在**全是空地**（这是本轮最大的语义变更）
func _test_ground_all_open(tileset: TileSet) -> void:
	var layer: TileMapLayer = _layer(tileset)
	layer.set_cell(Vector2i(0, 0), PAVE, Vector2i.ZERO)
	layer.set_cell(Vector2i(1, 0), GRAVEL, Vector2i.ZERO)
	layer.set_cell(Vector2i(2, 0), ROUGHHEWN, Vector2i.ZERO)
	layer.set_cell(Vector2i(3, 0), ROUGHSTONE, Vector2i.ZERO)

	var grid: GridState = TileMapBoardBuilder.build(layer)
	_check("尺寸 = 4×1", grid.get_grid_size() == Vector2i(4, 1))
	for x: int in 4:
		_check("地表 %d 一律 OPEN" % x, grid.get_cell_kind(Vector2i(x, 0)) == CellKind.Type.OPEN)
	_check("地表都能走", grid.is_terrain_walkable(Vector2i(1, 0)) and grid.is_terrain_walkable(Vector2i(2, 0)))
	_check("地表都不挡视线", not grid.is_los_blocking(Vector2i(2, 0)))
	layer.free()


## ② 物件层：墙=全身掩体 / 沙袋=半身 / 岩浆墙=纯障碍
func _test_props_layer() -> void:
	var props: TileMapLayer = TileMapLayer.new()
	props.tile_set = _props_tileset()
	var wall: int = _add_atlas(props.tile_set, "res://assets/ui/wall/rock_atlas/r0c3.png", Vector2i(32, 32))
	var bags: int = _add_atlas(props.tile_set, "res://assets/ui/wall/sandbags_atlas/r0c3.png", Vector2i(32, 32))
	var lava: int = _add_atlas(props.tile_set, "res://assets/ui/wall/rockflecked_atlas_m/r0c3.png", Vector2i(32, 32))
	props.set_cell(Vector2i(0, 0), wall, Vector2i.ZERO)
	props.set_cell(Vector2i(1, 0), bags, Vector2i.ZERO)
	props.set_cell(Vector2i(2, 0), lava, Vector2i.ZERO)

	var grid: GridState = TileMapBoardBuilder.build(props)
	_check("墙 -> 不可通过掩体", grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.IMPASSABLE_COVER)
	_check("墙挡路", not grid.is_terrain_walkable(Vector2i(0, 0)))
	_check("沙袋 -> 可通过掩体", grid.get_cell_kind(Vector2i(1, 0)) == CellKind.Type.PASSABLE_COVER)
	_check("沙袋能走", grid.is_terrain_walkable(Vector2i(1, 0)))
	_check("岩浆墙 -> 纯障碍", grid.get_cell_kind(Vector2i(2, 0)) == CellKind.Type.BLOCKER)
	_check("岩浆墙挡视线", grid.is_los_blocking(Vector2i(2, 0)))
	_check("岩浆墙不算掩体（不提供闪避）", not CellKind.is_cover(CellKind.Type.BLOCKER))
	props.free()


## ③ 多格占格：锚点左上、向右下展开。
##    家具已切成 1×1 小块，项目里不再有多格素材 —— 这里用**自造声明表**跑同一段代码路径，
##    保证将来加回多格物件时（或树/大型家具）这条逻辑依然被覆盖。
func _test_multicell_footprint() -> void:
	var decls: Dictionary = _tall_table_table()
	# 64×64 的树声明成 1×2（占格 ≤ 图尺寸，自洽）：验证「多格按锚点展开」这段路径
	var props: TileMapLayer = _place_one("res://assets/ui/plant/treeoak/treeoaka.png", Vector2i(64, 64), Vector2i.ZERO)

	var grid: GridState = TileMapBoardBuilder.build(props, decls)
	_check("1×2 声明 -> 包围盒 1×2", grid.get_grid_size() == Vector2i(1, 2))
	for y: int in 2:
		_check("多格物件第 %d 格是半身掩体" % y,
			grid.get_cell_kind(Vector2i(0, y)) == CellKind.Type.PASSABLE_COVER)
	_check("多格物件两格都可走（半身掩体）", grid.is_terrain_walkable(Vector2i(0, 1)))

	var decl: Dictionary = TileMapBoardBuilder.declaration_at(props, Vector2i(0, 0), decls)
	_check("自造声明生效：cells_h = 2", int(decl.get("cells_h", 0)) == 2)
	# 反例：同样的图用**默认声明表**解析，就只有 1×1（证明多格是声明说了算，不是图说了算）
	var default_decl: Dictionary = TileMapBoardBuilder.declaration_at(props, Vector2i(0, 0))
	_check("反例：默认表里同样是 1×1", int(default_decl.get("cells_h", 0)) == 1)
	props.free()


## 自造一张只有一条规则的声明表：把 64×64 的树声明成「占 1×2」（占格 ≤ 图尺寸，自洽）。
func _tall_table_table() -> Dictionary:
	return {
		"version": 1,
		"cell_px": 32,
		"anchor": "top_left",
		"rules": [{
			"id": "tall_plant",
			"match": "res://assets/ui/plant/treeoak/treeoaka.png",
			"category": "half_cover",
			"kind": "PASSABLE_COVER",
			"footprint": {"w": 1, "h": 2},
		}],
		"exclude": [],
	}


## ④ 多层覆盖：物件层压过地表层
func _test_layer_override(tileset: TileSet) -> void:
	var ground: TileMapLayer = _layer(tileset)
	ground.set_cell(Vector2i(0, 0), PAVE, Vector2i.ZERO)
	ground.set_cell(Vector2i(1, 0), PAVE, Vector2i.ZERO)

	var props: TileMapLayer = TileMapLayer.new()
	props.tile_set = _props_tileset()
	var wall: int = _add_atlas(props.tile_set, "res://assets/ui/wall/rock_atlas/r0c3.png", Vector2i(32, 32))
	props.set_cell(Vector2i(0, 0), wall, Vector2i.ZERO)

	var grid: GridState = TileMapBoardBuilder.build_layers([ground, props])
	_check("物件层覆盖地表：墙格 = 不可通过掩体",
		grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.IMPASSABLE_COVER)
	_check("没有物件的格子仍是空地", grid.get_cell_kind(Vector2i(1, 0)) == CellKind.Type.OPEN)

	# 顺序反过来：地表压过物件（证明"后面的层赢"是可验证的规则，而不是碰巧）
	var flipped: GridState = TileMapBoardBuilder.build_layers([props, ground])
	_check("反例：层序反了就被地表覆盖成空地",
		flipped.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.OPEN)
	ground.free()
	props.free()


## ⑤ 负坐标：各层共用同一个原点
func _test_negative_offset(tileset: TileSet) -> void:
	var ground: TileMapLayer = _layer(tileset)
	ground.set_cell(Vector2i(-2, -1), PAVE, Vector2i.ZERO)
	ground.set_cell(Vector2i(0, 0), PAVE, Vector2i.ZERO)

	var props: TileMapLayer = TileMapLayer.new()
	props.tile_set = _props_tileset()
	var bags: int = _add_atlas(props.tile_set, "res://assets/ui/wall/sandbags_atlas/r0c3.png", Vector2i(32, 32))
	props.set_cell(Vector2i(0, 0), bags, Vector2i.ZERO)

	var grid: GridState = TileMapBoardBuilder.build_layers([ground, props])
	_check("负坐标地图尺寸 = 3×2", grid.get_grid_size() == Vector2i(3, 2))
	_check("物件层也按同一原点平移：(0,0) 落在 (2,1)",
		grid.get_cell_kind(Vector2i(2, 1)) == CellKind.Type.PASSABLE_COVER)
	_check("地表 (-2,-1) 落在 (0,0)",
		grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.OPEN)
	ground.free()
	props.free()


func _test_untouched_and_empty(tileset: TileSet) -> void:
	var layer: TileMapLayer = _layer(tileset)
	layer.set_cell(Vector2i(0, 0), PAVE, Vector2i.ZERO)
	layer.set_cell(Vector2i(3, 2), PAVE, Vector2i.ZERO)
	var grid: GridState = TileMapBoardBuilder.build(layer)
	_check("包围盒 = 4×3", grid.get_grid_size() == Vector2i(4, 3))
	_check("未画的格子按 OPEN 处理", grid.get_cell_kind(Vector2i(1, 1)) == CellKind.Type.OPEN)

	var empty: TileMapLayer = _layer(tileset)
	var empty_grid: GridState = TileMapBoardBuilder.build(empty)
	_check("空图不崩（尺寸仍为正）", empty_grid.get_grid_size().x > 0 and empty_grid.get_grid_size().y > 0)
	layer.free()
	empty.free()


## ⑥ 没声明的贴图必须"认不出"，不得静默当成空地放行
func _test_undeclared_texture() -> void:
	var props: TileMapLayer = TileMapLayer.new()
	props.tile_set = _props_tileset()
	var icon: int = _add_atlas(props.tile_set, "res://assets/ui/wall/sandbags_menuicon.png", Vector2i(64, 64))
	props.set_cell(Vector2i(0, 0), icon, Vector2i.ZERO)
	var decl: Dictionary = TileMapBoardBuilder.declaration_at(props, Vector2i(0, 0))
	_check("menuicon 未声明（declaration_at 返回空）", decl.is_empty())
	_check("未声明的格子不会被改成掩体",
		TileMapBoardBuilder.build(props).get_cell_kind(Vector2i(0, 0)) == CellKind.Type.OPEN)
	props.free()


# ---------- 辅助 ----------

func _layer(tileset: TileSet) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.tile_set = tileset
	return layer


func _props_tileset() -> TileSet:
	var tileset: TileSet = TileSet.new()
	tileset.tile_size = Vector2i(32, 32)
	return tileset


func _add_atlas(tileset: TileSet, path: String, region: Vector2i) -> int:
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = load(path) as Texture2D
	source.texture_region_size = region
	source.create_tile(Vector2i.ZERO)
	return tileset.add_source(source)


func _place_one(path: String, region: Vector2i, cell: Vector2i) -> TileMapLayer:
	var props: TileMapLayer = TileMapLayer.new()
	props.tile_set = _props_tileset()
	var id: int = _add_atlas(props.tile_set, path, region)
	props.set_cell(cell, id, Vector2i.ZERO)
	return props


func _texture_name(tileset: TileSet, source_id: int) -> String:
	var source: TileSetSource = tileset.get_source(source_id)
	if not (source is TileSetAtlasSource):
		return ""
	var atlas: TileSetAtlasSource = source as TileSetAtlasSource
	return atlas.texture.resource_path.get_file() if atlas.texture != null else ""


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
