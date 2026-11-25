extends SceneTree
## M-36：地图导入契约测试（纯逻辑，headless）。
## 守的是「生成的 JSON 能被 Godot 正确读成 GridState」以及「坏数据不会静默通过」。
const SAMPLE: String = "res://data/mapgen/sample_map.json"
const DEMO_DIR: String = "res://data/mapgen/demo10"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 地图导入契约（M-36）===")
	_test_sample()
	_test_demos()
	_test_bad_data()
	_test_editor_fixture()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_sample() -> void:
	var data: MapData = MapData.from_json(SAMPLE)
	_check("示例地图解析干净（%s）" % ", ".join(data.errors), data.is_clean())
	_check("尺寸 220×180（实际 %d×%d）" % [data.width, data.height], data.width == 220 and data.height == 180)
	_check("地形 palette 非空", data.palette_of("terrain").size() > 0)
	var terrain: PackedInt32Array = data.decode_layer("terrain")
	_check("地形层解码长度 = 宽×高（%d）" % terrain.size(), terrain.size() == data.width * data.height)
	var started: int = Time.get_ticks_usec()
	var grid: GridState = MapLoader.load_grid(data)
	var elapsed_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	_check("能载入成 GridState", grid != null)
	_check("载入耗时 < 300ms（%.0fms）" % elapsed_ms, elapsed_ms < 300.0)
	if grid == null:
		return
	_check("GridState 尺寸与数据一致", grid.get_grid_size() == Vector2i(data.width, data.height))
	# 水域按规格（地基层全部 OPEN）——记录当前口径
	var water_kind: int = grid.get_cell_kind(Vector2i(0, 0))
	_check("左上角 kind 合法（%d）" % water_kind, CellKind.is_valid(water_kind))
	# 水域口径（用户 2026-11-24）：只有浅水可通行，深水/海洋不可通行、但不挡视线
	var terrain_palette: Array = data.palette_of("terrain")
	var terrain_cells: PackedInt32Array = data.decode_layer("terrain")
	var shallow_cells: int = 0
	var deep_blocks_move: int = 0
	var deep_blocks_los: int = 0
	var deep_total: int = 0
	for index: int in terrain_cells.size():
		if terrain_cells[index] < 0:
			continue
		var tile: String = str(terrain_palette[terrain_cells[index]])
		var cell: Vector2i = Vector2i(index % data.width, index / data.width)
		if tile == "watershallowramp":
			shallow_cells += 1
			if not grid.is_terrain_walkable(cell):
				deep_blocks_move += 1000000   # 浅水必须可走
		elif tile == "waterdeepramp" or tile == "ocean":
			deep_total += 1
			if grid.is_terrain_walkable(cell):
				deep_blocks_move += 1
			if grid.is_los_blocking(cell):
				deep_blocks_los += 1
	_check("地图里有浅水格（%d）" % shallow_cells, shallow_cells > 0)
	_check("地图里有深水/海洋格（%d）" % deep_total, deep_total > 0)
	_check("浅水可通行、深水/海洋不可通行（违例 %d）" % (deep_blocks_move % 1000000), deep_blocks_move % 1000000 == 0)
	_check("深水/海洋**不挡视线**（挡视线的格数 %d）" % deep_blocks_los, deep_blocks_los == 0)
	# 树只标 1 格
	var trees: PackedInt32Array = data.decode_layer("trees")
	var tree_cells: int = 0
	var tree_kinds: int = 0
	for index: int in trees.size():
		if trees[index] < 0:
			continue
		tree_cells += 1
		var cell: Vector2i = Vector2i(index % data.width, index / data.width)
		if grid.get_cell_kind(cell) == CellKind.Type.IMPASSABLE_COVER:
			tree_kinds += 1
	_check("树格数量 = %d，全部为全身掩体（%d）" % [tree_cells, tree_kinds],
		tree_cells > 0 and tree_kinds == tree_cells)


func _test_demos() -> void:
	var dir: DirAccess = DirAccess.open(DEMO_DIR)
	if dir == null:
		_check("demo10 目录存在", false)
		return
	dir.list_dir_begin()
	var names: Array[String] = []
	var name: String = dir.get_next()
	while name != "":
		if name.ends_with(".json") and name != "manifest.json":
			names.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	names.sort()
	_check("demo10 有 10 张地图（实际 %d）" % names.size(), names.size() == 10)
	var dirty: Array[String] = []
	var bad_size: Array[String] = []
	var bad_trees: Array[String] = []
	var bad_water: Array[String] = []
	for file_name: String in names:
		var data: MapData = MapData.from_json(DEMO_DIR.path_join(file_name))
		if not data.is_clean():
			dirty.append(file_name + ":" + ", ".join(data.errors))
			continue
		var grid: GridState = MapLoader.load_grid(data)
		if grid == null or grid.get_grid_size() != Vector2i(data.width, data.height):
			bad_size.append(file_name)
			continue
		var trees: PackedInt32Array = data.decode_layer("trees")
		for index: int in trees.size():
			if trees[index] < 0:
				continue
			var cell: Vector2i = Vector2i(index % data.width, index / data.width)
			if grid.get_cell_kind(cell) != CellKind.Type.IMPASSABLE_COVER:
				bad_trees.append(file_name)
				break
		# 湖/水区域：水面格不应被树占（生成器已保证），这里再验一次
		var terrain: PackedInt32Array = data.decode_layer("terrain")
		var palette: Array = data.palette_of("terrain")
		for index: int in terrain.size():
			if terrain[index] < 0:
				continue
			var tile: String = str(palette[terrain[index]])
			if tile.begins_with("water") or tile == "ocean":
				if trees[index] >= 0:
					bad_water.append(file_name)
					break
	_check("10 张 demo 全部解析干净（脏：%s）" % str(dirty), dirty.is_empty())
	_check("10 张 demo 的 GridState 尺寸都对（异常：%s）" % str(bad_size), bad_size.is_empty())
	_check("10 张 demo 的树全是全身掩体（异常：%s）" % str(bad_trees), bad_trees.is_empty())
	_check("水面没有树（异常：%s）" % str(bad_water), bad_water.is_empty())


