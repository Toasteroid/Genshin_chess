class_name MapView
extends Node2D
## 表现层：把 `MapData` 铺成 TileMapLayer（任务清单 M-34）。
##
## 职责边界：
##   只负责「怎么画」；格子类型/占格由 MapLoader → GridState 决定，本类**不参与任何规则判定**。
##   依赖方向：ui → core（只读）。
##
## 分层（自下而上）：Terrain → Grass → Debris → Trees(全掩体)。
## 草/碎石层：含 256 HD LOD 时整层由 MapHdLod 切 256/scale 0.125；旧 32 贴图在内存升采样。
## 树是 64×64 视觉 Sprite（P2 高清为 512×512），但**逻辑只占 1 格**（Q-1）：这里用 Sprite2D 把树根放在该格底边、
##   树冠向上溢出；不能用 64px TileMapLayer 冒充 32px 逻辑格（会把整棵树画到 2 倍坐标）。

const CELL: int = 32
## 树的视觉基准仍然按旧美术 64×64 世界像素；P2 高清树贴图 512×512 时按 64/512 缩放。
const TREE_VISUAL_PX: int = 64
## B5 家具 HD：运行时贴图每格 256（旧家具 32 的 8 倍），整件按 32/256 缩回旧视觉尺寸。
## 路径/映射统一经 battle_style（战斗 UI 素材唯一入口；本文件不直接拼 UI 素材路径）。
## 清单见 game/tools/map_assets/b5_manifest.json；旧 32 切片仍保留作回退。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const FURNITURE_HD_TEX_PER_CELL: int = 256

var data: MapData = null
var terrain_layer: TileMapLayer = null
var grass_layer: TileMapLayer = null
var debris_layer: TileMapLayer = null
## 树是 64×64 Sprite，不是 64px TileMapLayer：根在逻辑格底边。
var trees_root: Node2D = null
## 手绘层（P4 第二步）：墙与污渍。顺序：墙压在草/碎石之上、树之下；污渍最贴地
var walls_layer: TileMapLayer = null
var filth_layer: TileMapLayer = null
## 水体底色：浅水/深水的贴图本身是半透明过渡图，不垫一层会「透出背景」
var water_base_layer: TileMapLayer = null
var errors: Array[String] = []
## 门视觉：GridState 是唯一状态源，MapView 只订阅并改表现
var _door_grid: GridState = null
var _door_overlay: Node2D = null
var _door_defs: Dictionary = {}
## 家具 sprite 按格索引（靶子被打掉时要能整片擦掉；染色 overlay 也记在这里）
var _prop_sprites: Dictionary = {}
var _door_sprites: Dictionary = {}


## 铺一张地图。失败返回 false，原因写进 errors 并 push_error（不静默）。
func build(map_data: MapData) -> bool:
	if map_data == null or not map_data.is_clean():
		errors.append("地图数据不干净")
		push_error("MapView: 地图数据不干净：%s" % str(map_data.errors if map_data != null else []))
		return false
	data = map_data
	water_base_layer = _make_layer("WaterBase", CELL, Vector2.ZERO)
	terrain_layer = _make_layer("Terrain", CELL, Vector2.ZERO)
	filth_layer = _make_layer("Filth", CELL, Vector2.ZERO)
	grass_layer = _make_layer("Grass", CELL, Vector2.ZERO)
	debris_layer = _make_layer("Debris", CELL, Vector2.ZERO)
	walls_layer = _make_layer("Walls", CELL, Vector2.ZERO)
	# 顺序 = 绘制顺序：水体底色 → 地表 → 污渍 → 草 → 碎石 → 墙 → 树
	if not _stamp_water_base():
		return false
	if not (_stamp(terrain_layer, "terrain") and _stamp_tints("terrain", "TerrainTints")
			and _stamp(filth_layer, "filth") and _stamp(grass_layer, "grass")
			and _stamp(debris_layer, "debris") and _stamp(walls_layer, "walls")):
		return false
	# 染色/道具插在墙与树之间：墙染色 → 家具/门 → 树
	if not _stamp_tints("walls", "WallTints"):
		return false
	_setup_door_visuals()
	if not _stamp_props():
		return false
	return _stamp_tree_sprites()


