class_name MapHdLod
extends RefCounted
## 运行时高清 LOD 的统一入口（R1 方案：TileSet.tile_size = L，图层 scale = 32 / L）。
##
## 世界坐标不变：cell(x,y) 仍落在 (x*32, y*32)；高清贴图 256×256、单图单 tile，
## 图层整体缩到 0.125。非高清贴图（旧 32×32）若与 HD 同层，会在内存里升到 256
## 后再按同一比例显示，保证「地表 1×1 逻辑格」不变（见 AssetDeclarations 的 ground=single）。
## 树/家具/门等 Sprite 不走这里（它们不是 256 地表贴图）；第一批量只接 14 张 P0 地表。

const CELL_PX: int = 32
const LOD_PX: int = 256


static func is_hd_texture(texture: Texture2D) -> bool:
	return texture != null and texture.get_width() == LOD_PX and texture.get_height() == LOD_PX


static func scale_for(lod_px: int = LOD_PX) -> float:
	return float(CELL_PX) / float(maxi(1, lod_px))


## 把任意贴图准备成 LOD_PX×LOD_PX；已是 256 的原样返回（保留其 mipmap 导入）。
static func hd_texture(texture: Texture2D, lod_px: int = LOD_PX) -> Texture2D:
	if texture == null:
		return null
	if texture.get_width() == lod_px and texture.get_height() == lod_px:
		return texture
	var image: Image = texture.get_image()
	if image == null:
		push_warning("MapHdLod: 贴图取不到 Image，无法升采样：%s" % str(texture.resource_path))
		return texture
	image.resize(lod_px, lod_px, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


static func configure_layer(layer: TileMapLayer, lod_px: int = LOD_PX) -> void:
	if layer == null or layer.tile_set == null:
		return
	layer.tile_set.tile_size = Vector2i(lod_px, lod_px)
	layer.scale = Vector2(scale_for(lod_px), scale_for(lod_px))
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## 静态 TileSet（battle.tscn 的 Terrain）里只要有一张 256 贴图，就把整层统一到 256：
## 旧 32 贴图在内存里升采样，tile_size/region/scale 统一；不修改任何磁盘文件或 TileMap 数据。
## 返回 true 表示该层已切换为 HD LOD。
static func adapt_layer(layer: TileMapLayer) -> bool:
	if layer == null or layer.tile_set == null:
		return false
	var has_hd: bool = false
	for index: int in layer.tile_set.get_source_count():
		var source_id: int = layer.tile_set.get_source_id(index)
		var source: TileSetSource = layer.tile_set.get_source(source_id)
		if source is TileSetAtlasSource:
			var atlas: TileSetAtlasSource = source as TileSetAtlasSource
			if is_hd_texture(atlas.texture):
				has_hd = true
				break
	if not has_hd:
		return false
	for index2: int in layer.tile_set.get_source_count():
		var source_id2: int = layer.tile_set.get_source_id(index2)
		var source2: TileSetSource = layer.tile_set.get_source(source_id2)
		if not (source2 is TileSetAtlasSource):
			continue
		var atlas2: TileSetAtlasSource = source2 as TileSetAtlasSource
		if atlas2.texture == null:
			continue
		atlas2.texture = hd_texture(atlas2.texture)
		atlas2.texture_region_size = Vector2i(LOD_PX, LOD_PX)
		if not atlas2.has_tile(Vector2i.ZERO):
			atlas2.create_tile(Vector2i.ZERO)
	configure_layer(layer)
	return true
