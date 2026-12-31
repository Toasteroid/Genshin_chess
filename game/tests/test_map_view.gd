extends SceneTree
## M-34 守卫：MapView 把 MapData 铺成 TileMapLayer 的正确性（headless 可跑）。
## 关键断言：格数对、层类型对、树用 64 Sprite 且根按逻辑格定位、坏数据不静默。
const SAMPLE: String = "res://data/mapgen/sample_map.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== MapView 守卫（M-34）===")
	var data: MapData = MapData.from_json(SAMPLE)
	_check("示例地图解析干净", data.is_clean())
	var view: MapView = MapView.new()
	get_root().add_child(view)
	var ok: bool = view.build(data)
	_check("build 成功", ok)
	_check("build 无错误（%s）" % str(view.errors), view.errors.is_empty())
	_check("铺出 7 个图层（水体底色/地表/污渍/草/碎石/墙/树）", view.get_child_count() == 7)
	_check("有水体底色层", view.water_base_layer != null)
	_check("有污渍层", view.filth_layer != null)
	_check("有墙层", view.walls_layer != null)
	_check("墙层 tile_size = 32", view.walls_layer.tile_set.tile_size == Vector2i(32, 32))
	var terrain_cells: int = view.terrain_layer.get_used_cells().size()
	_check("地形层格数 = 39600（实际 %d）" % terrain_cells, terrain_cells == 39600)
	var grass_data: PackedInt32Array = data.decode_layer("grass")
	var grass_expected: int = 0
	for value: int in grass_data:
		if value >= 0:
			grass_expected += 1
	_check("草层格数与数据一致（%d / %d）" % [view.grass_layer.get_used_cells().size(), grass_expected],
		view.grass_layer.get_used_cells().size() == grass_expected)
	var trees_data: PackedInt32Array = data.decode_layer("trees")
	var trees_expected: int = 0
	for value: int in trees_data:
		if value >= 0:
			trees_expected += 1
	_check("树 Sprite 数与数据一致（%d / %d）" % [view.trees_root.get_child_count(), trees_expected],
		view.trees_root.get_child_count() == trees_expected)
	# 2026-12-31 P0 运行时回填：地表层含 256 高清 LOD → 整层 R1 缩放（世界坐标仍 32/格）。
	# P2 植被波：草层 15 张 256、碎石层 3 张 256 → 同样切 HD 层；墙体仍旧 32（上面的 walls tile_size=32 已守）。
	var terrain_src: TileSetAtlasSource = view.terrain_layer.tile_set.get_source(
		view.terrain_layer.tile_set.get_source_id(0)) as TileSetAtlasSource
	_check("地形层 HD LOD：tile_size=256 / region=256 / scale=0.125（32 世界像素/格）",
		view.terrain_layer.tile_set.tile_size == Vector2i(256, 256)
		and is_equal_approx(view.terrain_layer.scale.x, 0.125)
		and terrain_src != null and terrain_src.texture_region_size == Vector2i(256, 256))
	_check("水体底色层也是 HD LOD（ocean 256）",
		view.water_base_layer.tile_set.tile_size == Vector2i(256, 256)
		and is_equal_approx(view.water_base_layer.scale.x, 0.125))
	_check("草层含 P2 256 HD LOD：tile_size=256 / scale=0.125（旧 32 草内存升采样）",
		view.grass_layer.tile_set.tile_size == Vector2i(256, 256)
		and is_equal_approx(view.grass_layer.scale.x, 0.125))
	if view.debris_layer.get_used_cells().size() > 0:
		_check("碎石层含 P2 256 HD LOD：tile_size=256 / scale=0.125",
			view.debris_layer.tile_set.tile_size == Vector2i(256, 256)
			and is_equal_approx(view.debris_layer.scale.x, 0.125))
	if view.trees_root.get_child_count() > 0:
		var first_tree: Sprite2D = view.trees_root.get_child(0) as Sprite2D
		_check("树是 512×512 HD Sprite（旧美术视觉 64×64）",
			first_tree != null and first_tree.texture.get_size() == Vector2(512, 512))
		_check("树 Sprite 按 64/512 缩放（scale=0.125，世界视觉仍 64×64）",
			first_tree != null and is_equal_approx(first_tree.scale.x, 0.125)
			and is_equal_approx(first_tree.scale.y, 0.125)
			and is_equal_approx(first_tree.texture.get_size().x * first_tree.scale.x, 64.0))
		_check("树根按逻辑格定位（y=%d）" % int(first_tree.position.y),
			first_tree != null and int(first_tree.position.y) % 32 == 0)
	# 道具 + 染色：props/tints 必须被解析并画出来
	var tinted: MapData = MapData.from_dict({
		"id": "tint_test", "version": 1, "size": [20, 20],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[400, 0]]]},
		"props": [{"item": "furniture:bed_side", "layer": "furniture", "x": 2, "y": 2, "tint": "#ff0000",
			"pieces": [{"file": "assets/ui/furniture/bed_side_r0c0.png", "col": 0, "row": 0}]}],
		"tints": {"walls": {"12": "#00ff00"}, "terrain": {"13": "#0000ff"}},
	})
	_check("MapData 解析 props", tinted.props.size() == 1 and tinted.is_clean())
	_check("MapData 解析 tints.walls", tinted.tints.has("walls"))
	var tinted_view: MapView = MapView.new()
	get_root().add_child(tinted_view)
	_check("带道具/染色的地图 build 成功", tinted_view.build(tinted))
	_check("多出 TerrainTints / WallTints / Props 三层（共 %d）" % tinted_view.get_child_count(), tinted_view.get_child_count() == 10)
	var terrain_tints: Node = tinted_view.get_node_or_null("TerrainTints")
	var wall_tints: Node = tinted_view.get_node_or_null("WallTints")
	var props_node: Node = tinted_view.get_node_or_null("Props")
	_check("地形染色层 1 个色块", terrain_tints != null and terrain_tints.get_child_count() == 1)
	_check("墙染色层 1 个色块", wall_tints != null and wall_tints.get_child_count() == 1)
	_check("家具原图 + 染色覆盖各 1 个（%d）" % (props_node.get_child_count() if props_node != null else -1),
		props_node != null and props_node.get_child_count() == 2)
	if props_node != null and props_node.get_child_count() == 2:
		var overlay: Sprite2D = props_node.get_child(1) as Sprite2D
		_check("家具染色层是半透明红（a=%.2f）" % overlay.modulate.a, absf(overlay.modulate.a - 0.45) < 0.01)

	# 编辑器 T 键镜像：flip_x 要同时翻贴图与分片位置（2×1 家具才不会错位）
	var flipped: MapData = MapData.from_dict({
		"id": "flip_test", "version": 1, "size": [20, 20],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[400, 0]]]},
		"props": [{"item": "furniture:bench", "layer": "furniture", "x": 2, "y": 2, "w": 2, "h": 1,
			"flip_x": true,
			"pieces": [
				{"file": "assets/ui/furniture/bed_side_r0c0.png", "col": 0, "row": 0},
				{"file": "assets/ui/furniture/bed_side_r0c0.png", "col": 1, "row": 0}]}],
	})
	_check("MapData 解析 flip_x", flipped.is_clean() and bool((flipped.props[0] as Dictionary).get("flip_x", false)))
	_check("未写 flip_y 时默认 false", not bool((flipped.props[0] as Dictionary).get("flip_y", false)))
	var flipped_view: MapView = MapView.new()
	get_root().add_child(flipped_view)
	_check("镜像地图 build 成功", flipped_view.build(flipped))
	var flipped_root: Node = flipped_view.get_node_or_null("Props")
	if flipped_root != null and flipped_root.get_child_count() == 2:
		var left_piece: Sprite2D = flipped_root.get_child(0) as Sprite2D
		var right_piece: Sprite2D = flipped_root.get_child(1) as Sprite2D
		_check("镜像后贴图 flip_h 生效", left_piece.flip_h and right_piece.flip_h)
		_check("镜像后分片位置一起翻（col0 → 第 2 格 %.0f，col1 → 第 1 格 %.0f）" % [left_piece.position.x, right_piece.position.x],
			is_equal_approx(left_piece.position.x, (2 + 1 + 0.5) * 32.0)
			and is_equal_approx(right_piece.position.x, (2 + 0 + 0.5) * 32.0))
	else:
		_check("镜像道具铺出 2 片（实际 %d）" % (flipped_root.get_child_count() if flipped_root != null else -1), false)

	# 单文件契约版本：2 可读，>2 拒绝
	var schema_ok: MapData = MapData.from_dict({"id": "s2", "version": 1, "schema_version": 2,
		"size": [20, 20], "palette": {"terrain": ["soil"]}, "layers": {"terrain": [[[400, 0]]]}})
	_check("schema_version=2 可读", schema_ok.is_clean())
	var schema_bad: MapData = MapData.from_dict({"id": "s99", "version": 1, "schema_version": 99,
		"size": [20, 20], "palette": {"terrain": ["soil"]}, "layers": {"terrain": [[[400, 0]]]}})
	_check("schema_version=99 被拒", not schema_bad.is_clean())

	# 坏数据：不存在的地图名 → 不能静默成功
	var bad: MapData = MapData.from_dict({"id": "x", "version": 1, "size": [30, 30],
		"palette": {"terrain": ["no_such_tile"]}, "layers": {"terrain": [[[900, 0]]]}})
	var bad_view: MapView = MapView.new()
	get_root().add_child(bad_view)
	var bad_ok: bool = bad_view.build(bad)
	_check("坏贴图不会被静默忽略（build=%s errors=%d）" % [str(bad_ok), bad_view.errors.size()],
		not bad_ok and bad_view.errors.size() > 0)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
