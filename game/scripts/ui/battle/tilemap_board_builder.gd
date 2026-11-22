class_name TileMapBoardBuilder
extends RefCounted
## 表现层工具：把**美术手绘的 TileMapLayer** 一次性读成 GridState。
##
## 为什么在 ui/ 而不是 core/：它认识 Node（TileMapLayer），而 core 绝不碰场景（§8.1）。
## 依赖方向：ui → shared，合法。
##
## 读完之后，棋盘状态的**唯一所有者就是 GridState**（A-17 / R-43）；
## TileMapLayer 退回成「这份状态的一张可视贴图」，不再参与任何规则判定。
##
## **类型与占格一律来自声明表** `data/ui/asset_declarations.json`（A-31）。
## 本文件**不硬编码**任何「贴图名 → CellKind」映射 —— 要改语义请改表，不要改这里。
##
## 多层语义：按传入顺序铺，**后面的层覆盖前面的层**（典型：Terrain 地表 → Props 物件）。
## 多格物件以**锚点（左上格）**为准向右下展开，锚点由「把那张图放进哪一格」决定。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")


## 单层读取（地表层，或兼容旧调用）。
static func build(layer: TileMapLayer, table: Dictionary = {}) -> GridState:
	return build_layers([layer], table)


## 多层读取：地表面在前、物件层在后。
static func build_layers(layers: Array, table: Dictionary = {}) -> GridState:
	var grid: GridState = GridState.new()
	var decls: Dictionary = _table_or_default(table)
	var valid: Array[TileMapLayer] = []
	for entry: Variant in layers:
		if entry is TileMapLayer:
			valid.append(entry as TileMapLayer)
	if valid.is_empty():
		push_error("TileMapBoardBuilder: 没有任何有效的 TileMapLayer")
		return grid
	var union: Rect2i = _union_rect(valid)
	if union.size.x <= 0 or union.size.y <= 0:
		push_warning("TileMapBoardBuilder: 这些 TileMapLayer 上没有任何瓦片")
		return grid
	# 多格物件只放了锚点格时，get_used_rect() 只有 1×1 —— 必须按声明把包围盒向右下撑大，
	# 否则 1×3 的长桌会被判成越界、只盖住第一格。
	union = _expand_union(valid, union, decls)
	grid.set_grid_size(union.size)
	for layer: TileMapLayer in valid:
		_stamp_layer(grid, layer, union, decls)
	return grid


## 一格上贴图的声明条目；没画 / 认不出时返回 {}。
## 认不出时**必须打日志**（禁止静默按 id 兜底 —— 声明表写错会变成静默错误）。
static func declaration_at(layer: TileMapLayer, cell: Vector2i, table: Dictionary = {}) -> Dictionary:
	if layer == null or layer.tile_set == null:
		return {}
	var source_id: int = layer.get_cell_source_id(cell)
	if source_id < 0:
		return {}
	var source: TileSetSource = layer.tile_set.get_source(source_id)
	if not (source is TileSetAtlasSource):
		push_warning("TileMapBoardBuilder: source %d 不是图集源，无法声明" % source_id)
		return {}
	var atlas: TileSetAtlasSource = source as TileSetAtlasSource
	if atlas.texture == null:
		push_warning("TileMapBoardBuilder: source %d 没有贴图" % source_id)
		return {}
	var decl: Dictionary = AssetDeclarations.resolve(
		_table_or_default(table), atlas.texture.resource_path, atlas.texture_region_size)
	if decl.is_empty():
		push_warning("TileMapBoardBuilder: 这张贴图没有声明（%s）—— 请到 data/ui/asset_declarations.json 补规则"
			% atlas.texture.resource_path)
		return {}
	var err: String = str(decl.get("error", ""))
	if not err.is_empty():
		push_error("TileMapBoardBuilder: 声明不自洽（%s）：%s" % [atlas.texture.resource_path, err])
	return decl


## source_id -> CellKind.Type，供 HUD / 诊断用。认不出的 source 记为 OPEN 并告警。
static func source_kinds_of(layer: TileMapLayer, table: Dictionary = {}) -> Dictionary:
	var map: Dictionary = {}
	if layer == null or layer.tile_set == null:
		return map
	var decls: Dictionary = _table_or_default(table)
	for index: int in layer.tile_set.get_source_count():
		var id: int = layer.tile_set.get_source_id(index)
		var source: TileSetSource = layer.tile_set.get_source(id)
		var kind: int = -1
		if source is TileSetAtlasSource:
			var atlas: TileSetAtlasSource = source
			if atlas.texture != null:
				var decl: Dictionary = AssetDeclarations.resolve(decls, atlas.texture.resource_path, atlas.texture_region_size)
				kind = CellKind.from_name(str(decl.get("kind", "")))
		if kind < 0:
			push_warning("TileMapBoardBuilder: source %d 没有声明，按 OPEN 处理" % id)
			kind = CellKind.Type.OPEN
		map[id] = kind
	return map