## 跨语言闭环：编辑器（真浏览器）导出的地图 JSON 必须能被 Godot 直接载入。
func _test_editor_fixture() -> void:
	const FIXTURE: String = "res://tests/fixtures/editor_map.json"
	if not FileAccess.file_exists(FIXTURE):
		_check("编辑器导出的地图夹具存在", false)
		return
	var data: MapData = MapData.from_json(FIXTURE)
	_check("编辑器导出的地图解析干净（%s）" % ", ".join(data.errors), data.is_clean())
	# 尺寸不写死：编辑器可能产出 60×40，也可能 250×175 / 90×115（用户 2026-11-24 提醒）
	_check("地图尺寸合理（%d×%d，范围 20~275）" % [data.width, data.height],
		data.width >= 20 and data.width <= 275 and data.height >= 20 and data.height <= 275)
	_check("地形层行数 = 高度（%d）" % data.layers.get("terrain", []).size(),
		data.layers.get("terrain", []).size() == data.height)
	var grid: GridState = MapLoader.load_grid(data)
	_check("编辑器地图能载入成 GridState", grid != null)
	if grid == null:
		return
	_check("GridState 尺寸与数据一致", grid.get_grid_size() == Vector2i(data.width, data.height))
	var trees: PackedInt32Array = data.decode_layer("trees")
	var tree_total: int = 0
	var tree_ok: int = 0
	for index: int in trees.size():
		if trees[index] < 0:
			continue
		tree_total += 1
		if grid.get_cell_kind(Vector2i(index % data.width, index / data.width)) == CellKind.Type.IMPASSABLE_COVER:
			tree_ok += 1
	_check("编辑器地图的树全是全身掩体（%d/%d）" % [tree_ok, tree_total], tree_total > 0 and tree_ok == tree_total)
	var terrain: PackedInt32Array = data.decode_layer("terrain")
	var palette: Array = data.palette_of("terrain")
	var shallow_walkable: int = 0
	var deep_blocked: int = 0
	for index: int in terrain.size():
		if terrain[index] < 0:
			continue
		var tile: String = str(palette[terrain[index]])
		var cell: Vector2i = Vector2i(index % data.width, index / data.width)
		if tile == "watershallowramp" and grid.is_terrain_walkable(cell):
			shallow_walkable += 1
		if (tile == "waterdeepramp" or tile == "ocean") and not grid.is_terrain_walkable(cell) and not grid.is_los_blocking(cell):
			deep_blocked += 1
	_check("编辑器地图里真的有水（浅水 %d 格）" % shallow_walkable, shallow_walkable > 0)
	_check("深水/海洋不可通行且不挡视线（%d 格）" % deep_blocked, deep_blocked > 0)
	# 手绘墙：kind 必须来自声明表（不能是 OPEN），且全掩体要真的挡路
	if data.has_layer("walls"):
		var walls: PackedInt32Array = data.decode_layer("walls")
		var wall_palette: Array = data.palette_of("walls")
		var wall_cells: int = 0
		var wall_open: int = 0
		var wall_blocking: int = 0
		for index: int in walls.size():
			if walls[index] < 0:
				continue
			wall_cells += 1
			var cell: Vector2i = Vector2i(index % data.width, index / data.width)
			var kind: int = grid.get_cell_kind(cell)
			if kind == CellKind.Type.OPEN:
				wall_open += 1
			if CellKind.blocks_movement(kind):
				wall_blocking += 1
		_check("手绘墙有 %d 格，palette %d 种" % [wall_cells, wall_palette.size()], wall_cells > 0)
		_check("墙的 kind 来自声明表、不是 OPEN（异常 %d）" % wall_open, wall_open == 0)
		_check("墙确实挡路（%d 格）" % wall_blocking, wall_blocking > 0)


func _test_bad_data() -> void:
	# ① 空字典
	var empty: MapData = MapData.from_dict({})
	_check("空数据被判定为不干净", not empty.is_clean())
	_check("空数据不会被静默载入", MapLoader.load_grid(empty) == null)
	# ② RLE 溢出
	var overflow: MapData = MapData.from_dict({
		"id": "bad", "version": 1, "size": [10, 10],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[9999, 0]]]},
	})
	_check("RLE 溢出被记录（%s）" % ", ".join(overflow.errors), not overflow.is_clean())
	_check("RLE 溢出不会被静默载入", MapLoader.load_grid(overflow) == null)
	# ③ palette 越界
	var bad_palette: MapData = MapData.from_dict({
		"id": "bad2", "version": 1, "size": [20, 20],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[400, 3]]]},
	})
	_check("palette 越界被记录", not bad_palette.is_clean())
	# ④ 版本不对
	var wrong_version: MapData = MapData.from_dict({
		"id": "v9", "version": 9, "size": [30, 30],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[900, 0]]]},
	})
	_check("不支持的版本被拒绝", not wrong_version.is_clean())
	# ⑤ 文件不存在
	var missing: MapData = MapData.from_json("res://data/mapgen/__nope__.json")
	_check("缺失文件被记录", not missing.is_clean())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