## 水体格先垫一层海洋底色，避免半透明水贴图透出背景。
func _stamp_water_base() -> bool:
	if not data.has_layer("terrain"):
		return true
	var cells: PackedInt32Array = data.decode_layer("terrain")
	var palette: Array = data.palette_of("terrain")
	var ocean: Texture2D = load("res://assets/tiles/ocean.png") as Texture2D
	if ocean == null:
		push_warning("MapView: 找不到 ocean.png，水面会透出背景")
		return true
	var ocean_region: int = 0
	if MapHdLod.is_hd_texture(ocean):
		MapHdLod.configure_layer(water_base_layer)
		ocean_region = MapHdLod.LOD_PX
	var source: int = _add_source(water_base_layer.tile_set, ocean, ocean_region)
	var placed: int = 0
	for index: int in cells.size():
		if cells[index] < 0:
			continue
		var tile_name: String = str(palette[cells[index]])
		if not MapData.is_water_tile(tile_name):
			continue
		water_base_layer.set_cell(Vector2i(index % data.width, index / data.width), source, Vector2i.ZERO)
		placed += 1
	if placed > 0:
		print("[大地图] 水体底色 %d 格" % placed)
	return true


func _make_layer(layer_name: String, tile_size: int, offset: Vector2) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.name = layer_name
	layer.position = offset
	var tile_set: TileSet = TileSet.new()
	tile_set.tile_size = Vector2i(tile_size, tile_size)
	layer.tile_set = tile_set
	add_child(layer)
	return layer


## 把某一层的数据铺进对应的 TileMapLayer。
func _stamp(layer: TileMapLayer, layer_name: String) -> bool:
	if not data.has_layer(layer_name):
		return true   # 这一层没数据 = 空层，不算错误
	var cells: PackedInt32Array = data.decode_layer(layer_name)
	if cells.is_empty():
		errors.append("层 %s 解码失败" % layer_name)
		push_error("MapView: 层 %s 解码失败：%s" % [layer_name, ", ".join(data.errors)])
		return false
	var palette: Array = data.palette_of(layer_name)
	# 先加载整层贴图，判断是否含 256 高清 LOD；含则整层统一到 256（旧 32 贴图在内存升采样）。
	# 不含则完全走旧 32 路径，保持既有 32px 图层（墙/草/碎石等）不变。
	var loaded: Array = []
	var has_hd: bool = false
	for value: int in palette.size():
		var texture_path: String = _texture_path(layer_name, str(palette[value]))
		var texture: Texture2D = load(texture_path) as Texture2D
		loaded.append(texture)
		if texture == null:
			errors.append("贴图加载失败：%s" % texture_path)
			push_error("MapView: 贴图加载失败 %s" % texture_path)
		elif MapHdLod.is_hd_texture(texture):
			has_hd = true
	if has_hd:
		MapHdLod.configure_layer(layer)
	var sources: Array[int] = []
	sources.resize(palette.size())
	for value2: int in palette.size():
		var tex: Texture2D = loaded[value2]
		if tex == null:
			sources[value2] = -1
			continue
		var region: int = 0
		if has_hd:
			region = MapHdLod.LOD_PX
			tex = MapHdLod.hd_texture(tex)
		sources[value2] = _add_source(layer.tile_set, tex, region)
	for index: int in cells.size():
		var value: int = cells[index]
		if value < 0 or sources[value] < 0:
			continue
		layer.set_cell(Vector2i(index % data.width, index / data.width), sources[value], Vector2i.ZERO)
	return errors.is_empty()