## 全部层的包围盒并集（各层共用同一个原点，避免「物件层自己平移」导致错位）。
static func _union_rect(layers: Array[TileMapLayer]) -> Rect2i:
	var union: Rect2i = Rect2i()
	var first: bool = true
	for layer: TileMapLayer in layers:
		var rect: Rect2i = layer.get_used_rect()
		if rect.size.x <= 0 or rect.size.y <= 0:
			continue
		if first:
			union = rect
			first = false
		else:
			union = union.merge(rect)
	return union


static func _stamp_layer(grid: GridState, layer: TileMapLayer, union: Rect2i, decls: Dictionary) -> void:
	for cell: Vector2i in layer.get_used_cells():
		var decl: Dictionary = _decl_silent(layer, cell, decls)
		if decl.is_empty():
			_push_undeclared(layer, cell)
			continue
		var kind: int = CellKind.from_name(str(decl.get("kind", "")))
		if kind < 0:
			push_error("TileMapBoardBuilder: 声明表里的 kind 认不出来：%s（规则 %s）"
				% [str(decl.get("kind", "")), str(decl.get("id", ""))])
			continue
		var origin: Vector2i = cell - union.position
		var cells_w: int = int(decl.get("cells_w", 1))
		var cells_h: int = int(decl.get("cells_h", 1))
		for dy: int in cells_h:
			for dx: int in cells_w:
				var target: Vector2i = origin + Vector2i(dx, dy)
				if target.x < 0 or target.y < 0 or target.x >= union.size.x or target.y >= union.size.y:
					push_warning("TileMapBoardBuilder: 多格物件越界（%s @ %s 偏移 %s）"
						% [str(decl.get("id", "")), cell, Vector2i(dx, dy)])
					continue
				grid.set_cell_kind(target, kind)


## 按多格声明把包围盒向右下撑大（只放锚点格时 get_used_rect() 只有 1×1）。
static func _expand_union(layers: Array[TileMapLayer], union: Rect2i, decls: Dictionary) -> Rect2i:
	var result: Rect2i = union
	for layer: TileMapLayer in layers:
		for cell: Vector2i in layer.get_used_cells():
			var decl: Dictionary = _decl_silent(layer, cell, decls)
			if decl.is_empty():
				continue
			var w: int = int(decl.get("cells_w", 1))
			var h: int = int(decl.get("cells_h", 1))
			result = result.merge(Rect2i(cell, Vector2i(maxi(w, 1), maxi(h, 1))))
	return result


## 静默解析（不打日志）：用于包围盒扩张这种「同一格会被看两遍」的场合，避免重复告警。
static func _decl_silent(layer: TileMapLayer, cell: Vector2i, decls: Dictionary) -> Dictionary:
	if layer == null or layer.tile_set == null:
		return {}
	var source_id: int = layer.get_cell_source_id(cell)
	if source_id < 0:
		return {}
	var source: TileSetSource = layer.tile_set.get_source(source_id)
	if not (source is TileSetAtlasSource):
		return {}
	var atlas: TileSetAtlasSource = source as TileSetAtlasSource
	if atlas.texture == null:
		return {}
	return AssetDeclarations.resolve(decls, atlas.texture.resource_path, atlas.texture_region_size)


static func _push_undeclared(layer: TileMapLayer, cell: Vector2i) -> void:
	var path: String = "?"
	var source_id: int = layer.get_cell_source_id(cell)
	if layer.tile_set != null and source_id >= 0:
		var source: TileSetSource = layer.tile_set.get_source(source_id)
		if source is TileSetAtlasSource and (source as TileSetAtlasSource).texture != null:
			path = (source as TileSetAtlasSource).texture.resource_path
	push_warning("TileMapBoardBuilder: 这张贴图没有声明（%s @ %s）—— 请到 data/ui/asset_declarations.json 补规则" % [path, cell])


static func _table_or_default(table: Dictionary) -> Dictionary:
	return table if not table.is_empty() else AssetDeclarations.load_table()
