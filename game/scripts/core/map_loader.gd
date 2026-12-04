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
	var semantic_errors: Array[String] = _validate_semantics(data, table)
	if not semantic_errors.is_empty():
		for message: String in semantic_errors:
			push_error("MapLoader: " + message)
		return null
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
	# 树：树数据格就是逻辑格（1 格全身掩体）；64×64 视觉由 MapView 以“根在格底、
	# 树冠向上溢出”的方式渲染，不能把 64px 数据格误当成 2×2 逻辑格。
	var trees: PackedInt32Array = data.decode_layer("trees") if data.has_layer("trees") else PackedInt32Array()
	for index: int in trees.size():
		if trees[index] < 0:
			continue
		grid.set_cell_kind(Vector2i(index % data.width, index / data.width), CellKind.Type.IMPASSABLE_COVER)
	# 墙/门：kind 来自声明表；门额外登记到 GridState 的门状态表
	if data.has_layer("walls"):
		var walls: PackedInt32Array = data.decode_layer("walls")
		var wall_palette: Array = data.palette_of("walls")
		var wall_kinds: Array[int] = []
		var door_flags: Array[bool] = []
		wall_kinds.resize(wall_palette.size())
		door_flags.resize(wall_palette.size())
		for value: int in wall_palette.size():
			var entry: Dictionary = AssetDeclarations.resolve(table, str(wall_palette[value]), Vector2i(32, 32))
			wall_kinds[value] = CellKind.from_name(str(entry.get("kind", "")))
			if wall_kinds[value] < 0:
				push_error("MapLoader: 墙 kind 非法：%s（%s）" % [str(wall_palette[value]), str(entry.get("kind", ""))])
				wall_kinds[value] = CellKind.Type.OPEN
			door_flags[value] = bool(entry.get("door", false))
		for index: int in walls.size():
			if walls[index] < 0:
				continue
			var cell: Vector2i = Vector2i(index % data.width, index / data.width)
			var value: int = walls[index]
			if door_flags[value]:
				grid.set_door(cell, wall_kinds[value])
			else:
				grid.set_cell_kind(cell, wall_kinds[value])

	# 家具：footprint + kind（P0-1 导出，P0-2 进入 GridState）
	var prop_errors: int = 0
	for entry: Dictionary in data.props:
		var kind_name: String = str(entry.get("kind", ""))
		if kind_name.is_empty():
			kind_name = _infer_prop_kind(entry, table)
		if kind_name.is_empty():
			# 旧地图（P0-1 之前）没有 kind/pieces：保留兼容，但必须留下日志
			push_warning("MapLoader: 旧地图家具缺少 kind/pieces，按半掩体兼容：%s" % str(entry.get("item", "")))
			kind_name = "PASSABLE_COVER"
		var kind: int = CellKind.from_name(kind_name)
		if kind < 0:
			push_error("MapLoader: 家具 kind 非法：%s（%s）" % [str(entry.get("item", "")), kind_name])
			prop_errors += 1
			continue
		if kind == CellKind.Type.OPEN:
			continue
		var origin: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		var w: int = int(entry.get("w", 1))
		var h: int = int(entry.get("h", 1))
		for dy: int in h:
			for dx: int in w:
				var prop_cell: Vector2i = origin + Vector2i(dx, dy)
				grid.mark_prop(prop_cell)
				if not grid.is_inside(prop_cell):
					push_error("MapLoader: 家具越界：%s @ %s" % [str(entry.get("item", "")), str(prop_cell)])
					continue
				var existing: int = grid.get_cell_kind(prop_cell)
				if existing != CellKind.Type.OPEN and existing != kind:
					push_warning("MapLoader: 家具覆盖已有格子语义 %s：现有 %d，家具 %d" % [str(prop_cell), existing, kind])
				grid.set_cell_kind(prop_cell, _stricter_kind(existing, kind))
	if prop_errors > 0:
		return null
	# 污渍：纯装饰，不改变格子语义（OPEN），只由 MapView 画出来
	return grid


## 旧地图没有 props.kind：用第一片贴图去声明表反推（新地图会直接带 kind）。
static func _infer_prop_kind(entry: Dictionary, table: Dictionary) -> String:
	var pieces: Variant = entry.get("pieces", [])
	if not (pieces is Array) or (pieces as Array).is_empty():
		return ""
	var first: Dictionary = (pieces as Array)[0] as Dictionary
	var file: String = str(first.get("file", ""))
	if file.is_empty():
		return ""
	var path: String = file if file.begins_with("res://") else ("res://" + file)
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return ""
	var decl: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(texture.get_width(), texture.get_height()))
	return str(decl.get("kind", ""))


## 逐素材语义校验：任何一层有认不出/非法声明的贴图，都不允许加载（不静默 OPEN）。
static func _validate_semantics(data: MapData, table: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if table.is_empty():
		errors.append("声明表为空")
		return errors
	for layer: String in ["terrain", "grass", "trees", "debris", "walls", "filth"]:
		if not data.has_layer(layer):
			continue
		for entry: String in data.palette_of(layer):
			var path: String = entry if entry.begins_with("res://") else ("res://assets/tiles/%s.png" % entry)
			var texture: Texture2D = load(path) as Texture2D
			if texture == null:
				errors.append("层 %s 贴图不存在：%s" % [layer, path])
				continue
			var decl: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(texture.get_width(), texture.get_height()))
			if decl.is_empty() or not str(decl.get("error", "")).is_empty():
				errors.append("层 %s 素材未声明/声明非法：%s（%s）" % [layer, path, str(decl.get("error", "未命中"))])
	for prop: Dictionary in data.props:
		var kind_name: String = str(prop.get("kind", ""))
		if not kind_name.is_empty() and CellKind.from_name(kind_name) < 0:
			errors.append("家具 kind 非法：%s（%s）" % [str(prop.get("item", "")), kind_name])
		if int(prop.get("w", 1)) <= 0 or int(prop.get("h", 1)) <= 0:
			errors.append("家具 footprint 非法：%s" % str(prop.get("item", "")))
	return errors


## 两个格子语义重叠时保留更严格的一个（阻挡 > 半掩体 > 空地）。
static func _stricter_kind(a: int, b: int) -> int:
	var rank: Array[int] = [CellKind.Type.OPEN, CellKind.Type.PASSABLE_COVER,
		CellKind.Type.IMPASSABLE_COVER, CellKind.Type.BLOCKER, CellKind.Type.DEEP_WATER]
	return a if rank.find(a) >= rank.find(b) else b


## 贴图名 → CellKind：名字会补成 tiles 目录；已经是 res:// 路径则直接用。
static func _kind_of_tile(tile_name: String, table: Dictionary) -> int:
	var path: String = tile_name if tile_name.begins_with("res://") else (TILE_DIR + tile_name + ".png")
	return _kind_of_texture(path, table)


static func _kind_of_texture(path: String, table: Dictionary) -> int:
	var entry: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(32, 32))
	var kind_name: String = str(entry.get("kind", ""))
	if kind_name.is_empty():
		push_warning("MapLoader: 认不出贴图语义 %s，按 OPEN 处理（请检查 asset_declarations.json）" % path)
		return CellKind.Type.OPEN
	var kind: int = CellKind.from_name(kind_name)
	if kind < 0:
		push_error("MapLoader: 声明表里 kind 名字非法：%s（%s）" % [kind_name, path])
		return CellKind.Type.OPEN
	return kind