## 树层：每个数据格一个 64×64 Sprite；根在格底边，树冠向上溢出。
## 这样 64px 美术与 32px 逻辑格共用同一坐标，不再出现“树根与掩体格错位”。
func _stamp_tree_sprites() -> bool:
	trees_root = Node2D.new()
	trees_root.name = "Trees"
	add_child(trees_root)
	if not data.has_layer("trees"):
		return true
	var cells: PackedInt32Array = data.decode_layer("trees")
	if cells.is_empty():
		errors.append("层 trees 解码失败")
		push_error("MapView: 层 trees 解码失败：%s" % ", ".join(data.errors))
		return false
	var palette: Array = data.palette_of("trees")
	for index: int in cells.size():
		var value: int = cells[index]
		if value < 0:
			continue
		var texture_path: String = _texture_path("trees", str(palette[value]))
		var texture: Texture2D = load(texture_path) as Texture2D
		if texture == null:
			errors.append("树贴图加载失败：%s" % texture_path)
			push_error("MapView: 树贴图加载失败 %s" % texture_path)
			continue
		var cell: Vector2i = Vector2i(index % data.width, index / data.width)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = "Tree_%d_%d" % [cell.x, cell.y]
		sprite.texture = texture
		sprite.centered = true
		# P2 高清树（512×512）按 64/512 缩回旧美术的 64×64 视觉大小；旧 64 贴图保持 1×。
		if texture.get_width() > TREE_VISUAL_PX or texture.get_height() > TREE_VISUAL_PX:
			sprite.scale = Vector2(float(TREE_VISUAL_PX) / float(texture.get_width()),
				float(TREE_VISUAL_PX) / float(texture.get_height()))
		# 中心放在格子上边：64px 贴图的底边正好落在本格下边（树根），树冠向上溢出。
		sprite.position = Vector2((cell.x + 0.5) * CELL, cell.y * CELL)
		trees_root.add_child(sprite)
	return errors.is_empty()


## palette 项可能是「贴图名」（地形层，如 soil）或完整 res:// 路径（草/树/碎石层）。
func _texture_path(layer_name: String, entry: String) -> String:
	if entry.begins_with("res://"):
		return entry
	if layer_name == "terrain":
		return "res://assets/tiles/%s.png" % entry
	push_error("MapView: 层 %s 的 palette 项既不是 res:// 也不是地形名：%s" % [layer_name, entry])
	return entry


## 每张纹理压成一个自己的 source（整图单 tile）。region_px=0 用贴图原尺寸（旧 32/64 路径）；
## region_px=256 表示 HD LOD 图层的统一格（旧贴图已升到 256），配合 tile_size=256 + 图层 scale=0.125。
func _add_source(tile_set: TileSet, texture: Texture2D, region_px: int = 0) -> int:
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = texture
	var px: int = region_px if region_px > 0 else texture.get_width()
	source.texture_region_size = Vector2i(px, px)
	source.create_tile(Vector2i.ZERO)
	return tile_set.add_source(source)


# ---------------------------------------------------------------- 染色 / 道具

