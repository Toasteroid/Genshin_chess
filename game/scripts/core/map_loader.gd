class_name MapLoader
extends RefCounted
## 逻辑层：把 `MapData` 变成 `GridState`（任务清单 M-33）。
##
## 职责边界：
##   只产出**逻辑状态**（格子类型 + 尺寸）。视觉（TileMapLayer/贴图）由 ui 层的 MapView 负责。
##   贴图名 → CellKind 一律走 `data/ui/asset_declarations.json`（A-31），这里不硬编码任何贴图语义。
##
## 树的特殊口径（用户 2026-11-24 / Q-1）：64×64 的树**逻辑只占 1 格**，
##   即数据里那一格标全身掩体；视觉上 2×2 溢出由渲染层处理，不影响判定。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const TILE_DIR: String = "res://assets/tiles/"


## 载入一张地图。失败返回 null，并把原因 push_error（不静默）。
static func load_grid(data: MapData, decl_table: Dictionary = {}) -> GridState:
	if data == null:
		push_error("MapLoader: data 为 null")
		return null
	if not data.is_clean():
		push_error("MapLoader: 地图数据有 %d 个问题：%s" % [data.errors.size(), ", ".join(data.errors)])
		return null
	var table: Dictionary = decl_table if not decl_table.is_empty() else AssetDeclarations.load_table()
	var terrain: PackedInt32Array = data.decode_layer("terrain")
	if terrain.is_empty():
		push_error("MapLoader: terrain 层解码失败：%s" % ", ".join(data.errors))
		return null
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(data.width, data.height))
	var palette: Array = data.palette_of("terrain")
	# 关键性能点：按 **palette 下标**缓存 kind，只解析一次（逐格调 resolve() 会让 220×180 卡 266ms）
	var kinds_by_value: Array[int] = []
	kinds_by_value.resize(palette.size())
	for value: int in palette.size():
		kinds_by_value[value] = _kind_of_tile(str(palette[value]), table)
	for index: int in terrain.size():
		var value: int = terrain[index]
		if value < 0:
			continue
		grid.set_cell_kind(Vector2i(index % data.width, index / data.width), kinds_by_value[value])
	# 树：只标锚点格（1 格全身掩体）
	var trees: PackedInt32Array = data.decode_layer("trees") if data.has_layer("trees") else PackedInt32Array()
	for index: int in trees.size():
		if trees[index] < 0:
			continue
		grid.set_cell_kind(Vector2i(index % data.width, index / data.width), CellKind.Type.IMPASSABLE_COVER)
	return grid


## 贴图名 → CellKind：先按 tiles 目录解析声明表；认不出时告警并退回 OPEN。
static func _kind_of_tile(tile_name: String, table: Dictionary) -> int:
	var path: String = TILE_DIR + tile_name + ".png"
	var entry: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(32, 32))
	var kind_name: String = str(entry.get("kind", ""))
	if kind_name.is_empty():
		push_warning("MapLoader: 认不出贴图语义 %s，按 OPEN 处理（请检查 asset_declarations.json）" % tile_name)
		return CellKind.Type.OPEN
	return CellKind.from_name(kind_name)
