class_name TileMapBoardBuilder
extends RefCounted
## 表现层工具：把**美术手绘的 TileMapLayer** 一次性读成 GridState。
##
## 为什么在 ui/ 而不是 core/：它认识 Node（TileMapLayer），而 core 绝不碰场景（§8.1）。
## 依赖方向是「表现层 -> 逻辑层」，合法。
##
## 读完之后，棋盘状态的**唯一所有者就是 GridState**（A-17）；
## TileMapLayer 退回成「这份状态的一张可视贴图」，不再参与任何规则判定。
##
## 已知映射（在 data 里配也好、按 source 名字也好）：
##   默认按 source 名字识别 open / passable / impassable / blocker；
##   名字缺失时退回 source id 序号（0..3 正好对应 CellKind.Type 的 0..3）。

## 用「贴图文件名」认地形：比 source 名字 / id 序号都稳（重排 source 也不会错）。
## 注意：Godot 4.7 的 TileSet **没有** get_source_name()，所以不能靠名字。
const KIND_BY_TEXTURE: Dictionary = {
	"pavedtile": CellKind.Type.OPEN,
	"gravel": CellKind.Type.PASSABLE_COVER,
	"roughhewnrock": CellKind.Type.IMPASSABLE_COVER,
	"roughstone": CellKind.Type.BLOCKER,
}


## source_id -> CellKind.Type。名字优先，名字为空时按 id 兜底。
static func source_kinds_of(layer: TileMapLayer) -> Dictionary:
	var map: Dictionary = {}
	if layer == null or layer.tile_set == null:
		return map
	# Godot 4.7 没有 get_source_id_list()，用 get_source_count() + get_source_id(index)
	for index: int in layer.tile_set.get_source_count():
		var id: int = layer.tile_set.get_source_id(index)
		var kind: int = -1
		var source: TileSetSource = layer.tile_set.get_source(id)
		if source is TileSetAtlasSource:
			var atlas: TileSetAtlasSource = source
			if atlas.texture != null:
				var base: String = atlas.texture.resource_path.get_file().get_basename().to_lower()
				if KIND_BY_TEXTURE.has(base):
					kind = int(KIND_BY_TEXTURE[base])
		# 认不出贴图时按 id 序号兜底（0..3 与 CellKind.Type 对齐）
		if kind < 0:
			kind = id if (id >= 0 and id <= CellKind.Type.BLOCKER) else CellKind.Type.OPEN
		map[id] = kind
	return map


## 读棋盘。地图画在负坐标也能正确处理（整体平移到 (0,0)）。
static func build(layer: TileMapLayer, source_kinds: Dictionary = {}) -> GridState:
	var grid: GridState = GridState.new()
	if layer == null:
		push_error("TileMapBoardBuilder: layer 为空")
		return grid
	var kinds: Dictionary = source_kinds if not source_kinds.is_empty() else source_kinds_of(layer)
	var used: Rect2i = layer.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		push_warning("TileMapBoardBuilder: 这张 TileMapLayer 上没有任何瓦片")
		return grid
	grid.set_grid_size(used.size)
	for cell: Vector2i in layer.get_used_cells():
		var src: int = layer.get_cell_source_id(cell)
		var kind: int = int(kinds.get(src, CellKind.Type.OPEN))
		grid.set_cell_kind(cell - used.position, kind)
	return grid