## 层染色：每格盖一层半透明颜色（不改变原贴图）
func _stamp_tints(layer_key: String, node_name: String) -> bool:
	var raw: Variant = data.tints.get(layer_key, {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return true
	var root: Node2D = Node2D.new()
	root.name = node_name
	add_child(root)
	for key: Variant in (raw as Dictionary).keys():
		var index: int = int(key)
		var x: int = index % data.width
		var y: int = index / data.width
		var tint_text: String = str((raw as Dictionary)[key])
		if not Color.html_is_valid(tint_text):
			errors.append("染色颜色非法：%s" % tint_text)
			push_error("MapView: %s 染色颜色非法 %s" % [layer_key, tint_text])
			continue
		var rect: ColorRect = ColorRect.new()
		rect.position = Vector2(x * CELL, y * CELL)
		rect.size = Vector2(CELL, CELL)
		var color: Color = Color.html(tint_text)
		color.a = 0.45
		rect.color = color
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(rect)
	return errors.is_empty()


func _remember_prop_sprite(cell: Vector2i, sprite: Node2D) -> void:
	var list: Array = _prop_sprites.get(cell, [])
	list.append(sprite)
	_prop_sprites[cell] = list


## 擦掉某格上的家具贴图（靶子被打掉 / 道具被移除时由场景调用）。
## 返回擦掉了几片（0 = 这格本来没有家具贴图，调用方决定要不要报）。
func erase_prop_at(cell: Vector2i) -> int:
	var list: Array = _prop_sprites.get(cell, [])
	if list.is_empty():
		return 0
	for node: Variant in list:
		var sprite: Node = node as Node
		if sprite != null and is_instance_valid(sprite):
			sprite.queue_free()
	_prop_sprites.erase(cell)
	return list.size()


## 打碎全身掩体：擦掉墙层贴图 + 该格家具贴图（第六章【破坏打击】；由 GridState.cover_destroyed 信号驱动）。
## 门不在此列（门是门，不是掩体）。返回擦掉的贴图数；为 0 时告警（不静默）。
func erase_cover_at(cell: Vector2i) -> int:
	if _door_defs.has(cell):
		return 0
	var erased: int = 0
	if walls_layer != null and walls_layer.get_cell_source_id(cell) != -1:
		walls_layer.erase_cell(cell)
		erased += 1
	erased += erase_prop_at(cell)
	if erased == 0:
		push_warning("MapView: 破坏掩体 %s 没有可擦除的墙/家具贴图" % str(cell))
	return erased


## 隐藏/显示某格上的家具贴图（训练道具按章显示/回收；不销毁节点，之后还能显示回来）。
func hide_prop_at(cell: Vector2i) -> int:
	return _set_prop_visible(cell, false)


func show_prop_at(cell: Vector2i) -> int:
	return _set_prop_visible(cell, true)


func _set_prop_visible(cell: Vector2i, value: bool) -> int:
	var list: Array = _prop_sprites.get(cell, [])
	var count: int = 0
	for node: Variant in list:
		var item: CanvasItem = node as CanvasItem
		if item != null and is_instance_valid(item):
			item.visible = value
			count += 1
	return count


## 家具/门：按 pieces 逐片画 Sprite2D；有 tint 时再叠一层半透明同贴图
func _stamp_props() -> bool:
	if data.props.is_empty():
		return true
	var root: Node2D = Node2D.new()
	root.name = "Props"
	add_child(root)
	for entry: Dictionary in data.props:
		var x: int = int(entry.get("x", 0))
		var y: int = int(entry.get("y", 0))
		var tint_text: String = str(entry.get("tint", ""))
		# 编辑器 T 键镜像：flip_x = 左右翻，flip_y = 上下翻（缺省 false）
		var flip_x: bool = bool(entry.get("flip_x", false))
		var flip_y: bool = bool(entry.get("flip_y", false))
		# B5 家具 HD：整件一张 N/E/S 贴图（多格家具也是整件），按 footprint 中心落位；
		# 路径/映射经 battle_style；找不到 HD 时继续走旧 pieces 切片，保证旧图/旧地图可回退。
		var hd_path: String = BattleStyleClass.furniture_hd_path(str(entry.get("item", "")),
			int(entry.get("w", 1)), int(entry.get("h", 1)))
		if not hd_path.is_empty():
			var hd_texture: Texture2D = load(hd_path) as Texture2D
			if hd_texture != null:
				if not _stamp_hd_prop(root, entry, hd_texture, hd_path):
					return false
				continue
			push_warning("MapView: 家具 HD 贴图缺失，回退旧切片：%s" % hd_path)
		var pieces: Variant = entry.get("pieces", [])
		if not (pieces is Array):
			continue
		for piece: Variant in (pieces as Array):
			if not (piece is Dictionary):
				continue
			var file: String = str((piece as Dictionary).get("file", ""))
			if file.is_empty():
				continue
			var texture: Texture2D = load(_res_path(file)) as Texture2D
			if texture == null:
				errors.append("道具贴图加载失败：%s" % file)
				push_error("MapView: 道具贴图加载失败 %s" % file)
				continue
			var col: int = int((piece as Dictionary).get("col", 0))
			var row: int = int((piece as Dictionary).get("row", 0))
			var sprite: Sprite2D = Sprite2D.new()
			sprite.texture = texture
			sprite.centered = true
			# 整图家具（160×160 等）按 footprint 中心落位；32 切片仍按格落位
			var whole: bool = texture.get_width() > CELL or texture.get_height() > CELL
			# 整图家具以 footprint 中心落位（镜像只翻贴图）；切片家具镜像时要连**分片位置**一起翻，
			# 否则 2×1 的家具会出现「左半边跑到右边、右半边留在左边」的错位。
			var width_cells: int = maxi(1, int(entry.get("w", 1)))
			var height_cells: int = maxi(1, int(entry.get("h", 1)))
			var eff_col: int = (width_cells - 1 - col) if (flip_x and not whole) else col
			var eff_row: int = (height_cells - 1 - row) if (flip_y and not whole) else row
			var center_x: float = (x + float(width_cells) / 2.0) * CELL if whole else (x + eff_col + 0.5) * CELL
			var center_y: float = (y + float(height_cells) / 2.0) * CELL if whole else (y + eff_row + 0.5) * CELL
			sprite.position = Vector2(center_x, center_y)
			sprite.flip_h = flip_x
			sprite.flip_v = flip_y
			root.add_child(sprite)
			_remember_prop_sprite(Vector2i(x + col, y + row), sprite)
			if not tint_text.is_empty() and Color.html_is_valid(tint_text):
				var overlay: Sprite2D = Sprite2D.new()
				overlay.texture = texture
				overlay.centered = true
				overlay.position = sprite.position
				overlay.flip_h = flip_x
				overlay.flip_v = flip_y
				var color: Color = Color.html(tint_text)
				color.a = 0.45
				overlay.modulate = color
				root.add_child(overlay)
				_remember_prop_sprite(Vector2i(x + col, y + row), overlay)
	return errors.is_empty()


## B5 家具 HD：整件贴图按 footprint 中心落位，scale=32/256（每格 256 贴图 → 32 世界像素）；
## 多格家具整件 512×256 / 256×512 同样按 0.125 缩放。染色 overlay 与旧切片保持同一语义。
func _stamp_hd_prop(root: Node2D, entry: Dictionary, texture: Texture2D, path: String) -> bool:
	var x: int = int(entry.get("x", 0))
	var y: int = int(entry.get("y", 0))
	var w: int = maxi(1, int(entry.get("w", 1)))
	var h: int = maxi(1, int(entry.get("h", 1)))
	var expect_w: int = w * FURNITURE_HD_TEX_PER_CELL
	var expect_h: int = h * FURNITURE_HD_TEX_PER_CELL
	if texture.get_width() != expect_w or texture.get_height() != expect_h:
		var detail: String = "%s：贴图 %d×%d，footprint %d×%d 应为 %d×%d" % [
			path, texture.get_width(), texture.get_height(), w, h, expect_w, expect_h]
		errors.append("家具 HD 尺寸不符：%s" % detail)
		push_error("MapView: 家具 HD 尺寸不符 %s" % detail)
		return false
	var flip_x: bool = bool(entry.get("flip_x", false))
	var flip_y: bool = bool(entry.get("flip_y", false))
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.centered = true
	sprite.scale = Vector2(float(CELL) / float(FURNITURE_HD_TEX_PER_CELL),
		float(CELL) / float(FURNITURE_HD_TEX_PER_CELL))
	sprite.position = Vector2((x + float(w) / 2.0) * CELL, (y + float(h) / 2.0) * CELL)
	sprite.flip_h = flip_x
	sprite.flip_v = flip_y
	root.add_child(sprite)
	for dy: int in h:
		for dx: int in w:
			_remember_prop_sprite(Vector2i(x + dx, y + dy), sprite)
	var tint_text: String = str(entry.get("tint", ""))
	if not tint_text.is_empty() and Color.html_is_valid(tint_text):
		var overlay: Sprite2D = Sprite2D.new()
		overlay.texture = texture
		overlay.centered = true
		overlay.scale = sprite.scale
		overlay.position = sprite.position
		overlay.flip_h = flip_x
		overlay.flip_v = flip_y
		var color: Color = Color.html(tint_text)
		color.a = 0.45
		overlay.modulate = color
		root.add_child(overlay)
		for dy2: int in h:
			for dx2: int in w:
				_remember_prop_sprite(Vector2i(x + dx2, y + dy2), overlay)
	return true


func _res_path(file: String) -> String:
	return file if file.begins_with("res://") else "res://" + file


# ---------------------------------------------------------------- 门

## 从地图数据收集门格：声明表 door=true 的墙贴图。
func _setup_door_visuals() -> void:
	if data == null or not data.has_layer("walls"):
		return
	var table: Dictionary = AssetDeclarations.load_table()
	var walls: PackedInt32Array = data.decode_layer("walls")
	var palette: Array = data.palette_of("walls")
	var sources: Dictionary = {}
	for value: int in palette.size():
		var path: String = str(palette[value])
		var entry: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(CELL, CELL))
		if not bool(entry.get("door", false)):
			continue
		var texture: Texture2D = load(path) as Texture2D
		if texture == null:
			push_error("MapView: 门贴图加载失败 %s" % path)
			continue
		# TileMapLayer 的 source id 与 palette 顺序一致（_stamp 里逐个 _add_source）
		sources[value] = {"texture": texture, "source": value}
	for index: int in walls.size():
		var value: int = walls[index]
		if not sources.has(value):
			continue
		var cell: Vector2i = Vector2i(index % data.width, index / data.width)
		# 每格独立字典：不同格共用同一 palette 值时不能共享 rotation（否则一扇纵向门会把所有同贴图门都变成纵向）
		var def: Dictionary = (sources[value] as Dictionary).duplicate()
		def["rotation"] = int(data.door_rotations.get(str(index), 0))
		_door_defs[cell] = def
	if _door_defs.is_empty():
		return
	_door_overlay = Node2D.new()
	_door_overlay.name = "DoorOverlay"
	add_child(_door_overlay)
	if trees_root != null:
		move_child(_door_overlay, trees_root.get_index())


## BattleScene 在 GridState 建好后调用；之后门开合只由 GridState 信号驱动。
func bind_door_grid(grid: GridState) -> void:
	_door_grid = grid
	if grid == null:
		return
	if not grid.door_state_changed.is_connected(_on_door_state_changed):
		grid.door_state_changed.connect(_on_door_state_changed)
	for cell: Vector2i in grid.door_cells():
		_apply_door_visual(cell, grid.is_door_open(cell))


func _on_door_state_changed(cell: Vector2i, is_open: bool) -> void:
	_apply_door_visual(cell, is_open)


## 门贴图 HD（256）→ 世界一格 32；旧 32 门保持 1×。
func _door_sprite_scale(texture: Texture2D) -> Vector2:
	if texture == null or texture.get_width() <= CELL:
		return Vector2.ONE
	return Vector2(float(CELL) / float(texture.get_width()), float(CELL) / float(texture.get_height()))


func _apply_door_visual(cell: Vector2i, is_open: bool) -> void:
	if not _door_defs.has(cell):
		return
	var def: Dictionary = _door_defs[cell]
	if int(def.get("rotation", 0)) == 1:
		# 纵向门：TileMap 不负责旋转，统一用 Sprite2D（关门不透明、开门半透明）
		walls_layer.erase_cell(cell)
		var rotated: Sprite2D = _door_sprites.get(cell, null) as Sprite2D
		if rotated == null:
			rotated = Sprite2D.new()
			rotated.name = "Door_%d_%d" % [cell.x, cell.y]
			rotated.texture = def["texture"] as Texture2D
			rotated.centered = true
			rotated.position = Vector2((cell.x + 0.5) * CELL, (cell.y + 0.5) * CELL)
			rotated.rotation = PI / 2.0
			# 门 HD（256）：Sprite 不会自动走 TileMap 的 0.125 缩放，这里按 32/贴图宽 缩回一格
			rotated.scale = _door_sprite_scale(def["texture"] as Texture2D)
			_door_overlay.add_child(rotated)
			_door_sprites[cell] = rotated
		rotated.modulate = Color(1, 1, 1, 0.45 if is_open else 1.0)
		return
	if is_open:
		var old: Sprite2D = _door_sprites.get(cell, null) as Sprite2D
		if old != null:
			return
		walls_layer.erase_cell(cell)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = "OpenDoor_%d_%d" % [cell.x, cell.y]
		sprite.texture = def["texture"] as Texture2D
		sprite.centered = true
		sprite.position = Vector2((cell.x + 0.5) * CELL, (cell.y + 0.5) * CELL)
		sprite.scale = _door_sprite_scale(def["texture"] as Texture2D)
		sprite.modulate = Color(1, 1, 1, 0.45)
		_door_overlay.add_child(sprite)
		_door_sprites[cell] = sprite
	else:
		var sprite: Sprite2D = _door_sprites.get(cell, null) as Sprite2D
		if sprite != null:
			_door_overlay.remove_child(sprite)
			sprite.queue_free()
			_door_sprites.erase(cell)
		walls_layer.set_cell(cell, int(def["source"]), Vector2i.ZERO)
